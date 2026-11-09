from __future__ import annotations

import copy
import threading
import uuid
from datetime import UTC, datetime
from typing import Any

from google.cloud import firestore


def _field(data: dict[str, Any], path: str) -> Any:
    value: Any = data
    for part in path.split("."):
        value = value.get(part) if isinstance(value, dict) else None
    return value


def _apply(current: dict[str, Any], changes: dict[str, Any]) -> dict[str, Any]:
    result = copy.deepcopy(current)
    for key, value in changes.items():
        target = result
        parts = key.split(".")
        for part in parts[:-1]:
            target = target.setdefault(part, {})
        leaf = parts[-1]
        if value is firestore.DELETE_FIELD:
            target.pop(leaf, None)
        elif value is firestore.SERVER_TIMESTAMP:
            target[leaf] = datetime.now(UTC)
        elif value.__class__.__name__ == "Increment":
            target[leaf] = target.get(leaf, 0) + value._value
        elif value.__class__.__name__ == "ArrayUnion":
            target[leaf] = list(dict.fromkeys([*target.get(leaf, []), *value._values]))
        else:
            target[leaf] = copy.deepcopy(value)
    return result


class FakeSnapshot:
    def __init__(self, reference: "FakeDocument", data: dict[str, Any] | None):
        self.reference = reference
        self.id = reference.id
        self._data = copy.deepcopy(data)
        self.exists = data is not None

    def to_dict(self) -> dict[str, Any] | None:
        return copy.deepcopy(self._data)


class FakeDocument:
    def __init__(self, db: "FakeDB", path: tuple[str, ...]):
        self.db, self.path, self.id = db, path, path[-1]

    def get(self, transaction: Any = None) -> FakeSnapshot:
        return FakeSnapshot(self, self.db.docs.get(self.path))

    def set(self, data: dict[str, Any], merge: bool = False) -> None:
        with self.db.lock:
            self.db.docs[self.path] = _apply(self.db.docs.get(self.path, {}) if merge else {}, data)

    def update(self, data: dict[str, Any]) -> None:
        with self.db.lock:
            if self.path not in self.db.docs:
                raise KeyError(self.path)
            self.db.docs[self.path] = _apply(self.db.docs[self.path], data)

    def delete(self) -> None:
        with self.db.lock:
            self.db.docs.pop(self.path, None)

    def collection(self, name: str) -> "FakeCollection":
        return FakeCollection(self.db, (*self.path, name))


class FakeQuery:
    def __init__(self, db: "FakeDB", prefix: tuple[str, ...], filters=(), ordering=None, limit_value=None, offset_value=0):
        self.db, self.prefix = db, prefix
        self.filters, self.ordering = list(filters), ordering
        self.limit_value, self.offset_value = limit_value, offset_value

    def where(self, field: str, op: str, value: Any) -> "FakeQuery":
        return FakeQuery(self.db, self.prefix, [*self.filters, (field, op, value)], self.ordering, self.limit_value, self.offset_value)

    def order_by(self, field: str, direction: Any = None) -> "FakeQuery":
        return FakeQuery(self.db, self.prefix, self.filters, (field, direction), self.limit_value, self.offset_value)

    def limit(self, value: int) -> "FakeQuery":
        return FakeQuery(self.db, self.prefix, self.filters, self.ordering, value, self.offset_value)

    def offset(self, value: int) -> "FakeQuery":
        return FakeQuery(self.db, self.prefix, self.filters, self.ordering, self.limit_value, value)

    def stream(self):
        rows = []
        for path, data in list(self.db.docs.items()):
            if len(path) != len(self.prefix) + 1 or path[:-1] != self.prefix:
                continue
            matches = True
            for field, op, expected in self.filters:
                actual = _field(data, field)
                matches = matches and ({
                    "==": actual == expected,
                    "in": actual in expected if op == "in" else False,
                    "array_contains": expected in actual if op == "array_contains" and isinstance(actual, list) else False,
                }.get(op, False))
            if matches:
                rows.append(FakeSnapshot(FakeDocument(self.db, path), data))
        if self.ordering:
            field, direction = self.ordering
            reverse = "DESCENDING" in str(direction)
            rows.sort(key=lambda row: (_field(row.to_dict() or {}, field) is None, _field(row.to_dict() or {}, field)), reverse=reverse)
        rows = rows[self.offset_value:]
        return iter(rows[: self.limit_value] if self.limit_value is not None else rows)


class FakeCollection(FakeQuery):
    def __init__(self, db: "FakeDB", prefix: tuple[str, ...]):
        super().__init__(db, prefix)

    def document(self, identifier: str | None = None) -> FakeDocument:
        return FakeDocument(self.db, (*self.prefix, identifier or str(uuid.uuid4())))


class FakeBatch:
    def __init__(self): self.operations = []
    def set(self, ref, data, merge=False): self.operations.append((ref.set, data, merge))
    def commit(self):
        for operation, data, merge in self.operations: operation(data, merge=merge)


class FakeTransaction:
    def __init__(self, db: "FakeDB"): self.db = db
    def set(self, ref, data, merge=False): ref.set(data, merge=merge)
    def create(self, ref, data):
        if ref.get().exists: raise ValueError("already_exists")
        ref.set(data, merge=False)
    def update(self, ref, data): ref.update(data)
    def delete(self, ref): ref.delete()


class FakeDB:
    def __init__(self):
        self.docs: dict[tuple[str, ...], dict[str, Any]] = {}
        self.lock = threading.RLock()

    def collection(self, name: str) -> FakeCollection: return FakeCollection(self, (name,))
    def transaction(self) -> FakeTransaction: return FakeTransaction(self)
    def batch(self) -> FakeBatch: return FakeBatch()


class FakeBlob:
    def __init__(self, bucket: "FakeBucket", path: str):
        self.bucket, self.path = bucket, path
        self.content_type = bucket.types.get(path)
        self.cache_control = None

    def exists(self): return self.path in self.bucket.data
    def reload(self): return None
    def download_as_bytes(self): return self.bucket.data[self.path]
    def upload_from_string(self, data, content_type=None): self.bucket.data[self.path] = data; self.bucket.types[self.path] = content_type; self.content_type = content_type
    def patch(self): return None
    def delete(self): self.bucket.data.pop(self.path, None); self.bucket.types.pop(self.path, None)
    def generate_signed_url(self, **kwargs): return f"https://signed.invalid/{self.path}"


class FakeBucket:
    def __init__(self): self.data = {}; self.types = {}
    def blob(self, path): return FakeBlob(self, path)


def atomic_transactional(function):
    def wrapper(transaction, *args, **kwargs):
        with transaction.db.lock:
            return function(transaction, *args, **kwargs)
    return wrapper

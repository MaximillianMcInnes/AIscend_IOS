#!/bin/zsh
# Validates the routine-task catalogue in seconds, no Xcode build:
# compiles AIscend/Features/Knowledge/*.swift with a tiny main and prints problems.
cd "${0:A:h}/../.."
TMP=$(mktemp -d)
cat > $TMP/main.swift <<'SWIFT'
import Foundation
let problems = KnowledgeCatalogue.validationProblems()
print(problems.isEmpty ? "VALID \(KnowledgeCatalogue.all.count) tasks" : problems.joined(separator: "\n"))
exit(problems.isEmpty ? 0 : 1)
SWIFT
swiftc -o $TMP/check AIscend/Features/Knowledge/*.swift $TMP/main.swift || exit 2
$TMP/check

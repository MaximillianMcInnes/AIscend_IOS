rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    function isAuthed() { return request.auth != null; }
    function isOwner(uid) { return isAuthed() && request.auth.uid == uid; }

    function isLegacyScanUpload(uid, filename) {
      return request.resource.contentType in ['image/jpeg', 'image/png', 'image/webp']
             && request.resource.size <= 8 * 1024 * 1024
             && filename.matches('^(front|side)_[A-Za-z0-9._-]+\\.(jpg|jpeg|png|webp)$')
             && request.resource.metadata.uid == uid
             && request.resource.metadata.kind in ['front', 'side'];
    }

    function isSkinAnalysisUpload(uid, filename) {
      return request.resource.contentType == 'image/jpeg'
             && request.resource.size > 0
             && request.resource.size <= 10 * 1024 * 1024
             && filename.matches('^skin_[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\\.jpg$')
             && request.resource.metadata.uid == uid
             && request.resource.metadata.kind == 'skin-analysis';
    }

    // Default: deny unless matched below
    match /{allPaths=**} {
      allow read, write: if false;
    }

    // User uploads: users/{uid}/uploads/{filename}
    match /users/{uid}/uploads/{filename} {
      // Immutable owner uploads for legacy scans and Skin Labs analysis.
      allow create: if isOwner(uid)
                    && resource == null
                    && (
                      isLegacyScanUpload(uid, filename)
                      || isSkinAnalysisUpload(uid, filename)
                    );

      // Prevent modifying existing files (immutability)
      allow update: if false;

      // Owner can delete their own files
      allow delete: if isOwner(uid);

      // Owner can fetch a tokenized HTTPS download URL for legacy scan APIs.
      // Backend downloads private objects with Admin/GCS credentials when using
      // the newer storage-path API.
      allow get: if isOwner(uid);
      allow list: if false;
    }

    // Mog Battle contenders are immutable, owner-scoped JPEG uploads. The
    // model receives tokenized download URLs; other users cannot browse them.
    match /users/{uid}/mog-battle/{filename} {
      allow create: if isOwner(uid)
                    && resource == null
                    && request.resource.contentType == 'image/jpeg'
                    && request.resource.size <= 5 * 1024 * 1024
                    && request.resource.name.matches('^.*/image-(1|2)_[A-Za-z0-9-]+\\.jpg$')
                    && request.resource.metadata.uid == uid
                    && request.resource.metadata.kind in ['image-1', 'image-2']
                    && request.resource.metadata.originalName == request.resource.metadata.kind + '.jpg';

      allow update: if false;
      allow delete: if isOwner(uid);
      allow get: if isOwner(uid);
      allow list: if false;
    }

    // Backend-owned staged scan images. Clients never read or write these.
    match /users/{uid}/scans/{scanId}/{filename} {
      allow read, write: if false;
    }

    // VoiceMaxxing audio is private and immutable. Metrics can outlive audio,
    // so deletion is permitted independently from the Firestore session.
    match /voice_recordings/{uid}/{sessionId}/{filename} {
      allow create: if isOwner(uid)
                    && resource == null
                    && filename.matches('^analysis\\.(caf|wav|m4a|aac)$')
                    && request.resource.size > 0
                    && request.resource.size <= 25 * 1024 * 1024
                    && request.resource.contentType in ['audio/x-caf', 'audio/wav', 'audio/mp4', 'audio/aac']
                    && request.resource.metadata.uid == uid
                    && request.resource.metadata.sessionId == sessionId
                    && request.resource.metadata.kind == 'voice_recording';
      allow update: if false;
      allow get, list, delete: if isOwner(uid);
    }

    // Enables an authenticated user to enumerate only their own private prefix
    // for the explicit “delete all recordings” operation.
    match /voice_recordings/{uid}/{remaining=**} {
      allow list: if isOwner(uid);
    }

    // Ratings originals are immutable, private, non-guessable uploads. The
    // backend validates ownership/path and is the only reader or deleter.
    match /ratings/{uid}/{submissionId}/{nonce}/original.jpg {
      allow create: if isOwner(uid)
                    && resource == null
                    && request.resource.contentType in ['image/jpeg', 'image/png', 'image/webp']
                    && request.resource.size <= 8 * 1024 * 1024
                    && request.resource.metadata.uid == uid
                    && request.resource.metadata.kind == 'ratings_original'
                    && request.resource.metadata.submissionId == submissionId;
      allow read, update, delete: if false;
    }

    // Normalized, thumbnail and moderation assets are written by Admin SDK and
    // read only with short-lived backend-generated signed URLs.
    match /ratings/{uid}/{submissionId}/{nonce}/{processedFile} {
      allow read, write: if false;
    }

    // Ratings photo-manager assets use immutable metadata-stripped JPEGs.
    // Other voters receive tokenized download URLs and cannot list this prefix.
    match /ratings/{uid}/{filename} {
      allow create: if isOwner(uid)
                    && resource == null
                    && request.resource.contentType == 'image/jpeg'
                    && request.resource.size > 0
                    && request.resource.size <= 4 * 1024 * 1024
                    && filename.matches('^[A-Za-z0-9-]+\\.jpg$')
                    && request.resource.metadata.uid == uid
                    && request.resource.metadata.photoId + '.jpg' == filename
                    && request.resource.metadata.metadataStripped == 'true';
      allow get, delete: if isOwner(uid);
      allow update, list: if false;
    }

    // Daily progress photos. One photo per calendar day; users may replace
    // today's upload before the day rolls over, so unlike the immutable
    // upload paths above this allows update as well as create.
    match /users/{uid}/dailyPhotos/{filename} {
      allow create, update: if isOwner(uid)
                    && request.resource.contentType == 'image/jpeg'
                    && request.resource.size > 0
                    && request.resource.size <= 8 * 1024 * 1024
                    && filename.matches('^[0-9]{4}-[0-9]{2}-[0-9]{2}\\.jpg$')
                    && request.resource.metadata.uid == uid;
      allow get, delete: if isOwner(uid);
      allow list: if false;
    }

    // Optional: avatar path
    match /users/{uid}/avatars/{filename} {
      allow create: if isOwner(uid)
                    && resource == null
                    && request.resource.contentType in ['image/jpeg','image/png']
                    && request.resource.size <= 5 * 1024 * 1024
                    && request.resource.metadata.uid == uid;
      allow update: if false;
      allow delete: if isOwner(uid);
      allow read:   if isOwner(uid);
    }

    // Signed-in Best Version source photos are immutable, owner-scoped JPEGs.
    // The backend consumes the tokenized download URL returned after upload.
    match /users/{uid}/best-version/{filename} {
      allow create: if isOwner(uid)
                    && resource == null
                    && request.resource.contentType == 'image/jpeg'
                    && request.resource.size > 0
                    && request.resource.size <= 5 * 1024 * 1024
                    && filename.matches('^face_[A-Fa-f0-9]{8}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{12}\\.jpg$')
                    && request.resource.metadata.uid == uid
                    && request.resource.metadata.kind == 'face'
                    && request.resource.metadata.originalName == 'face.jpg';
      allow update: if false;
      allow get, delete: if isOwner(uid);
      allow list: if false;
    }

    // Pre-login Best Version onboarding uploads. These are temporary source
    // images that the backend downloads with a tokenized URL after /preauth/start.
    // The device ID is identifierForVendor (or a random UUID) plus a per-attempt
    // UUID, so the path is unguessable; listing is never allowed. Objects under
    // preauth/ must also carry a short GCS lifecycle delete rule (see
    // Docs/ReleaseAudit) because the pre-login user has no way to delete them.
    match /preauth/{deviceId}/best-version/face.jpg {
      allow create: if resource == null
                    && deviceId.matches('^[A-Za-z0-9-]{8,100}$')
                    && request.resource.contentType == 'image/jpeg'
                    && request.resource.size > 0
                    && request.resource.size <= 5 * 1024 * 1024
                    && request.resource.name.matches('^.*/face\\.jpg$')
                    && request.resource.metadata.device_id == deviceId
                    && request.resource.metadata.kind == 'face'
                    && request.resource.metadata.authType == 'preauth';
      allow update: if false;
      allow delete: if false;
      allow get: if true;
      allow list: if false;
    }
  }
}

rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    function isAuthed() { return request.auth != null; }
    function isOwner(uid) { return isAuthed() && request.auth.uid == uid; }

    // Default: deny unless matched below
    match /{allPaths=**} {
      allow read, write: if false;
    }

    // User uploads: users/{uid}/uploads/{filename}
    match /users/{uid}/uploads/{filename} {
      // Create new upload
      allow create: if isOwner(uid)
                    // Only JPG/PNG up to 10MB
                    && request.resource.contentType in ['image/jpeg', 'image/png']
                    && request.resource.size <= 10 * 1024 * 1024
                    // Filenames must start with front_ or side_ and have allowed extensions
                    && request.resource.name.matches('^.*/(front|side)_[A-Za-z0-9._-]+\\.(jpg|jpeg|png)$')
                    // Require metadata to assert ownership and kind
                    && request.resource.metadata.uid == uid
                    && (request.resource.metadata.kind == 'front' || request.resource.metadata.kind == 'side');

      // Prevent modifying existing files (immutability)
      allow update: if false;

      // Owner can delete their own files
      allow delete: if isOwner(uid);

      // Owner-only reads via SDK (tokenized getDownloadURL bypasses this anyway)
      allow read: if isOwner(uid);
    }

    // Optional: avatar path
    match /users/{uid}/avatars/{filename} {
      allow create: if isOwner(uid)
                    && request.resource.contentType in ['image/jpeg','image/png']
                    && request.resource.size <= 5 * 1024 * 1024
                    && request.resource.metadata.uid == uid;
      allow update: if false;
      allow delete: if isOwner(uid);
      allow read:   if isOwner(uid);
    }
  }
}

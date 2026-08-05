import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif
#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

protocol RatingsPhotoServiceProtocol: Sendable {
    func loadProfile() async throws -> RatingsPhotoProfile
    func loadData(for choice: RatingsExistingPhotoChoice) async throws -> Data
    func activatePhoto(
        _ image: RatingsPreparedImage,
        validation: RatingsPhotoValidationResult,
        source: RatingsPhotoSource,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> RatingsPhotoActivation
}

actor RatingsPhotoFirebaseService: RatingsPhotoServiceProtocol {
    static let cooldown: TimeInterval = 7 * 24 * 60 * 60

    func loadProfile() async throws -> RatingsPhotoProfile {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        let userID = try authenticatedUserID()
        return try await loadAuthoritativeProfile(userID: userID)
        #else
        throw RatingsPhotoManagerError.firebaseUnavailable
        #endif
    }

    func loadData(for choice: RatingsExistingPhotoChoice) async throws -> Data {
        if let localURL = choice.localURL,
           let data = try? Data(contentsOf: localURL),
           !data.isEmpty {
            return data
        }

        #if canImport(FirebaseStorage)
        if let storagePath = choice.storagePath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !storagePath.isEmpty {
            do {
                return try await storageData(
                    from: Storage.storage().reference().child(storagePath),
                    maximumSize: 25_000_000
                )
            } catch {
                // A legacy download URL may still be available below.
            }
        }
        #endif

        guard let remoteURL = choice.remoteURL else {
            throw RatingsPhotoManagerError.sourceUnavailable("This saved photo is no longer available on this device.")
        }
        do {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            let (data, response) = try await URLSession(configuration: configuration).data(from: remoteURL)
            guard !data.isEmpty,
                  data.count <= 25_000_000,
                  (response as? HTTPURLResponse).map({ 200..<300 ~= $0.statusCode }) != false else {
                throw RatingsPhotoManagerError.sourceUnavailable("This saved photo could not be downloaded.")
            }
            return data
        } catch let error as RatingsPhotoManagerError {
            throw error
        } catch {
            throw RatingsPhotoManagerError.sourceUnavailable("This saved photo could not be downloaded.")
        }
    }

    func activatePhoto(
        _ image: RatingsPreparedImage,
        validation: RatingsPhotoValidationResult,
        source: RatingsPhotoSource,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> RatingsPhotoActivation {
        guard validation.isValid else { throw RatingsPhotoManagerError.invalidPhoto }

        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore) && canImport(FirebaseStorage)
        let userID = try authenticatedUserID()

        // This profile read is forced to the server and contains a serverTimestamp clock anchor.
        let initialProfile = try await loadAuthoritativeProfile(userID: userID)
        guard initialProfile.canChangePhoto() else {
            throw RatingsPhotoManagerError.cooldownActive(
                nextChangeAt: initialProfile.nextPhotoChangeAt ?? .now,
                remaining: initialProfile.remainingCooldown()
            )
        }

        let photoID = UUID().uuidString.lowercased()
        let storagePath = "ratings/\(userID)/\(photoID).jpg"
        let storageReference = Storage.storage().reference().child(storagePath)
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, max-age=3600"
        metadata.customMetadata = [
            "uid": userID,
            "photoId": photoID,
            "source": source.rawValue,
            "metadataStripped": "true"
        ]

        do {
            try await upload(
                image.jpegData,
                metadata: metadata,
                to: storageReference,
                progress: progress
            )
        } catch is CancellationError {
            try? await delete(storageReference)
            throw CancellationError()
        } catch {
            try? await delete(storageReference)
            throw RatingsPhotoManagerError.uploadFailed
        }

        let downloadURL: URL
        do {
            downloadURL = try await storageDownloadURL(storageReference)
        } catch {
            try? await delete(storageReference)
            throw RatingsPhotoManagerError.uploadFailed
        }

        // Upload time can be non-trivial, so refresh server time and cooldown immediately before the transaction.
        let transactionProfile: RatingsPhotoProfile
        do {
            transactionProfile = try await loadAuthoritativeProfile(userID: userID)
            guard transactionProfile.canChangePhoto() else {
                try? await delete(storageReference)
                throw RatingsPhotoManagerError.cooldownActive(
                    nextChangeAt: transactionProfile.nextPhotoChangeAt ?? .now,
                    remaining: transactionProfile.remainingCooldown()
                )
            }
        } catch {
            try? await delete(storageReference)
            throw error
        }

        let contentHash = RatingsPhotoValidator.contentHash(for: image.jpegData)
        var transactionCommitted = false
        do {
            try await commitActivationTransaction(
                userID: userID,
                photoID: photoID,
                storagePath: storagePath,
                downloadURL: downloadURL,
                contentHash: contentHash,
                source: source,
                validation: validation,
                authoritativeNow: transactionProfile.authoritativeServerTime
            )
            transactionCommitted = true
            progress(1)
            let refreshed = try await loadAuthoritativeProfile(userID: userID)
            return RatingsPhotoActivation(photoId: photoID, profile: refreshed)
        } catch {
            if !transactionCommitted {
                try? await delete(storageReference)
            }
            if let managerError = error as? RatingsPhotoManagerError {
                throw managerError
            }
            throw RatingsPhotoManagerError.activationFailed
        }
        #else
        throw RatingsPhotoManagerError.firebaseUnavailable
        #endif
    }
}

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
private extension RatingsPhotoFirebaseService {
    func authenticatedUserID() throws -> String {
        guard let userID = Auth.auth().currentUser?.uid
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !userID.isEmpty else {
            throw RatingsPhotoManagerError.notAuthenticated
        }
        return userID
    }

    func loadAuthoritativeProfile(userID: String) async throws -> RatingsPhotoProfile {
        let reference = profileReference(userID: userID)
        do {
            try await setData(
                [
                    "userId": userID,
                    "cooldownCheckedAt": FieldValue.serverTimestamp()
                ],
                on: reference,
                merge: true
            )
            let snapshot = try await getDocument(reference, source: .server)
            let data = snapshot.data() ?? [:]
            let serverTime = (data["cooldownCheckedAt"] as? Timestamp)?.dateValue()
                ?? (data["photoUpdatedAt"] as? Timestamp)?.dateValue()
                ?? .now
            let fetchedAt = Date()
            let storagePath = data["activePhotoStoragePath"] as? String
            let storedURL = (data["activePhotoURL"] as? String).flatMap(URL.init(string:))
            let resolvedURL = await activePhotoURL(storagePath: storagePath, fallback: storedURL)

            return RatingsPhotoProfile(
                userId: userID,
                activePhotoId: data["activePhotoId"] as? String,
                activePhotoStoragePath: storagePath,
                activePhotoURL: resolvedURL,
                activePhotoContentHash: data["activePhotoContentHash"] as? String,
                photoUpdatedAt: (data["photoUpdatedAt"] as? Timestamp)?.dateValue(),
                nextPhotoChangeAt: (data["nextPhotoChangeAt"] as? Timestamp)?.dateValue(),
                eligibleForRatings: data["eligibleForRatings"] as? Bool ?? false,
                validationStatus: RatingsPhotoValidationStatus(
                    rawValue: data["photoValidationStatus"] as? String ?? ""
                ) ?? .notChecked,
                validationResult: validationResult(from: data["photoValidation"] as? [String: Any]),
                authoritativeServerTime: serverTime,
                fetchedAt: fetchedAt
            )
        } catch let error as RatingsPhotoManagerError {
            throw error
        } catch {
            throw RatingsPhotoManagerError.network
        }
    }

    func commitActivationTransaction(
        userID: String,
        photoID: String,
        storagePath: String,
        downloadURL: URL,
        contentHash: String,
        source: RatingsPhotoSource,
        validation: RatingsPhotoValidationResult,
        authoritativeNow: Date
    ) async throws {
        let database = Firestore.firestore()
        let profile = profileReference(userID: userID)
        let photo = database.collection("ratingsPhotos").document(photoID)
        let nextChange = authoritativeNow.addingTimeInterval(Self.cooldown)
        let authDisplayName = Auth.auth().currentUser?.displayName?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            database.runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let latest = try transaction.getDocument(profile)
                    let latestData = latest.data() ?? [:]
                    if let next = (latestData["nextPhotoChangeAt"] as? Timestamp)?.dateValue(),
                       next > authoritativeNow {
                        errorPointer?.pointee = NSError(
                            domain: "RatingsPhotoCooldown",
                            code: 1,
                            userInfo: [
                                NSLocalizedDescriptionKey: "Ratings photo cooldown is active.",
                                "nextPhotoChangeAt": next
                            ]
                        )
                        return nil
                    }

                    let previousPhotoID = (latestData["activePhotoId"] as? String)?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if let previousPhotoID, !previousPhotoID.isEmpty, previousPhotoID != photoID {
                        transaction.setData(
                            [
                                "isActive": false,
                                "deactivatedAt": FieldValue.serverTimestamp(),
                                "updatedAt": FieldValue.serverTimestamp()
                            ],
                            forDocument: database.collection("ratingsPhotos").document(previousPhotoID),
                            merge: true
                        )
                    }

                    let validationPayload = self.validationPayload(validation)
                    var photoPayload: [String: Any] = [
                        "id": photoID,
                        "userId": userID,
                        "storagePath": storagePath,
                        "downloadURL": downloadURL.absoluteString,
                        "contentHash": contentHash,
                        "source": source.rawValue,
                        "isActive": true,
                        "validationStatus": RatingsPhotoValidationStatus.valid.rawValue,
                        "validation": validationPayload,
                        "createdAt": FieldValue.serverTimestamp(),
                        "activatedAt": FieldValue.serverTimestamp(),
                        "updatedAt": FieldValue.serverTimestamp()
                    ]
                    if let previousPhotoID, !previousPhotoID.isEmpty {
                        photoPayload["previousPhotoId"] = previousPhotoID
                    }
                    transaction.setData(photoPayload, forDocument: photo, merge: false)

                    var profilePayload: [String: Any] = [
                        "userId": userID,
                        "activePhotoId": photoID,
                        "activePhotoStoragePath": storagePath,
                        "activePhotoURL": downloadURL.absoluteString,
                        "activePhotoContentHash": contentHash,
                        "photoValidationStatus": RatingsPhotoValidationStatus.valid.rawValue,
                        "photoValidation": validationPayload,
                        "photoUpdatedAt": FieldValue.serverTimestamp(),
                        "nextPhotoChangeAt": Timestamp(date: nextChange),
                        "eligibleForRatings": true,
                        "isActive": true,
                        "updatedAt": FieldValue.serverTimestamp()
                    ]
                    if latestData["elo"] == nil {
                        profilePayload["elo"] = 1000
                        profilePayload["league"] = RatingsEloService.league(for: 1000).rawValue
                        profilePayload["comparisonsReceivedCount"] = 0
                        profilePayload["receivedRatingCount"] = 0
                        profilePayload["winsCount"] = 0
                        profilePayload["lossesCount"] = 0
                        profilePayload["wins"] = 0
                        profilePayload["losses"] = 0
                        profilePayload["ratingsGivenCount"] = 0
                        profilePayload["weeklyPeriodId"] = RatingsWeeklyPeriod.id(for: authoritativeNow)
                        profilePayload["weeklyWins"] = 0
                        profilePayload["weeklyLosses"] = 0
                        profilePayload["weeklyEloChange"] = 0
                    }
                    if latestData["displayName"] == nil,
                       let authDisplayName,
                       !authDisplayName.isEmpty {
                        profilePayload["displayName"] = String(authDisplayName.prefix(80))
                    }
                    transaction.setData(
                        profilePayload,
                        forDocument: profile,
                        merge: true
                    )
                    return photoID
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }, completion: { _, error in
                if let nsError = error as NSError?, nsError.domain == "RatingsPhotoCooldown",
                   let next = nsError.userInfo["nextPhotoChangeAt"] as? Date {
                    continuation.resume(
                        throwing: RatingsPhotoManagerError.cooldownActive(
                            nextChangeAt: next,
                            remaining: max(0, next.timeIntervalSince(authoritativeNow))
                        )
                    )
                } else if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    func profileReference(userID: String) -> DocumentReference {
        Firestore.firestore().collection("ratingsProfiles").document(userID)
    }

    func validationPayload(_ result: RatingsPhotoValidationResult) -> [String: Any] {
        let measurements = result.measurements
        var measurementData: [String: Any] = [
            "blurScore": measurements.blurScore,
            "brightnessScore": measurements.brightnessScore,
            "faceAreaRatio": measurements.faceAreaRatio,
            "yaw": measurements.yaw,
            "roll": measurements.roll,
            "imageWidth": measurements.imageWidth,
            "imageHeight": measurements.imageHeight
        ]
        if let pitch = measurements.pitch {
            measurementData["pitch"] = pitch
        }
        return [
            "isValid": result.isValid,
            "faceCount": result.faceCount,
            "qualityScore": result.qualityScore,
            "rejectionReasons": result.rejectionReasons.map(\.rawValue),
            "measurements": measurementData
        ]
    }

    func validationResult(from data: [String: Any]?) -> RatingsPhotoValidationResult? {
        guard let data,
              let measurementData = data["measurements"] as? [String: Any] else { return nil }
        let measurements = RatingsPhotoQualityMeasurements(
            blurScore: measurementData["blurScore"] as? Double ?? 0,
            brightnessScore: measurementData["brightnessScore"] as? Double ?? 0,
            faceAreaRatio: measurementData["faceAreaRatio"] as? Double ?? 0,
            yaw: measurementData["yaw"] as? Double ?? 0,
            roll: measurementData["roll"] as? Double ?? 0,
            pitch: measurementData["pitch"] as? Double,
            imageWidth: measurementData["imageWidth"] as? Int ?? 0,
            imageHeight: measurementData["imageHeight"] as? Int ?? 0
        )
        let reasons = (data["rejectionReasons"] as? [String] ?? [])
            .compactMap(RatingsPhotoRejectionReason.init(rawValue:))
        return RatingsPhotoValidationResult(
            isValid: data["isValid"] as? Bool ?? false,
            faceCount: data["faceCount"] as? Int ?? 0,
            qualityScore: data["qualityScore"] as? Double ?? 0,
            rejectionReasons: reasons,
            measurements: measurements
        )
    }

    func getDocument(
        _ reference: DocumentReference,
        source: FirestoreSource
    ) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument(source: source) { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: RatingsPhotoManagerError.network)
                }
            }
        }
    }

    func setData(
        _ data: [String: Any],
        on reference: DocumentReference,
        merge: Bool
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
#endif

#if canImport(FirebaseStorage)
private extension RatingsPhotoFirebaseService {
    func activePhotoURL(storagePath: String?, fallback: URL?) async -> URL? {
        guard let storagePath = storagePath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !storagePath.isEmpty else { return fallback }
        return (try? await storageDownloadURL(Storage.storage().reference().child(storagePath))) ?? fallback
    }

    func upload(
        _ data: Data,
        metadata: StorageMetadata,
        to reference: StorageReference,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let task = reference.putData(data, metadata: metadata)
                let progressHandle = task.observe(.progress) { snapshot in
                    let fraction = snapshot.progress?.fractionCompleted ?? 0
                    progress(min(0.94, max(0, fraction * 0.94)))
                }
                task.observe(.success) { _ in
                    task.removeObserver(withHandle: progressHandle)
                    continuation.resume()
                }
                task.observe(.failure) { snapshot in
                    task.removeObserver(withHandle: progressHandle)
                    continuation.resume(throwing: snapshot.error ?? RatingsPhotoManagerError.uploadFailed)
                }
            }
        } onCancel: {
            // Firebase upload cancellation is handled when the continuation observes failure.
        }
    }

    func storageDownloadURL(_ reference: StorageReference) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            reference.downloadURL { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: RatingsPhotoManagerError.uploadFailed)
                }
            }
        }
    }

    func storageData(from reference: StorageReference, maximumSize: Int64) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            reference.getData(maxSize: maximumSize) { data, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: RatingsPhotoManagerError.sourceUnavailable("The saved photo is unavailable."))
                }
            }
        }
    }

    func delete(_ reference: StorageReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
#else
private extension RatingsPhotoFirebaseService {
    func activePhotoURL(storagePath: String?, fallback: URL?) async -> URL? { fallback }
}
#endif

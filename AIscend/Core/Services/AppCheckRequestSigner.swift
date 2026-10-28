//
//  AppCheckRequestSigner.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif

/// Adds a Firebase App Check token to requests for endpoints that run paid AI
/// work before sign-in (Best Version, onboarding symmetry). Those services can
/// then refuse traffic that doesn't come from a genuine AIscend install.
///
/// Best effort: if a token can't be fetched the request still goes out without
/// one, so the server can log the miss while enforcement is still off.
enum AppCheckRequestSigner {
    static let headerField = "X-Firebase-AppCheck"

    static func sign(_ request: inout URLRequest) async {
        #if canImport(FirebaseAppCheck)
        let token: String? = await withCheckedContinuation { continuation in
            AppCheck.appCheck().token(forcingRefresh: false) { token, _ in
                continuation.resume(returning: token?.token)
            }
        }
        if let token, !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: headerField)
        }
        #endif
    }
}

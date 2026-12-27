import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import SwiftData
import UIKit

/// Firebase account session. The local SwiftData store stays the offline source of truth.
@Observable
@MainActor
final class AccountSession {
    static let shared = AccountSession()

    private(set) var uid: String?
    private(set) var email: String?
    /// True after this account finishes split onboarding. RootView observes this so Start Training can leave onboarding.
    private(set) var onboardingComplete = false
    var statusMessage: String?
    var isBusy = false

    private var listener: AuthStateDidChangeListenerHandle?
    private var appleNonce: String?

    var isSignedIn: Bool { uid != nil }

    /// Google sign-in needs the client ID Firebase writes into GoogleService-Info.plist after the Google provider is enabled.
    var googleClientID: String? {
        let value = FirebaseApp.app()?.options.clientID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    func start() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        guard listener == nil else { return }
        listener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.apply(user)
            }
        }
        apply(Auth.auth().currentUser)
    }

    func signIn(email: String, password: String, context: ModelContext) async {
        await authenticate(email: email, password: password, context: context, create: false)
    }

    func createAccount(email: String, password: String, confirmation: String, context: ModelContext) async {
        guard password == confirmation else {
            statusMessage = "Passwords do not match."
            return
        }
        await authenticate(email: email, password: password, context: context, create: true)
    }

    func sendPasswordReset(email: String) async {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@") else {
            statusMessage = "Enter the email address for this account."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            try await Auth.auth().sendPasswordReset(withEmail: trimmed)
            statusMessage = "Check your email for a password reset link."
        } catch {
            statusMessage = message(for: error)
        }
    }

    func signInWithGoogle(context: ModelContext) async {
        guard let clientID = googleClientID else {
            statusMessage = "Google sign-in is not set up yet. Enable Google in Firebase Authentication and download GoogleService-Info.plist again."
            return
        }
        guard let presenter = Self.presentingViewController() else {
            statusMessage = "Google sign-in couldn't open. Try again."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let idToken = result.user.idToken?.tokenString else {
                statusMessage = "Google did not return a sign-in token."
                return
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
            let auth = try await Auth.auth().signIn(with: credential)
            apply(auth.user)
            statusMessage = nil
            await prepareSignedInStore(context: context, container: context.container)
        } catch {
            statusMessage = message(for: error)
        }
    }

    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonce()
        appleNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    func finishAppleSignIn(_ result: Result<ASAuthorization, Error>, context: ModelContext) async {
        switch result {
        case .failure(let error):
            let cancelled = (error as? ASAuthorizationError)?.code == .canceled
            statusMessage = cancelled ? nil : message(for: error)
        case .success(let authorization):
            guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = apple.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8),
                  let nonce = appleNonce
            else {
                statusMessage = "Apple sign-in did not return a credential. Enable Sign in with Apple for this app, then try again."
                return
            }
            isBusy = true
            defer { isBusy = false }
            do {
                let credential = OAuthProvider.appleCredential(
                    withIDToken: idToken,
                    rawNonce: nonce,
                    fullName: apple.fullName
                )
                let auth = try await Auth.auth().signIn(with: credential)
                apply(auth.user)
                statusMessage = nil
                await prepareSignedInStore(context: context, container: context.container)
            } catch {
                statusMessage = message(for: error)
            }
        }
    }

    /// Google returns to the app through its URL scheme after the account picker.
    @discardableResult
    func handleIncomingURL(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    func signOut() {
        do {
            GIDSignIn.sharedInstance.signOut()
            try Auth.auth().signOut()
            apply(nil)
            statusMessage = nil
        } catch {
            statusMessage = message(for: error)
        }
    }

    /// Claims this phone's existing rows once, then syncs.
    func prepareSignedInStore(context: ModelContext, container: ModelContainer) async {
        guard let uid else { return }
        do {
            try AccountScope.claimUnownedRecords(uid: uid, context: context)
        } catch {
            statusMessage = "Signed in, but the workouts on this phone couldn't be attached to the account."
        }
        refreshOnboarding()
        // Duplicate library ids crash the next download. Collapse them before sync reads the store.
        _ = try? LibraryRepair.collapseDuplicates(uid: uid, context: context)
        await AccountSyncService.sync(uid: uid, context: context)
        if (try?  LibraryRepair.collapseDuplicates(uid: uid, context: context)) == true {
            await AccountSyncService.sync(uid: uid, context: context)
        }
    }

    func refreshOnboarding() {
        let uid = AccountScope.currentUID
        guard !uid.isEmpty else {
            onboardingComplete = false
            return
        }
        onboardingComplete = UserDefaults.standard.bool(forKey: AccountScope.onboardingKey(for: uid))
    }

    /// Records that this account started its split, so the root screen can show the tabs.
    func completeOnboarding() {
        let uid = AccountScope.currentUID
        guard !uid.isEmpty else { return }
        UserDefaults.standard.set(true, forKey: SettingsKeys.hasCompletedOnboarding)
        UserDefaults.standard.set(true, forKey: AccountScope.onboardingKey(for: uid))
        onboardingComplete = true
    }

    private func authenticate(email: String, password: String, context: ModelContext, create: Bool) async {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@") else {
            statusMessage = "Enter a valid email address."
            return
        }
        guard password.count >= 6 else {
            statusMessage = "Password must be at least 6 characters."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let result: AuthDataResult
            if create {
                result = try await Auth.auth().createUser(withEmail: trimmed, password: password)
            } else {
                result = try await Auth.auth().signIn(withEmail: trimmed, password: password)
            }
            apply(result.user)
            statusMessage = nil
            await prepareSignedInStore(context: context, container: context.container)
        } catch {
            statusMessage = message(for: error)
        }
    }

    private func apply(_ user: User?) {
        uid = user?.uid
        email = user?.email
        AccountScope.setUID(user?.uid)
        refreshOnboarding()
    }

    private func message(for error: Error) -> String {
        let code = AuthErrorCode(rawValue: (error as NSError).code)
        switch code {
        case .wrongPassword, .invalidCredential, .userNotFound, .invalidEmail:
            return "Email or password is incorrect."
        case .emailAlreadyInUse:
            return "An account already uses that email. Sign in instead."
        case .weakPassword:
            return "Password must be at least 6 characters."
        case .networkError:
            return "You're offline. Connect to the internet to sign in."
        case .operationNotAllowed:
            return "This sign-in method is not enabled in Firebase yet."
        default:
            return error.localizedDescription
        }
    }

    private static func presentingViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private static func randomNonce(length: Int = 32) -> String {
        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            var random: UInt8 = 0
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
            if status != errSecSuccess { continue }
            if random < characters.count {
                result.append(characters[Int(random)])
                remaining -= 1
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

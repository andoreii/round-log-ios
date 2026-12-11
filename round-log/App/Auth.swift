import AuthenticationServices
import CryptoKit
import Supabase
import SwiftUI

struct AuthUser: Codable, Equatable {
    var id: String
    var name: String
    var email: String
    var provider: String
}

enum AuthError: LocalizedError {
    case invalid(String)
    case notice(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalid(let m), .notice(let m): m
        case .cancelled: nil
        }
    }
}

let supabase = SupabaseClient(
    supabaseURL: Secrets.supabaseURL,
    supabaseKey: Secrets.supabaseKey,
    options: SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true))
)

@MainActor
protocol AuthService {
    func signIn(email: String, password: String) async throws -> AuthUser
    func signUp(name: String, email: String, password: String) async throws -> AuthUser
    func signInWithApple() async throws -> AuthUser
    func sendPasswordReset(email: String) async throws
    func session(from url: URL) async throws -> AuthUser
    func setPassword(_ password: String) async throws -> AuthUser
    func signOut() async
}

@MainActor
final class SupabaseAuthService: AuthService {
    private let apple = AppleSignIn()

    func signIn(email: String, password: String) async throws -> AuthUser {
        try await call { AuthUser(try await supabase.auth.signIn(email: email, password: password).user) }
    }

    func signUp(name: String, email: String, password: String) async throws -> AuthUser {
        try await call {
            switch try await supabase.auth.signUp(email: email, password: password, data: ["name": .string(name)], redirectTo: AuthLink.confirm) {
            case .session(let s): return AuthUser(s.user)
            case .user: throw AuthError.notice("Check your email to confirm your account, then sign in.")
            }
        }
    }

    func signInWithApple() async throws -> AuthUser {
        let nonce = UUID().uuidString + UUID().uuidString
        let cred = try await apple.request(nonce: nonce)
        guard let data = cred.identityToken, let token = String(data: data, encoding: .utf8) else {
            throw AuthError.invalid("Apple didn't return a sign-in token.")
        }
        var user = try await call {
            AuthUser(try await supabase.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: token, nonce: nonce)).user)
        }
        let name = [cred.fullName?.givenName, cred.fullName?.familyName].compactMap { $0 }.joined(separator: " ")
        if user.name.isEmpty, !name.isEmpty {
            user.name = name
            _ = try? await supabase.auth.update(user: UserAttributes(data: ["name": .string(name)]))
        }
        return user
    }

    func sendPasswordReset(email: String) async throws {
        try await call { try await supabase.auth.resetPasswordForEmail(email, redirectTo: AuthLink.recovery) }
    }

    func session(from url: URL) async throws -> AuthUser {
        try await call { AuthUser(try await supabase.auth.session(from: url).user) }
    }

    func setPassword(_ password: String) async throws -> AuthUser {
        try await call { AuthUser(try await supabase.auth.update(user: UserAttributes(password: password))) }
    }

    func signOut() async {
        try? await supabase.auth.signOut(scope: .local)
    }

    private func call<T>(_ op: () async throws -> T) async throws -> T {
        do { return try await op() }
        catch let e as AuthError { throw e }
        catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost].contains(e.code) {
            throw AuthError.invalid("You're offline. Signing in needs a connection.")
        } catch {
            throw AuthError.invalid(error.localizedDescription)
        }
    }
}

enum AuthLink {
    static let confirm = URL(string: "roundlog://confirm")!
    static let recovery = URL(string: "roundlog://recovery")!

    static func error(in url: URL) -> String? {
        var c = URLComponents()
        c.query = [URLComponents(url: url, resolvingAgainstBaseURL: false)?.query, url.fragment].compactMap { $0 }.joined(separator: "&")
        let items = c.queryItems ?? []
        let value = items.first { $0.name == "error_description" }?.value ?? items.first { $0.name == "error" }?.value
        return value?.replacingOccurrences(of: "+", with: " ")
    }
}

extension AuthUser {
    init(_ u: User) {
        self.init(id: u.id.uuidString, name: u.userMetadata["name"]?.stringValue ?? "", email: u.email ?? "",
                  provider: u.appMetadata["provider"]?.stringValue ?? "email")
    }
}

@MainActor
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

    func request(nonce: String) async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { cont in
            continuation = cont
            let req = ASAuthorizationAppleIDProvider().createRequest()
            req.requestedScopes = [.fullName, .email]
            req.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            let c = ASAuthorizationController(authorizationRequests: [req])
            c.delegate = self
            c.presentationContextProvider = self
            c.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        Task { @MainActor in
            if let cred = authorization.credential as? ASAuthorizationAppleIDCredential {
                continuation?.resume(returning: cred)
            } else {
                continuation?.resume(throwing: AuthError.invalid("Apple didn't return an account."))
            }
            continuation = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in
            let canceled = (error as? ASAuthorizationError)?.code == .canceled
            continuation?.resume(throwing: canceled ? AuthError.cancelled : AuthError.invalid("Sign in with Apple didn't finish. \(error.localizedDescription)"))
            continuation = nil
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }
}

@Observable
@MainActor
final class AuthStore {
    private(set) var user: AuthUser?
    let service: AuthService

    init(service: AuthService? = nil) {
        self.service = service ?? SupabaseAuthService()
        if let data = UserDefaults.standard.data(forKey: "auth.user"), let u = try? JSONDecoder().decode(AuthUser.self, from: data),
           UUID(uuidString: u.id) != nil {
            user = u
        }
    }

    func set(_ u: AuthUser) {
        user = u
        UserDefaults.standard.set(try? JSONEncoder().encode(u), forKey: "auth.user")
        if !u.name.isEmpty, (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").isEmpty {
            UserDefaults.standard.set(u.name, forKey: SettingsKey.name)
        }
    }

    func signOut() async {
        await service.signOut()
        user = nil
        UserDefaults.standard.removeObject(forKey: "auth.user")
    }
}

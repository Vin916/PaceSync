import Foundation
import AuthenticationServices
import SwiftUI

@MainActor
class AuthManager: NSObject, ObservableObject {
    @Published var isAuthenticated = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var currentUser: UserInfo?
    
    private var webAuthSession: ASWebAuthenticationSession?
    
    // Backend server URL - change this to your deployed server URL
    static let backendURL = "http://127.0.0.1:3000"
    
    struct UserInfo {
        let id: String
        let displayName: String?
    }
    
    override init() {
        super.init()
        // Check for existing token on launch
        if let token = KeychainHelper.getAccessToken(),
           let userId = KeychainHelper.getUserId() {
            self.isAuthenticated = true
            self.currentUser = UserInfo(id: userId, displayName: KeychainHelper.getDisplayName())
            print("✅ Restored session for user: \(userId)")
        }
    }
    
    func startSpotifyAuth() {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                // Get auth URL from backend
                guard let url = URL(string: "\(Self.backendURL)/auth/spotify/start") else {
                    throw AuthError.invalidURL
                }
                
                let (data, response) = try await URLSession.shared.data(from: url)
                
                guard let httpResponse = response as? HTTPURLResponse,
                      httpResponse.statusCode == 200 else {
                    throw AuthError.serverError
                }
                
                struct AuthStartResponse: Codable {
                    let authUrl: String
                    let state: String
                }
                
                let authResponse = try JSONDecoder().decode(AuthStartResponse.self, from: data)
                
                guard let authURL = URL(string: authResponse.authUrl) else {
                    throw AuthError.invalidURL
                }
                
                // Open web auth session
                await openAuthSession(url: authURL)
                
            } catch {
                self.isLoading = false
                self.errorMessage = error.localizedDescription
            }
        }
    }
    
    private func openAuthSession(url: URL) async {
        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: "pacesync"
        ) { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self = self else { return }
                
                self.isLoading = false
                
                if let error = error {
                    if (error as NSError).code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        // User cancelled - don't show error
                        return
                    }
                    self.errorMessage = error.localizedDescription
                    return
                }
                
                // Handle the callback URL
                if let callbackURL = callbackURL {
                    self.handleCallbackURL(callbackURL)
                }
            }
        }
        
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        
        self.webAuthSession = session
        session.start()
    }
    
    private func handleCallbackURL(_ url: URL) {
        print("📱 Received callback URL: \(url)")
        
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let queryItems = components.queryItems else {
            errorMessage = "Invalid callback URL"
            return
        }
        
        // Check for error
        if let error = queryItems.first(where: { $0.name == "error" })?.value {
            print("❌ OAuth error: \(error)")
            handleAuthError(error)
            return
        }
        
        // Extract tokens
        if let accessToken = queryItems.first(where: { $0.name == "access_token" })?.value,
           let userId = queryItems.first(where: { $0.name == "user_id" })?.value {
            let displayName = queryItems.first(where: { $0.name == "display_name" })?.value
            let refreshToken = queryItems.first(where: { $0.name == "refresh_token" })?.value
            handleAuthSuccess(
                accessToken: accessToken,
                userId: userId,
                displayName: displayName,
                refreshToken: refreshToken
            )
        } else {
            errorMessage = "Missing authentication data"
        }
    }
    
    func handleAuthSuccess(accessToken: String, userId: String, displayName: String?, refreshToken: String? = nil) {
        // Save to Keychain
        KeychainHelper.saveAccessToken(accessToken)
        KeychainHelper.saveUserId(userId)
        if let refreshToken {
            KeychainHelper.saveRefreshToken(refreshToken)
        }
        if let displayName = displayName {
            KeychainHelper.saveDisplayName(displayName)
        }
        
        self.currentUser = UserInfo(id: userId, displayName: displayName)
        self.isAuthenticated = true
        self.isLoading = false
        self.errorMessage = nil
        
        print("✅ Successfully authenticated: \(displayName ?? userId)")
    }
    
    func handleAuthError(_ error: String) {
        self.errorMessage = "Authentication failed: \(error)"
        self.isLoading = false
    }
    
    func logout() {
        KeychainHelper.clearAll()
        self.isAuthenticated = false
        self.currentUser = nil
        print("👋 Logged out")
    }
    
    enum AuthError: LocalizedError {
        case invalidURL
        case serverError
        case cancelled
        
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Invalid server URL"
            case .serverError: return "Server error. Please try again."
            case .cancelled: return "Authentication cancelled"
            }
        }
    }
}

extension AuthManager: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            return ASPresentationAnchor()
        }
        return window
    }
}

import SwiftUI

@main
struct PaceSyncApp: App {
    @StateObject private var authManager = AuthManager()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authManager)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
        }
    }
    
    private func handleIncomingURL(_ url: URL) {
        // Handle OAuth callback from Spotify
        // URL format: pacesync://auth/callback?access_token=...&user_id=...&display_name=...
        guard url.scheme == "pacesync",
              url.host == "auth",
              url.path == "/callback" else {
            return
        }
        
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let queryItems = components.queryItems else {
            return
        }
        
        // Check for error
        if let error = queryItems.first(where: { $0.name == "error" })?.value {
            print("OAuth error: \(error)")
            authManager.handleAuthError(error)
            return
        }
        
        // Extract tokens
        if let accessToken = queryItems.first(where: { $0.name == "access_token" })?.value,
           let userId = queryItems.first(where: { $0.name == "user_id" })?.value {
            let displayName = queryItems.first(where: { $0.name == "display_name" })?.value
            authManager.handleAuthSuccess(accessToken: accessToken, userId: userId, displayName: displayName)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        Group {
            if authManager.isAuthenticated {
                HomeView()
            } else {
                OnboardingView()
            }
        }
        .animation(.easeInOut, value: authManager.isAuthenticated)
    }
}

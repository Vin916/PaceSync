import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color.black, Color(red: 0.1, green: 0.1, blue: 0.2)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 40) {
                Spacer()
                
                // Logo and title
                VStack(spacing: 16) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 80))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.green, .cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    
                    Text("PaceSync")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text("Music that matches your stride")
                        .font(.title3)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                // Features list
                VStack(alignment: .leading, spacing: 20) {
                    FeatureRow(
                        icon: "figure.run",
                        title: "Choose Your Run Type",
                        description: "Easy, Steady, or Workout"
                    )
                    
                    FeatureRow(
                        icon: "metronome",
                        title: "Set Your Pace",
                        description: "We'll recommend the perfect BPM"
                    )
                    
                    FeatureRow(
                        icon: "music.note.list",
                        title: "Build Your Playlist",
                        description: "Search and create Spotify playlists"
                    )
                }
                .padding(.horizontal, 30)
                
                Spacer()
                
                // Connect button
                VStack(spacing: 16) {
                    Button(action: {
                        authManager.startSpotifyAuth()
                    }) {
                        HStack(spacing: 12) {
                            if authManager.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            } else {
                                Image(systemName: "link")
                                    .font(.title3.bold())
                            }
                            Text("Connect with Spotify")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Color(red: 0.12, green: 0.84, blue: 0.38)) // Spotify green
                        .foregroundColor(.black)
                        .cornerRadius(28)
                    }
                    .disabled(authManager.isLoading)
                    
                    if let error = authManager.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                    }
                    
                    Text("We'll never post without your permission")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 40)
            }
        }
    }
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.green)
                .frame(width: 44, height: 44)
                .background(Color.green.opacity(0.15))
                .cornerRadius(12)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.white)
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
        }
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AuthManager())
}

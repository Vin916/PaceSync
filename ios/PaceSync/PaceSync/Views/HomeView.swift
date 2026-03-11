import SwiftUI

struct HomeView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var playlistStore: PlaylistStore
    @State private var selectedTab: Int = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            RunSelectorTab()
                .tabItem {
                    Image(systemName: "figure.run")
                    Text("Select Type of Run")
                }
                .tag(0)
            
            SavedPlaylistsView()
                .tabItem {
                    Image(systemName: "music.note.list")
                    Text("My Playlists")
                }
                .tag(1)
        }
        .tint(.green)
    }
}

struct RunSelectorTab: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var selectedRunType: RunType?
    @State private var showingPaceInput = false
    @State private var showingProfile = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                    
                    Spacer()
                    
                    VStack(spacing: 32) {
                        Text("What kind of run today?")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        
                        VStack(spacing: 16) {
                            ForEach(RunType.allCases) { runType in
                                RunTypeCard(runType: runType) {
                                    if runType.isAvailable {
                                        selectedRunType = runType
                                        showingPaceInput = true
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    Spacer()
                    Spacer()
                }
            }
            .navigationDestination(isPresented: $showingPaceInput) {
                if let runType = selectedRunType {
                    PaceInputView(runType: runType)
                }
            }
            .sheet(isPresented: $showingProfile) {
                ProfileSheet()
            }
        }
    }
    
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("PaceSync")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                
                if let user = authManager.currentUser {
                    Text("Hi, \(user.displayName ?? "Runner")!")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
            }
            
            Spacer()
            
            Button(action: { showingProfile = true }) {
                Image(systemName: "person.circle.fill")
                    .font(.title)
                    .foregroundColor(.green)
            }
        }
    }
}

struct RunTypeCard: View {
    let runType: RunType
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(runType.emoji)
                    .font(.system(size: 36))
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(runType.rawValue)
                            .font(.title3.bold())
                            .foregroundColor(runType.isAvailable ? .white : .gray)
                        
                        if !runType.isAvailable {
                            Text("Coming Soon")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(0.2))
                                .cornerRadius(8)
                        }
                    }
                    
                    Text(runType.description)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    
                    if runType.isAvailable {
                        Text(runType.suggestedPaceRange)
                            .font(.caption)
                            .foregroundColor(runType.color)
                    }
                }
                
                Spacer()
                
                if runType.isAvailable {
                    Image(systemName: "chevron.right")
                        .foregroundColor(.gray)
                }
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(
                                runType.isAvailable ? runType.color.opacity(0.3) : Color.gray.opacity(0.2),
                                lineWidth: 1
                            )
                    )
            )
        }
        .disabled(!runType.isAvailable)
        .opacity(runType.isAvailable ? 1 : 0.6)
    }
}

struct ProfileSheet: View {
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 30) {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.green)
                    
                    VStack(spacing: 8) {
                        if let user = authManager.currentUser {
                            Text(user.displayName ?? "Runner")
                                .font(.title2.bold())
                                .foregroundColor(.white)
                            
                            Text("Spotify ID: \(user.id)")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        authManager.logout()
                        dismiss()
                    }) {
                        HStack {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                            Text("Disconnect Spotify")
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.red.opacity(0.2))
                        .foregroundColor(.red)
                        .cornerRadius(12)
                    }
                    .padding(.horizontal, 30)
                    .padding(.bottom, 30)
                }
                .padding(.top, 40)
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(.green)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthManager())
        .environmentObject(PlaylistStore())
}

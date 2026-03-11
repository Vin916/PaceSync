import SwiftUI

struct SavedPlaylistsView: View {
    @EnvironmentObject var playlistStore: PlaylistStore
    @EnvironmentObject var authManager: AuthManager
    @State private var showingProfile = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if playlistStore.savedPlaylists.isEmpty {
                    emptyState
                } else {
                    playlistList
                }
            }
            .navigationTitle("My Playlists")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingProfile = true }) {
                        Image(systemName: "person.circle.fill")
                            .font(.title3)
                            .foregroundColor(.green)
                    }
                }
            }
            .sheet(isPresented: $showingProfile) {
                ProfileSheet()
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "music.note.list")
                .font(.system(size: 60))
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No Playlists Yet")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text("Generate a playlist from the\n\"Select Type of Run\" tab to get started")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            
            Spacer()
        }
    }
    
    private var playlistList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(playlistStore.savedPlaylists) { playlist in
                    SavedPlaylistCard(playlist: playlist)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }
}

struct SavedPlaylistCard: View {
    let playlist: SavedPlaylist
    @EnvironmentObject var playlistStore: PlaylistStore
    
    private var runTypeColor: Color {
        switch playlist.runType {
        case "Easy": return .green
        case "Steady": return .yellow
        case "Workout": return .red
        default: return .gray
        }
    }
    
    private var runTypeEmoji: String {
        switch playlist.runType {
        case "Easy": return "🟢"
        case "Steady": return "🟡"
        case "Workout": return "🔴"
        default: return "🎯"
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                // Run type indicator
                Text(runTypeEmoji)
                    .font(.title)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(playlist.name)
                        .font(.headline)
                        .foregroundColor(.white)
                    
                    HStack(spacing: 8) {
                        Label(playlist.bpmRange, systemImage: "metronome")
                            .font(.caption)
                            .foregroundColor(runTypeColor)
                        
                        Text("•")
                            .foregroundColor(.gray)
                        
                        Text("\(playlist.trackCount) songs")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    
                    Text(playlist.createdAt, style: .date)
                        .font(.caption2)
                        .foregroundColor(.gray.opacity(0.7))
                }
                
                Spacer()
                
                // Open in Spotify button
                if let url = URL(string: playlist.spotifyURL) {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.circle.fill")
                            .font(.title2)
                            .foregroundColor(.green)
                    }
                }
            }
            .padding(16)
        }
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(white: 0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(runTypeColor.opacity(0.25), lineWidth: 1)
                )
        )
        .contextMenu {
            Button(role: .destructive) {
                playlistStore.removePlaylist(playlist)
            } label: {
                Label("Remove from PaceSync", systemImage: "trash")
            }
        }
    }
}

#Preview {
    SavedPlaylistsView()
        .environmentObject(PlaylistStore())
        .environmentObject(AuthManager())
}

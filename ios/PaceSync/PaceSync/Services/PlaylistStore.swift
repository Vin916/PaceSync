import Foundation

@MainActor
class PlaylistStore: ObservableObject {
    @Published var savedPlaylists: [SavedPlaylist] = []
    
    private let storageKey = "pacesync_saved_playlists"
    
    init() {
        loadPlaylists()
    }
    
    func addPlaylist(_ playlist: SavedPlaylist) {
        savedPlaylists.insert(playlist, at: 0)
        savePlaylists()
    }
    
    func removePlaylist(_ playlist: SavedPlaylist) {
        savedPlaylists.removeAll { $0.id == playlist.id }
        savePlaylists()
    }
    
    private func savePlaylists() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(savedPlaylists) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
    
    private func loadPlaylists() {
        let decoder = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let playlists = try? decoder.decode([SavedPlaylist].self, from: data) {
            savedPlaylists = playlists
        }
    }
}

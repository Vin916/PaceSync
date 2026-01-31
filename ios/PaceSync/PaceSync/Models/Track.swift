import Foundation

struct Track: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let uri: String
    let name: String
    let artists: String
    let album: String
    let albumArt: String?
    let albumArtSmall: String?
    let durationMs: Int
    let previewUrl: String?
    let explicit: Bool?
    
    var formattedDuration: String {
        let totalSeconds = durationMs / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    static func == (lhs: Track, rhs: Track) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct SearchResponse: Codable {
    let tracks: [Track]
    let total: Int
    let query: String
}

struct PlaylistResponse: Codable {
    let success: Bool
    let playlist: PlaylistInfo
}

struct PlaylistInfo: Codable {
    let id: String
    let name: String
    let url: String
    let uri: String
    let trackCount: Int
}

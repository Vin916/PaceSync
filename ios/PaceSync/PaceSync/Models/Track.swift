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
    var bpm: Int?
    var genres: [String]?
    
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

struct BPMFilterResponse: Codable {
    let exactMatch: [Track]
    let closeMatch: [Track]
    let topHitsMatch: [Track]
    let totalScanned: Int
    
    init(exactMatch: [Track], closeMatch: [Track], topHitsMatch: [Track] = [], totalScanned: Int) {
        self.exactMatch = exactMatch
        self.closeMatch = closeMatch
        self.topHitsMatch = topHitsMatch
        self.totalScanned = totalScanned
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exactMatch = try container.decode([Track].self, forKey: .exactMatch)
        closeMatch = try container.decode([Track].self, forKey: .closeMatch)
        topHitsMatch = try container.decodeIfPresent([Track].self, forKey: .topHitsMatch) ?? []
        totalScanned = try container.decode(Int.self, forKey: .totalScanned)
    }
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

struct SavedPlaylist: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let runType: String
    let pace: String
    let bpmRange: String
    let trackCount: Int
    let spotifyURL: String
    let createdAt: Date
}

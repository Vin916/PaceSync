import Foundation

actor APIService {
    static let shared = APIService()
    
    private let baseURL = AuthManager.backendURL
    
    private init() {}
    
    // MARK: - Search Tracks
    
    func searchTracks(query: String, limit: Int = 20) async throws -> [Track] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return []
        }
        
        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        guard let url = URL(string: "\(baseURL)/spotify/search?q=\(encodedQuery)&limit=\(limit)") else {
            throw APIError.invalidURL
        }
        
        let (data, httpResponse) = try await authorizedData(for: URLRequest(url: url))
        
        switch httpResponse.statusCode {
        case 200:
            let searchResponse = try JSONDecoder().decode(SearchResponse.self, from: data)
            return searchResponse.tracks
        case 401:
            throw APIError.tokenExpired
        default:
            throw APIError.serverError(statusCode: httpResponse.statusCode)
        }
    }
    
    // MARK: - Fetch User Library Tracks Filtered by BPM
    
    func fetchMyTracksWithBPM(minBpm: Int, maxBpm: Int) async throws -> BPMFilterResponse {
        guard let url = URL(string: "\(baseURL)/spotify/my-tracks-with-bpm?minBpm=\(minBpm)&maxBpm=\(maxBpm)") else {
            throw APIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        
        let (data, httpResponse) = try await authorizedData(for: request)
        
        switch httpResponse.statusCode {
        case 200:
            return try JSONDecoder().decode(BPMFilterResponse.self, from: data)
        case 401:
            throw APIError.tokenExpired
        default:
            throw APIError.serverError(statusCode: httpResponse.statusCode)
        }
    }
    
    // MARK: - Create Playlist
    
    func createPlaylist(name: String, trackUris: [String], description: String? = nil) async throws -> PlaylistInfo {
        guard !trackUris.isEmpty else {
            throw APIError.noTracksSelected
        }
        
        guard let url = URL(string: "\(baseURL)/spotify/create-playlist") else {
            throw APIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "name": name,
            "trackUris": trackUris,
            "description": description ?? "Created with PaceSync 🏃"
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, httpResponse) = try await authorizedData(for: request)
        
        switch httpResponse.statusCode {
        case 200, 201:
            let playlistResponse = try JSONDecoder().decode(PlaylistResponse.self, from: data)
            return playlistResponse.playlist
        case 401:
            throw APIError.tokenExpired
        default:
            throw APIError.serverError(statusCode: httpResponse.statusCode)
        }
    }
    
    // MARK: - Authorized Requests
    
    private func authorizedData(for request: URLRequest, retryOnUnauthorized: Bool = true) async throws -> (Data, HTTPURLResponse) {
        var request = request
        guard let accessToken = KeychainHelper.getAccessToken() else {
            throw APIError.notAuthenticated
        }
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        if httpResponse.statusCode == 401, retryOnUnauthorized {
            try await refreshAccessToken()
            return try await authorizedData(for: request, retryOnUnauthorized: false)
        }
        
        return (data, httpResponse)
    }
    
    private func refreshAccessToken() async throws {
        guard let refreshToken = KeychainHelper.getRefreshToken() else {
            throw APIError.tokenExpired
        }
        
        guard let url = URL(string: "\(baseURL)/auth/refresh") else {
            throw APIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        var body: [String: String] = ["refreshToken": refreshToken]
        if let userId = KeychainHelper.getUserId() {
            body["userId"] = userId
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw APIError.tokenExpired
        }
        
        struct RefreshResponse: Codable {
            let accessToken: String
            let refreshToken: String?
        }
        
        let decoded = try JSONDecoder().decode(RefreshResponse.self, from: data)
        KeychainHelper.saveAccessToken(decoded.accessToken)
        if let newRefreshToken = decoded.refreshToken {
            KeychainHelper.saveRefreshToken(newRefreshToken)
        }
    }
}

struct UserResponse: Codable {
    let id: String
    let displayName: String?
    let email: String?
    let country: String?
    let product: String?
}

enum APIError: LocalizedError {
    case notAuthenticated
    case tokenExpired
    case invalidURL
    case invalidResponse
    case serverError(statusCode: Int)
    case noTracksSelected
    case networkError(Error)
    
    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Please connect your Spotify account"
        case .tokenExpired:
            return "Session expired. Please log in again."
        case .invalidURL:
            return "Invalid request"
        case .invalidResponse:
            return "Invalid server response"
        case .serverError(let code):
            return "Server error (code: \(code))"
        case .noTracksSelected:
            return "Please select at least one track"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

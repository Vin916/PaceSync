import SwiftUI

struct PlaylistBuilderView: View {
    let runType: RunType
    let pace: Pace
    let bpmRange: BPMCalculator.BPMRange
    
    @EnvironmentObject var playlistStore: PlaylistStore
    @Environment(\.dismiss) var dismiss
    
    @State private var exactMatches: [Track] = []
    @State private var closeMatches: [Track] = []
    @State private var totalScanned: Int = 0
    @State private var addedTracks: [Track] = []
    @State private var isLoading = true
    @State private var isCreatingPlaylist = false
    @State private var errorMessage: String?
    @State private var showingSuccess = false
    @State private var createdPlaylistURL: String?
    @State private var loadingMessage = "Scanning your library..."
    
    private var playlistName: String {
        "\(pace.formatted)/mi \(runType.rawValue)"
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                headerSection
                
                if isLoading {
                    loadingView
                } else if exactMatches.isEmpty && closeMatches.isEmpty {
                    emptyView
                } else {
                    songList
                }
                
                if !addedTracks.isEmpty && !isLoading {
                    bottomBar
                }
            }
        }
        .navigationTitle("Build Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await fetchBPMTracks()
        }
        .alert("Error", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(isPresented: $showingSuccess) {
            PlaylistCreatedView(
                playlistName: playlistName,
                playlistURL: createdPlaylistURL,
                trackCount: addedTracks.count
            ) {
                showingSuccess = false
                dismiss()
            }
        }
    }
    
    private var headerSection: some View {
        HStack(spacing: 12) {
            Text(runType.emoji)
                .font(.title2)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("\(runType.rawValue) Run • \(pace.formattedWithUnit)")
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                
                Text("Target: \(bpmRange.formatted)")
                    .font(.caption)
                    .foregroundColor(runType.color)
            }
            
            Spacer()
            
            if !isLoading {
                Text("\(totalScanned) songs scanned")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(white: 0.08))
    }
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            Spacer()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .green))
                .scaleEffect(1.5)
            Text(loadingMessage)
                .font(.headline)
                .foregroundColor(.white)
            Text("Analyzing BPM of songs in your\nplaylists and saved songs...")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            Spacer()
        }
    }
    
    private var emptyView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundColor(.gray)
            Text("No matching songs found")
                .font(.headline)
                .foregroundColor(.white)
            Text("No songs in your library match\n\(bpmRange.formatted) (±5 BPM)")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            Spacer()
        }
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // Exact matches section
                if !exactMatches.isEmpty {
                    sectionHeader(
                        title: "Perfect Match",
                        subtitle: "\(bpmRange.formatted)",
                        count: exactMatches.count
                    )
                    
                    ForEach(exactMatches) { track in
                        BPMTrackRow(
                            track: track,
                            isAdded: addedTracks.contains(track),
                            accentColor: runType.color
                        ) {
                            toggleTrack(track)
                        }
                    }
                }
                
                // Close matches section
                if !closeMatches.isEmpty {
                    sectionHeader(
                        title: "Close Match",
                        subtitle: "±5 BPM",
                        count: closeMatches.count
                    )
                    
                    ForEach(closeMatches) { track in
                        BPMTrackRow(
                            track: track,
                            isAdded: addedTracks.contains(track),
                            accentColor: .orange
                        ) {
                            toggleTrack(track)
                        }
                    }
                }
            }
            .padding(.bottom, addedTracks.isEmpty ? 20 : 100)
        }
    }
    
    private func sectionHeader(title: String, subtitle: String, count: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            Spacer()
            Text("\(count) songs")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }
    
    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider().background(Color.gray.opacity(0.3))
            
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(addedTracks.count) songs added")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(playlistName)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: createPlaylist) {
                    HStack(spacing: 8) {
                        if isCreatingPlaylist {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text("Generate")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color(red: 0.12, green: 0.84, blue: 0.38))
                    .foregroundColor(.black)
                    .cornerRadius(24)
                }
                .disabled(isCreatingPlaylist)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color(white: 0.08))
        }
    }
    
    // MARK: - Actions
    
    private func fetchBPMTracks() async {
        isLoading = true
        loadingMessage = "Scanning your library..."
        
        do {
            let response = try await APIService.shared.fetchMyTracksWithBPM(
                minBpm: bpmRange.min,
                maxBpm: bpmRange.max
            )
            
            await MainActor.run {
                self.exactMatches = response.exactMatch
                self.closeMatches = response.closeMatch
                self.totalScanned = response.totalScanned
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.errorMessage = error.localizedDescription
            }
        }
    }
    
    private func toggleTrack(_ track: Track) {
        if let index = addedTracks.firstIndex(of: track) {
            addedTracks.remove(at: index)
        } else {
            addedTracks.append(track)
        }
    }
    
    private func createPlaylist() {
        guard !addedTracks.isEmpty else {
            errorMessage = "Please add at least one track"
            return
        }
        
        isCreatingPlaylist = true
        
        Task {
            do {
                let trackUris = addedTracks.map { $0.uri }
                let description = "🏃 \(runType.rawValue) run at \(pace.formattedWithUnit) (\(bpmRange.formatted)) – Built with PaceSync"
                
                let playlist = try await APIService.shared.createPlaylist(
                    name: playlistName,
                    trackUris: trackUris,
                    description: description
                )
                
                // Save to local playlist store
                let savedPlaylist = SavedPlaylist(
                    id: playlist.id,
                    name: playlistName,
                    runType: runType.rawValue,
                    pace: pace.formattedWithUnit,
                    bpmRange: bpmRange.formatted,
                    trackCount: addedTracks.count,
                    spotifyURL: playlist.url,
                    createdAt: Date()
                )
                
                await MainActor.run {
                    playlistStore.addPlaylist(savedPlaylist)
                    self.createdPlaylistURL = playlist.url
                    self.isCreatingPlaylist = false
                    self.showingSuccess = true
                }
            } catch {
                await MainActor.run {
                    self.isCreatingPlaylist = false
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct BPMTrackRow: View {
    let track: Track
    let isAdded: Bool
    let accentColor: Color
    let onTap: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Album art
            AsyncImage(url: URL(string: track.albumArtSmall ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Rectangle()
                        .fill(Color(white: 0.2))
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 50, height: 50)
            .cornerRadius(6)
            
            // Track info
            VStack(alignment: .leading, spacing: 3) {
                Text(track.name)
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text(track.artists)
                    .font(.caption)
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // BPM badge
            if let bpm = track.bpm {
                Text("\(bpm)")
                    .font(.caption.bold())
                    .foregroundColor(accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(accentColor.opacity(0.15))
                    .cornerRadius(8)
            }
            
            // Add/remove button
            Button(action: onTap) {
                Image(systemName: isAdded ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title2)
                    .foregroundColor(isAdded ? .green : .gray)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(
            isAdded ? Color.green.opacity(0.05) : Color.clear
        )
    }
}

// Keep the existing PlaylistCreatedView in SongPickerView.swift

import SwiftUI

struct SongPickerView: View {
    let runType: RunType
    let pace: Pace
    let bpmRange: BPMCalculator.BPMRange
    
    @Environment(\.dismiss) var dismiss
    @State private var searchQuery = ""
    @State private var searchResults: [Track] = []
    @State private var selectedTracks: Set<Track> = []
    @State private var isSearching = false
    @State private var isCreatingPlaylist = false
    @State private var errorMessage: String?
    @State private var showingSuccess = false
    @State private var createdPlaylistURL: String?
    @State private var searchTask: Task<Void, Never>?
    
    private var playlistName: String {
        "PaceSync – \(runType.rawValue) – \(pace.formattedWithUnit)"
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header info
                headerSection
                
                // Search bar
                searchBar
                
                // Content
                if isSearching {
                    loadingView
                } else if !searchResults.isEmpty {
                    trackList
                } else if !searchQuery.isEmpty {
                    emptyResultsView
                } else {
                    suggestionsView
                }
                
                // Bottom bar with selected count and create button
                if !selectedTracks.isEmpty {
                    bottomBar
                }
            }
        }
        .navigationTitle("Find Songs")
        .navigationBarTitleDisplayMode(.inline)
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
                trackCount: selectedTracks.count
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
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(white: 0.08))
    }
    
    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
            
            TextField("Search songs, artists...", text: $searchQuery)
                .foregroundColor(.white)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onChange(of: searchQuery) { _, newValue in
                    performSearch(query: newValue)
                }
            
            if !searchQuery.isEmpty {
                Button(action: {
                    searchQuery = ""
                    searchResults = []
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
            }
        }
        .padding(12)
        .background(Color(white: 0.15))
        .cornerRadius(12)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .green))
                .scaleEffect(1.2)
            Text("Searching...")
                .font(.subheadline)
                .foregroundColor(.gray)
            Spacer()
        }
    }
    
    private var trackList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(searchResults) { track in
                    TrackRow(
                        track: track,
                        isSelected: selectedTracks.contains(track)
                    ) {
                        toggleTrackSelection(track)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .padding(.bottom, selectedTracks.isEmpty ? 20 : 100)
        }
    }
    
    private var emptyResultsView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundColor(.gray)
            Text("No results found")
                .font(.headline)
                .foregroundColor(.white)
            Text("Try a different search term")
                .font(.subheadline)
                .foregroundColor(.gray)
            Spacer()
        }
    }
    
    private var suggestionsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Suggested Searches")
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.top, 20)
            
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(BPMCalculator.suggestSearchTerms(for: bpmRange), id: \.self) { suggestion in
                        Button(action: {
                            searchQuery = suggestion
                            performSearch(query: suggestion)
                        }) {
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .foregroundColor(.green)
                                Text(suggestion)
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "arrow.up.left")
                                    .foregroundColor(.gray)
                                    .font(.caption)
                            }
                            .padding(16)
                            .background(Color(white: 0.1))
                            .cornerRadius(12)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            
            Spacer()
        }
    }
    
    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
                .background(Color.gray.opacity(0.3))
            
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(selectedTracks.count) songs selected")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Tap to create playlist")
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
                            Image(systemName: "plus.circle.fill")
                        }
                        Text("Create")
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
    
    private func performSearch(query: String) {
        // Cancel previous search
        searchTask?.cancel()
        
        let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
        
        guard !trimmedQuery.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }
        
        isSearching = true
        
        searchTask = Task {
            // Debounce
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms
            
            guard !Task.isCancelled else { return }
            
            do {
                let results = try await APIService.shared.searchTracks(query: trimmedQuery)
                
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    self.searchResults = results
                    self.isSearching = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    self.isSearching = false
                    if !(error is CancellationError) {
                        self.errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }
    
    private func toggleTrackSelection(_ track: Track) {
        if selectedTracks.contains(track) {
            selectedTracks.remove(track)
        } else {
            selectedTracks.insert(track)
        }
    }
    
    private func createPlaylist() {
        guard !selectedTracks.isEmpty else {
            errorMessage = "Please select at least one track"
            return
        }
        
        isCreatingPlaylist = true
        
        Task {
            do {
                let trackUris = selectedTracks.map { $0.uri }
                let description = "🏃 \(runType.rawValue) run playlist for \(pace.formattedWithUnit) pace (\(bpmRange.formatted))"
                
                let playlist = try await APIService.shared.createPlaylist(
                    name: playlistName,
                    trackUris: trackUris,
                    description: description
                )
                
                await MainActor.run {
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

struct TrackRow: View {
    let track: Track
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Album art
                AsyncImage(url: URL(string: track.albumArtSmall ?? "")) { phase in
                    switch phase {
                    case .empty:
                        Rectangle()
                            .fill(Color(white: 0.2))
                            .overlay(
                                Image(systemName: "music.note")
                                    .foregroundColor(.gray)
                            )
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    case .failure:
                        Rectangle()
                            .fill(Color(white: 0.2))
                            .overlay(
                                Image(systemName: "music.note")
                                    .foregroundColor(.gray)
                            )
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(width: 56, height: 56)
                .cornerRadius(8)
                
                // Track info
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.name)
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .lineLimit(1)
                    
                    Text(track.artists)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .lineLimit(1)
                    
                    Text("\(track.album) • \(track.formattedDuration)")
                        .font(.caption2)
                        .foregroundColor(.gray.opacity(0.7))
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Selection indicator
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(isSelected ? .green : .gray)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color(white: 0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? Color.green.opacity(0.5) : Color.clear, lineWidth: 1)
                    )
            )
        }
    }
}

struct PlaylistCreatedView: View {
    let playlistName: String
    let playlistURL: String?
    let trackCount: Int
    let onDismiss: () -> Void
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 32) {
                Spacer()
                
                // Success animation
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.green)
                
                VStack(spacing: 12) {
                    Text("Playlist Created!")
                        .font(.title.bold())
                        .foregroundColor(.white)
                    
                    Text(playlistName)
                        .font(.headline)
                        .foregroundColor(.gray)
                    
                    Text("\(trackCount) songs added")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                VStack(spacing: 16) {
                    if let urlString = playlistURL,
                       let url = URL(string: urlString) {
                        Link(destination: url) {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.up.right.square")
                                Text("Open in Spotify")
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(Color(red: 0.12, green: 0.84, blue: 0.38))
                            .foregroundColor(.black)
                            .cornerRadius(28)
                        }
                    }
                    
                    Button(action: onDismiss) {
                        Text("Done")
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(Color(white: 0.15))
                            .foregroundColor(.white)
                            .cornerRadius(28)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 40)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    NavigationStack {
        SongPickerView(
            runType: .easy,
            pace: Pace(minutes: 9, seconds: 0),
            bpmRange: BPMCalculator.BPMRange(min: 158, max: 162)
        )
    }
}

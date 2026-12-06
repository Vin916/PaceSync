import SwiftUI

struct PlaylistBuilderView: View {
    let runType: RunType
    let pace: Pace
    let bpmRange: BPMCalculator.BPMRange
    
    @EnvironmentObject var playlistStore: PlaylistStore
    @Environment(\.dismiss) var dismiss
    
    @State private var exactMatches: [Track] = []
    @State private var closeMatches: [Track] = []
    @State private var topHitsMatches: [Track] = []
    @State private var totalScanned: Int = 0
    @State private var addedTracks: [Track] = []
    @State private var isLoading = true
    @State private var isCreatingPlaylist = false
    @State private var errorMessage: String?
    @State private var showingSuccess = false
    @State private var createdPlaylistURL: String?
    @State private var loadingMessage = "Scanning your library..."
    @State private var selectedGenres: Set<String> = []
    @State private var isGenreFilterExpanded = false
    @State private var genreSearchText = ""
    @FocusState private var isGenreSearchFocused: Bool
    
    private var playlistName: String {
        "\(pace.formatted)/mi \(runType.rawValue)"
    }
    
    private var shouldShowGenreResults: Bool {
        isGenreFilterExpanded || isGenreSearchFocused || !genreSearchText.isEmpty
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                headerSection
                
                if isLoading {
                    loadingView
                } else if exactMatches.isEmpty && closeMatches.isEmpty && topHitsMatches.isEmpty {
                    emptyView
                } else {
                    genreFilterBar
                    
                    if filteredExactMatches.isEmpty && filteredCloseMatches.isEmpty && filteredTopHitsMatches.isEmpty {
                        filteredEmptyView
                    } else {
                        songList
                    }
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
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(totalScanned) songs scanned")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    if !topHitsMatches.isEmpty {
                        Text("\(topHitsMatches.count) top hits")
                            .font(.caption2.bold())
                            .foregroundColor(Color(red: 0.12, green: 0.84, blue: 0.38))
                    }
                }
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
    
    private var availableGenres: [(genre: String, count: Int)] {
        var counts: [String: Int] = [:]
        for track in exactMatches + closeMatches + topHitsMatches {
            for genre in Set(track.genres ?? []) {
                counts[genre, default: 0] += 1
            }
        }
        return counts
            .map { (genre: $0.key, count: $0.value) }
            .sorted {
                if $0.count == $1.count {
                    return $0.genre < $1.genre
                }
                return $0.count > $1.count
            }
    }
    
    private var filteredGenres: [(genre: String, count: Int)] {
        let query = genreSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return availableGenres }
        return availableGenres.filter {
            $0.genre.localizedCaseInsensitiveContains(query)
        }
    }
    
    private var filteredExactMatches: [Track] {
        filterTracks(exactMatches)
    }
    
    private var filteredCloseMatches: [Track] {
        filterTracks(closeMatches)
    }
    
    private var filteredTopHitsMatches: [Track] {
        filterTracks(topHitsMatches)
    }
    
    private func filterTracks(_ tracks: [Track]) -> [Track] {
        guard !selectedGenres.isEmpty else { return tracks }
        return tracks.filter { track in
            !Set(track.genres ?? []).isDisjoint(with: selectedGenres)
        }
    }
    
    private var genreFilterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                    
                    TextField("Search genres", text: $genreSearchText)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .foregroundColor(.white)
                        .focused($isGenreSearchFocused)
                        .submitLabel(.search)
                        .onSubmit {
                            selectTopSearchResultIfNeeded()
                        }
                        .onChange(of: isGenreSearchFocused) { _, focused in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if focused {
                                    isGenreFilterExpanded = true
                                }
                            }
                        }
                        .onChange(of: genreSearchText) { _, newValue in
                            if !newValue.isEmpty {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    isGenreFilterExpanded = true
                                }
                            }
                        }
                    
                    if !genreSearchText.isEmpty {
                        Button {
                            genreSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(Color(white: 0.12))
                .cornerRadius(12)
                
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isGenreFilterExpanded.toggle()
                        if isGenreFilterExpanded {
                            isGenreSearchFocused = true
                        } else {
                            isGenreSearchFocused = false
                            genreSearchText = ""
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .rotationEffect(.degrees(shouldShowGenreResults ? 180 : 0))
                        .frame(width: 42, height: 42)
                        .background(Color(white: 0.12))
                        .cornerRadius(12)
                }
                .buttonStyle(.plain)
                
                if !selectedGenres.isEmpty {
                    Button {
                        selectedGenres.removeAll()
                        genreSearchText = ""
                    } label: {
                        Text("Clear")
                            .font(.caption.bold())
                            .foregroundColor(runType.color)
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(Color(white: 0.12))
                            .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                }
            }
            
            if !selectedGenres.isEmpty {
                selectedGenreChips
            }
            
            if shouldShowGenreResults {
                genreSearchResults
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color(white: 0.05))
    }
    
    private var genreSearchResults: some View {
        VStack(spacing: 0) {
            if availableGenres.isEmpty {
                Text("Genres unavailable for these songs right now")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else if filteredGenres.isEmpty {
                Text("No genres match \"\(genreSearchText)\"")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if genreSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            genreDropdownRow(
                                title: "All genres",
                                subtitle: "\(exactMatches.count + closeMatches.count + topHitsMatches.count) songs",
                                isSelected: selectedGenres.isEmpty
                            ) {
                                selectedGenres.removeAll()
                            }
                        }
                        
                        ForEach(filteredGenres, id: \.genre) { item in
                            genreDropdownRow(
                                title: item.genre.capitalized,
                                subtitle: "\(item.count) songs",
                                isSelected: selectedGenres.contains(item.genre)
                            ) {
                                toggleGenre(item.genre)
                                genreSearchText = ""
                                isGenreSearchFocused = false
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    isGenreFilterExpanded = false
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .background(Color(white: 0.1))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
    
    private func selectTopSearchResultIfNeeded() {
        let query = genreSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let top = filteredGenres.first else { return }
        toggleGenre(top.genre)
        genreSearchText = ""
        isGenreSearchFocused = false
        withAnimation(.easeInOut(duration: 0.2)) {
            isGenreFilterExpanded = false
        }
    }
    
    private func genreDropdownRow(
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? runType.color : .gray)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(isSelected ? runType.color.opacity(0.12) : Color.clear)
        }
        .buttonStyle(.plain)
    }
    
    private var selectedGenreChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selectedGenres.sorted(), id: \.self) { genre in
                    Button {
                        toggleGenre(genre)
                    } label: {
                        HStack(spacing: 4) {
                            Text(genre.capitalized)
                                .font(.caption.bold())
                            Image(systemName: "xmark")
                                .font(.caption2.bold())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(runType.color)
                        .foregroundColor(.black)
                        .cornerRadius(14)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
    
    private func toggleGenre(_ genre: String) {
        if selectedGenres.contains(genre) {
            selectedGenres.remove(genre)
        } else {
            selectedGenres.insert(genre)
        }
    }
    
    private var filteredEmptyView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 48))
                .foregroundColor(.gray)
            Text("No songs in this genre")
                .font(.headline)
                .foregroundColor(.white)
            Text("Try another genre or clear the filter\nto see every matching song")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            Spacer()
        }
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if !filteredExactMatches.isEmpty {
                    sectionHeader(
                        title: "Perfect Match",
                        subtitle: "\(bpmRange.formatted)",
                        count: filteredExactMatches.count
                    )
                    
                    ForEach(filteredExactMatches) { track in
                        BPMTrackRow(
                            track: track,
                            isAdded: addedTracks.contains(track),
                            accentColor: runType.color
                        ) {
                            toggleTrack(track)
                        }
                    }
                }
                
                sectionHeader(
                    title: "Today's Top Hits",
                    subtitle: filteredTopHitsMatches.isEmpty
                        ? "Spotify · no cadence matches"
                        : "Spotify · matching cadence",
                    count: filteredTopHitsMatches.count
                )
                
                if filteredTopHitsMatches.isEmpty {
                    Text(selectedGenres.isEmpty
                           ? "No Today's Top Hits songs match this pace right now."
                           : "No Today's Top Hits songs in the selected genre.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                } else {
                    ForEach(filteredTopHitsMatches) { track in
                        BPMTrackRow(
                            track: track,
                            isAdded: addedTracks.contains(track),
                            accentColor: Color(red: 0.12, green: 0.84, blue: 0.38)
                        ) {
                            toggleTrack(track)
                        }
                    }
                }
                
                if !filteredCloseMatches.isEmpty {
                    sectionHeader(
                        title: "Close Match",
                        subtitle: "±5 BPM",
                        count: filteredCloseMatches.count
                    )
                    
                    ForEach(filteredCloseMatches) { track in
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
                self.topHitsMatches = response.topHitsMatch
                self.totalScanned = response.totalScanned
                self.isLoading = false
                print("🎧 BPM results — exact: \(response.exactMatch.count), close: \(response.closeMatch.count), topHits: \(response.topHitsMatch.count)")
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
                
                if let genres = track.genres, !genres.isEmpty {
                    Text(genres.prefix(2).map { $0.capitalized }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundColor(.gray.opacity(0.75))
                        .lineLimit(1)
                }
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

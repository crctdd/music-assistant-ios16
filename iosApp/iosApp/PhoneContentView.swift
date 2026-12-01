import ComposeApp
import SwiftUI

enum PhoneTab: Hashable {
    case home, library, search, settings
}

enum LibrarySection: String, CaseIterable, Identifiable {
    case artists = "ARTIST"
    case albums = "ALBUM"
    case tracks = "TRACK"
    case playlists = "PLAYLIST"
    case audiobooks = "AUDIOBOOK"
    case podcasts = "PODCAST"
    case radios = "RADIO"
    case genres = "GENRE"
    case browse = "BROWSE"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .artists: "Artists"
        case .albums: "Albums"
        case .tracks: "Tracks"
        case .playlists: "Playlists"
        case .audiobooks: "Audiobooks"
        case .podcasts: "Podcasts"
        case .radios: "Radio"
        case .genres: "Genres"
        case .browse: "Browse providers"
        }
    }

    var icon: String {
        switch self {
        case .artists: "music.mic"
        case .albums: "square.stack"
        case .tracks: "music.note"
        case .playlists: "music.note.list"
        case .audiobooks: "book"
        case .podcasts: "waveform"
        case .radios: "radio"
        case .genres: "music.quarternote.3"
        case .browse: "folder"
        }
    }

    func fetch(_ completion: @escaping ([AppMediaItem]?) -> Void) {
        let helper = KmpHelper.shared
        switch self {
        case .artists: helper.fetchArtists(completion: completion)
        case .albums: helper.fetchAlbums(completion: completion)
        case .tracks: helper.fetchTracks(completion: completion)
        case .playlists: helper.fetchPlaylists(completion: completion)
        case .audiobooks: helper.fetchAudiobooks(completion: completion)
        case .podcasts: helper.fetchPodcasts(completion: completion)
        case .radios: helper.fetchRadioStations(completion: completion)
        case .genres: helper.fetchGenres(completion: completion)
        case .browse: helper.browse(path: nil, completion: completion)
        }
    }
}

enum PhoneSheet: String, Identifiable {
    case player, connection, advanced
    var id: Self { self }
}

final class PhoneModel: ObservableObject {
    @Published var connection: PhoneConnection = .connecting
    @Published var connectionIssue: PhoneConnectionIssue?
    @Published var theme: ThemeSetting = .followsystem
    @Published var authError: String?
    @Published var players: [PhonePlayerState] = []
    @Published var selectedId: String?
    @Published var tab: PhoneTab = .home
    @Published var libraryPath: [LibrarySection] = []
    @Published var sheet: PhoneSheet?
    @Published var localPlayback = false
    @Published var lockScreenLyrics = true
    @Published var landscape = false
    @Published var showPlaybackError = false

    private var subscriptions: [ComposeApp.Cancellable] = []
    private var pendingRoute: (page: String, argument: String?)?
    private var pendingPlayer: String?
    private let bridge = PhoneUiBridge.shared
    var selected: PhonePlayerState? { players.first { $0.id == selectedId } }

    init() {
        subscriptions = [
            bridge.observeConnection { [weak self] state in
                guard let self else { return }
                self.connectionIssue = state.issue
                if self.connection != state.connection { self.connection = state.connection }
                if state.connection == .connected { self.applyPendingRoute() }
            },
            bridge.observeTheme { [weak self] in self?.theme = $0 },
            bridge.observeAuthError { [weak self] in self?.authError = $0 },
            bridge.observePlayers { [weak self] players, selectedId in
                guard let self else { return }
                self.players = players
                self.selectedId = selectedId
                self.selectPendingPlayer()
            },
            bridge.observeDeepLinks { [weak self] page, argument in
                guard let self else { return false }
                self.pendingRoute = (page, argument)
                self.applyPendingRoute()
                return true
            },
            bridge.observeSetting(setting: .localPlayback) { [weak self] in self?.localPlayback = $0.boolValue },
            bridge.observeSetting(setting: .lockScreenLyrics) { [weak self] in self?.lockScreenLyrics = $0.boolValue },
            bridge.observeSetting(setting: .landscape) { [weak self] in self?.landscape = $0.boolValue },
        ]
    }

    deinit {
        subscriptions.forEach { $0.cancel() }
    }

    private func applyPendingRoute() {
        guard connection == .connected, let route = pendingRoute else { return }
        pendingRoute = nil
        switch route.page {
        case "home":
            sheet = nil
            tab = .home
        case "library":
            sheet = nil
            tab = .library
            libraryPath = route.argument.flatMap { LibrarySection(rawValue: $0) }.map { [$0] } ?? []
        case "search":
            sheet = nil
            tab = .search
        case "players":
            pendingPlayer = route.argument
            selectPendingPlayer()
            sheet = .player
        default:
            break
        }
    }

    private func selectPendingPlayer() {
        guard let pendingPlayer, players.contains(where: {
            $0.id == pendingPlayer || $0.name.caseInsensitiveCompare(pendingPlayer) == .orderedSame
        }) else { return }
        self.pendingPlayer = nil
        bridge.selectPlayer(idOrName: pendingPlayer)
    }

    func select(_ player: PhonePlayerState) { bridge.selectPlayer(idOrName: player.id) }

    func play(_ item: AppMediaItem, option: QueueOption = .play) {
        if !bridge.play(item: item, option: option) { showPlaybackError = true }
    }

    func command(_ command: String, player: PhonePlayerState, value: Double = 0) {
        if !bridge.performCommand(playerId: player.id, command: command, value: value) {
            showPlaybackError = true
        }
    }

    func playQueueItem(_ item: PhoneQueueItem, player: PhonePlayerState) {
        if !bridge.playQueueItem(playerId: player.id, itemId: item.id) { showPlaybackError = true }
    }

    func update(_ setting: PhoneSetting, enabled: Bool) {
        bridge.changeSetting(setting: setting, enabled: enabled)
    }
}

struct ContentView: View {
    @StateObject private var model = PhoneModel()

    var body: some View {
        TabView(selection: $model.tab) {
            NavigationStack {
                connectionContent {
                    PhoneMediaList(model: model, showEmpty: true) {
                        await MediaFetch.load(KmpHelper.shared.fetchRecommendations)
                    }
                }
                .navigationTitle("Home")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            .tabItem { Label("Home", systemImage: "house") }
            .tag(PhoneTab.home)

            NavigationStack(path: $model.libraryPath) {
                connectionContent {
                    List(LibrarySection.allCases) { category in
                        NavigationLink(value: category) { Label(category.title, systemImage: category.icon) }
                    }
                }
                .navigationTitle("Library")
                .navigationDestination(for: LibrarySection.self) { category in
                    PhoneMediaList(model: model, showEmpty: true) {
                        await MediaFetch.load(category.fetch)
                    }
                    .navigationTitle(category.title)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            .tabItem { Label("Library", systemImage: "music.note.list") }
            .tag(PhoneTab.library)

            NavigationStack {
                connectionContent { PhoneSearchView(model: model) }
                    .navigationTitle("Search")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(PhoneTab.search)

            NavigationStack {
                Form {
                    Section("Connection") {
                        Button("Server and account") { model.sheet = .connection }
                    }
                    Section("Playback") {
                        Toggle("Play on this device", isOn: setting(.localPlayback, value: model.localPlayback))
                        Toggle("Lock Screen lyrics", isOn: setting(.lockScreenLyrics, value: model.lockScreenLyrics))
                    }
                    Section("Appearance") {
                        Picker("Theme", selection: Binding(
                            get: { model.theme },
                            set: { PhoneUiBridge.shared.changeTheme(theme: $0) }
                        )) {
                            Text("System").tag(ThemeSetting.followsystem)
                            Text("Light").tag(ThemeSetting.light)
                            Text("Dark").tag(ThemeSetting.dark)
                        }
                        Toggle("Allow landscape", isOn: setting(.landscape, value: model.landscape))
                    }
                    Section {
                        Button("More features") { model.sheet = .advanced }
                    }
                }
                .navigationTitle("Settings")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(PhoneTab.settings)
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .player: PhoneNowPlayingView(model: model)
            case .connection: PhoneConnectionView(model: model)
            case .advanced: ComposeFallbackView().overlay(alignment: .topTrailing) { closeComposeButton }
            }
        }
        .preferredColorScheme(model.theme == .followsystem ? nil : (model.theme == .dark ? .dark : .light))
        .alert("Playback is unavailable", isPresented: $model.showPlaybackError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check the connection and select an available player.")
        }
    }

    private func setting(_ setting: PhoneSetting, value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { model.update(setting, enabled: $0) })
    }

    private var closeComposeButton: some View {
        Button {
            model.sheet = nil
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .padding(8)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Close")
        .padding(12)
    }

    @ViewBuilder
    private func connectionContent<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if model.connection == .connected {
            content()
        } else if model.connection == .connecting {
            ProgressView("Connecting…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 16) {
                Label("Connect to Music Assistant", systemImage: "server.rack")
                    .font(.headline)
                Button("Server and account") { model.sheet = .connection }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var miniPlayer: some View {
        if let player = model.selected {
            HStack(spacing: 12) {
                Button {
                    model.sheet = .player
                } label: {
                    HStack {
                        PhoneArtwork(url: player.artworkUrl, size: 36)
                        VStack(alignment: .leading) {
                            if let title = player.title { Text(title).font(.subheadline.weight(.semibold)) }
                            else { Text("Now Playing").font(.subheadline.weight(.semibold)) }
                            Text(player.name).font(.caption).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                playbackButton(player, large: false)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.regularMaterial)
        }
    }

    private func playbackButton(_ player: PhonePlayerState, large: Bool) -> some View {
        Button {
            model.command("toggle", player: player)
        } label: {
            Image(systemName: player.isPlaying ? (player.canPause ? "pause.fill" : "stop.fill") : "play.fill")
                .font(large ? .largeTitle : .title3)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? (player.canPause ? "Pause" : "Stop") : "Play")
    }
}

private enum MediaFetch {
    static func load(_ fetch: (@escaping ([AppMediaItem]?) -> Void) -> Void) async -> [AppMediaItem]? {
        await withCheckedContinuation { continuation in
            fetch { continuation.resume(returning: $0) }
        }
    }
}

private struct PhoneMediaList: View {
    @ObservedObject var model: PhoneModel
    var showEmpty = false
    var load: () async -> [AppMediaItem]?

    @State private var rows: [AppMediaItem]?
    @State private var failed = false
    @State private var requestId = 0

    var body: some View {
        Group {
            if let rows {
                if rows.isEmpty && showEmpty {
                    List { Text("No items").foregroundStyle(.secondary) }
                        .refreshable { await reload() }
                } else {
                    List(rows.indices, id: \.self) { index in
                        PhoneMediaRow(item: rows[index], model: model)
                    }
                    .refreshable { await reload() }
                }
            } else if failed {
                Button("Try again") { requestId += 1 }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: requestId) { await reload() }
    }

    private func reload() async {
        failed = false
        let result = await load()
        guard !Task.isCancelled else { return }
        rows = result
        failed = result == nil
    }
}

private struct PhoneSearchView: View {
    @ObservedObject var model: PhoneModel
    @State private var query = ""
    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if searchTerm.isEmpty {
                Text("Search your music library")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let term = searchTerm
                PhoneMediaList(model: model, showEmpty: true) {
                    do { try await Task.sleep(nanoseconds: 300_000_000) }
                    catch { return nil }
                    return await MediaFetch.load { KmpHelper.shared.search(query: term, completion: $0) }
                }
                .id(term)
            }
        }
        .searchable(text: $query, prompt: "Artists, albums, tracks and more")
    }
}

private struct PhoneMediaRow: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel

    var body: some View {
        Group {
            if item.playsOnTap {
                Button { model.play(item) } label: { label }
                    .foregroundStyle(.primary)
            } else {
                NavigationLink {
                    PhoneMediaDetails(item: item, model: model)
                } label: { label }
            }
        }
        .contextMenu {
            if item.isPlayable {
                Button { model.play(item) } label: { Label("Play now", systemImage: "play.fill") }
                Button { model.play(item, option: .next) } label: { Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") }
                Button { model.play(item, option: .add) } label: { Label("Add to queue", systemImage: "text.badge.plus") }
            }
        }
    }

    private var label: some View {
        HStack(spacing: 12) {
            PhoneArtwork(url: item.image(type: .thumb)?.url, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName).lineLimit(2)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

private struct PhoneMediaDetails: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                PhoneArtwork(url: item.image(type: .thumb)?.url, size: 138)
                if let subtitle = item.subtitle {
                    Text(subtitle).foregroundStyle(.secondary)
                }
                if item.isPlayable {
                    HStack {
                        Button("Play") { model.play(item) }.buttonStyle(.borderedProminent)
                        Button("Add to queue") { model.play(item, option: .add) }.buttonStyle(.bordered)
                    }
                }
            }
            .padding()
            if item is Album || item is Artist || item is Playlist || item is Podcast || item is RecommendationFolder {
                PhoneMediaList(model: model, showEmpty: true, load: children)
            } else {
                Spacer()
            }
        }
        .navigationTitle(item.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func children() async -> [AppMediaItem]? {
        if let folder = item as? RecommendationFolder {
            if let items = folder.items { return items }
            return await MediaFetch.load { KmpHelper.shared.browse(path: folder.uri ?? folder.path, completion: $0) }
        }
        return await MediaFetch.load { completion in
            let helper = KmpHelper.shared
            switch item {
            case let album as Album: helper.fetchTracksByAlbum(album: album, completion: completion)
            case let artist as Artist: helper.fetchAlbumsByArtist(artist: artist, completion: completion)
            case let playlist as Playlist: helper.fetchTracksByPlaylist(playlist: playlist, completion: completion)
            case let podcast as Podcast: helper.fetchEpisodesByPodcast(podcast: podcast, completion: completion)
            default: completion([])
            }
        }
    }
}

private struct PhoneArtwork: View {
    let url: String?
    let size: CGFloat
    @State private var artwork: UIImage?
    @State private var request: ComposeApp.Cancellable?
    @State private var requestId = UUID()

    var body: some View {
        ZStack {
            Color(uiColor: .secondarySystemFill)
            if let artwork {
                Image(uiImage: artwork).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.35))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(5, size * 0.08)))
        .accessibilityHidden(true)
        .onAppear(perform: load)
        .onChange(of: url) { _ in load() }
        .onDisappear {
            requestId = UUID()
            request?.cancel()
            request = nil
        }
    }

    private func load() {
        let id = UUID()
        requestId = id
        request?.cancel()
        request = nil
        artwork = nil
        guard let url, !url.isEmpty else { return }
        request = NativeArtworkLoader.loadArtwork(urlString: url) { image in
            guard requestId == id else { return }
            artwork = image
        }
    }
}

private struct PhoneNowPlayingView: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let player = model.selected {
                    ScrollView {
                        VStack(spacing: 22) {
                            PhoneArtwork(url: player.artworkUrl, size: 236)
                            VStack(spacing: 4) {
                                if let title = player.title { Text(title).font(.title2.bold()) }
                                else { Text("No track selected").font(.title2.bold()) }
                                if let subtitle = player.subtitle {
                                    Text(subtitle).foregroundStyle(.secondary)
                                }
                            }
                            .multilineTextAlignment(.center)
                            if let duration = player.duration?.doubleValue, duration.isFinite, duration > 0 {
                                PhonePlaybackProgress(player: player, duration: duration, model: model)
                                    .id(player.trackId ?? player.id)
                            }
                            playbackControls(player)
                            if let volume = player.volume?.doubleValue, volume.isFinite {
                                PhoneVolumeSlider(player: player, volume: volume, model: model)
                                    .id(player.id)
                            }
                        }
                        .frame(maxWidth: 480)
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    Text("No players available").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Now Playing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let player = model.selected {
                        NavigationLink {
                            queue(for: player.id)
                        } label: {
                            Label("Queue", systemImage: "list.bullet")
                        }
                        if !model.players.isEmpty {
                            Menu {
                                ForEach(model.players, id: \.id) { output in
                                    Button { model.select(output) } label: {
                                        if output.id == player.id { Label(output.name, systemImage: "checkmark") }
                                        else { Text(output.name) }
                                    }
                                }
                            } label: {
                                Label("Players", systemImage: "speaker.wave.2")
                            }
                        }
                    }
                }
            }
        }
    }

    private func playbackControls(_ player: PhonePlayerState) -> some View {
        HStack(spacing: 12) {
            if let shuffle = player.shuffle?.boolValue {
                control("Shuffle", icon: "shuffle", command: "shuffle", player: player, active: shuffle)
            }
            control("Previous", icon: "backward.fill", command: "previous", player: player)
            control(
                player.isPlaying ? (player.canPause ? "Pause" : "Stop") : "Play",
                icon: player.isPlaying ? (player.canPause ? "pause.fill" : "stop.fill") : "play.fill",
                command: "toggle", player: player, font: .largeTitle
            )
            control("Next", icon: "forward.fill", command: "next", player: player)
            if let repeatMode = player.repeatMode {
                control("Repeat", icon: repeatMode == "ONE" ? "repeat.1" : "repeat",
                        command: "repeat", player: player, active: repeatMode != "OFF")
            }
        }
    }

    private func control(
        _ label: LocalizedStringKey, icon: String, command: String, player: PhonePlayerState,
        font: Font = .title3, active: Bool = false
    ) -> some View {
        Button { model.command(command, player: player) } label: {
            Image(systemName: icon).font(font)
                .foregroundStyle(active ? Color.accentColor : .primary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func queue(for playerId: String) -> some View {
        let player = model.players.first { $0.id == playerId }
        return Group {
            if let player, let queue = player.queue, !queue.isEmpty {
                List(queue, id: \.id) { item in
                    Button { model.playQueueItem(item, player: player) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                if let subtitle = item.subtitle {
                                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if item.id == player.currentItemId {
                                Image(systemName: "waveform").accessibilityLabel("Current track")
                            }
                        }
                    }
                    .disabled(!item.isPlayable)
                }
            } else {
                Text("Queue is empty").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Queue")
    }
}

private struct PhonePlaybackProgress: View {
    let player: PhonePlayerState
    let duration: Double
    @ObservedObject var model: PhoneModel
    @State private var position: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let elapsed = position ?? PhoneUiBridge.shared.position(playerId: player.id)
            let clamped = elapsed.isFinite ? min(max(elapsed, 0), duration) : 0
            VStack {
                if player.canSeek {
                    Slider(value: Binding(get: { clamped }, set: { position = $0 }),
                           in: 0...duration) { editing in
                        if !editing, let position {
                            model.command("seek", player: player, value: position)
                            self.position = nil
                        }
                    }
                    .accessibilityLabel("Playback position")
                } else {
                    ProgressView(value: clamped, total: duration)
                }
                HStack {
                    Text(Duration.seconds(clamped).formatted(.time(pattern: .minuteSecond)))
                    Spacer()
                    Text(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PhoneVolumeSlider: View {
    let player: PhonePlayerState
    let volume: Double
    @ObservedObject var model: PhoneModel
    @State private var draft: Double?

    var body: some View {
        Slider(
            value: Binding(get: { draft ?? min(max(volume, 0), 100) }, set: { draft = $0 }),
            in: 0...100
        ) { editing in
            if !editing, let draft {
                model.command("volume", player: player, value: draft)
                self.draft = nil
            }
        }
        .accessibilityLabel("Volume")
    }
}

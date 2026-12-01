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
    case aiRadio = "AI_RADIO"

    var id: Self { self }
    static var searchable: [Self] { allCases.filter { $0 != .browse && $0 != .aiRadio } }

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
        case .aiRadio: "AI Radio"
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
        case .aiRadio: "radio"
        }
    }


}

final class PhoneModel: ObservableObject {
    @Published var connection: PhoneConnection = .connecting
    @Published var connectionIssue: PhoneConnectionIssue?
    @Published var theme: ThemeSetting = .followsystem
    @Published var authError: String?
    @Published var players: [PhonePlayerState] = []
    @Published var selectedId: String?
    @Published var tab: PhoneTab = .home
    @Published var libraryPath = NavigationPath()
    @Published var showPlayer = false
    @Published var localPlayback = false
    @Published var lockScreenLyrics = true
    @Published var landscape = false
    @Published var showPlaybackError = false
    @Published var canEditLibrary = false
    @Published var libraryCategories: [PhoneLibraryCategory] = []
    @Published var supportsDislike = false
    @Published var accent: PhoneAccent?
    @Published var actionMessage: String?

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
            PhoneLibraryBridge.shared.observeCategories { [weak self] in self?.libraryCategories = $0 },
            PhoneLibraryBridge.shared.observeDislikeSupport { [weak self] in self?.supportsDislike = $0.boolValue },
            PhoneLibraryBridge.shared.observeFavoriteChanges { [weak self] in self?.objectWillChange.send() },
            PhoneLibraryBridge.shared.observeLibraryEditing { [weak self] in self?.canEditLibrary = $0.boolValue },
            PhoneLibraryBridge.shared.observeActionMessages { [weak self] in self?.actionMessage = $0 },
            bridge.observeErrors { [weak self] in self?.actionMessage = $0 },
            PhoneSettingsBridge.shared.observeAccent { [weak self] in self?.accent = $0 },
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
            showPlayer = false
            tab = .home
        case "library":
            showPlayer = false
            tab = .library
            let category = route.argument.flatMap { LibrarySection(rawValue: $0) }
            libraryPath = NavigationPath(category.map { [$0] } ?? [])
        case "search":
            showPlayer = false
            tab = .search
        case "players":
            pendingPlayer = route.argument
            selectPendingPlayer()
            showPlayer = true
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
    private enum DevicePage: Hashable {
        case connection, outputs
    }

    @StateObject private var model = PhoneModel()
    @State private var fullPageTabs: Set<PhoneTab> = []
    @AppStorage("phoneAppearanceUsesSystemBlue") private var usesSystemBlue = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TabView(selection: $model.tab) {
            tabLayout(.home) {
                NavigationStack {
                    connectionContent(tab: .home) {
                        PhoneHomeView(model: model)
                    }
                    .navigationTitle("Home")
                }
            }
            .tabItem { Label("Home", systemImage: "house") }
            .tag(PhoneTab.home)

            tabLayout(.library) {
                NavigationStack(path: $model.libraryPath) {
                    connectionContent(tab: .library) {
                        List(model.libraryCategories.filter(\.enabled), id: \.id) { entry in
                            if let category = LibrarySection(rawValue: entry.id) {
                                NavigationLink(value: category) { Label(category.title, systemImage: category.icon) }
                            }
                        }
                        .toolbar {
                            ToolbarItem(placement: .primaryAction) {
                                NavigationLink {
                                    PhoneLibraryCategorySettings(categories: model.libraryCategories)
                                } label: { Label("Customize Library", systemImage: "slider.horizontal.3") }
                            }
                        }
                    }
                    .navigationTitle("Library")
                    .navigationDestination(for: LibrarySection.self) { category in
                        if category == .aiRadio { PhoneAiRadioView() }
                        else if category == .browse {
                            PhoneMediaList(model: model, context: .browse, showEmpty: true) {
                                await MediaFetch.load { KmpHelper.shared.browse(path: nil, completion: $0) }
                            }
                            .navigationTitle(category.title)
                        } else { PhoneLibraryView(category: category, model: model) }
                    }
                }
            }
            .tabItem { Label("Library", systemImage: "music.note.list") }
            .tag(PhoneTab.library)

            tabLayout(.search) {
                NavigationStack {
                    connectionContent(tab: .search) { PhoneSearchView(model: model) }
                        .navigationTitle("Search")
                }
            }
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(PhoneTab.search)

            tabLayout(.settings) {
                NavigationStack {
                    Form {
                        Section("Connection") {
                            NavigationLink(value: DevicePage.connection) {
                                Label("Server and account", systemImage: "server.rack")
                            }
                        }
                        Section("Playback") {
                            Toggle(isOn: setting(.localPlayback, value: model.localPlayback)) {
                                Label("Play on this device", systemImage: "iphone")
                            }
                            Toggle(isOn: setting(.lockScreenLyrics, value: model.lockScreenLyrics)) {
                                Label("Lock Screen lyrics", systemImage: "quote.bubble")
                            }
                            NavigationLink(value: DevicePage.outputs) {
                                Label("Output & Control", systemImage: "speaker.wave.2")
                            }
                        }
                        Section("Appearance") {
                            Menu {
                                themeOption("System", .followsystem)
                                themeOption("Light", .light)
                                themeOption("Dark", .dark)
                            } label: {
                                PhoneSettingMenuLabel(title: "Theme", icon: "circle.lefthalf.filled", value: themeTitle, tint: settingsTint)
                            }
                            Toggle(isOn: setting(.landscape, value: model.landscape)) {
                                Label("Allow landscape", systemImage: "rotate.right")
                            }
                            PhoneAppearanceSettings(model: model, usesSystemBlue: $usesSystemBlue, tint: settingsTint)
                        }
                        Section {
                            NavigationLink {
                                PhoneSendspinView()
                            } label: { Label("Sendspin", systemImage: "waveform") }
                            NavigationLink {
                                PhoneCarSettingsView()
                            } label: { Label("CarPlay", systemImage: "car") }
                            NavigationLink {
                                PhoneDiagnosticsView()
                            } label: { Label("Diagnostics and About", systemImage: "doc.text") }
                        }
                    }
                    .navigationTitle("Settings")
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .navigationDestination(for: DevicePage.self) { devicePage($0, tab: .settings) }
                }
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(PhoneTab.settings)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(edges: .top))
        .fullScreenCover(isPresented: $model.showPlayer) {
            PhoneNowPlayingView(model: model)
        }
        .tint(settingsTint)
        .preferredColorScheme(model.theme == .followsystem ? nil : (model.theme == .dark ? .dark : .light))
        .alert("Music Assistant", isPresented: Binding(
            get: { model.actionMessage != nil },
            set: { if !$0 { model.actionMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.actionMessage = nil }
        } message: {
            Text(model.actionMessage ?? "")
        }
        .alert("Playback is unavailable", isPresented: $model.showPlaybackError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check the connection and select an available player.")
        }
    }

    private var settingsTint: Color {
        if usesSystemBlue { return Color(uiColor: .systemBlue) }
        guard let accent = model.accent else { return .accentColor }
        let dark = model.theme == .dark || (model.theme == .followsystem && colorScheme == .dark)
        return phoneColor(argb: dark ? accent.dark : accent.light)
    }

    private var themeTitle: LocalizedStringKey {
        switch model.theme {
        case .light: "Light"
        case .dark: "Dark"
        default: "System"
        }
    }

    private func themeOption(_ title: LocalizedStringKey, _ theme: ThemeSetting) -> some View {
        Button { PhoneUiBridge.shared.changeTheme(theme: theme) } label: {
            if model.theme == theme { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func setting(_ setting: PhoneSetting, value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { model.update(setting, enabled: $0) })
    }

    private func connectionContent<Content: View>(tab: PhoneTab, @ViewBuilder content: () -> Content) -> some View {
        Group {
            if model.connection == .connected {
                content()
            } else if model.connection == .connecting {
                ProgressView("Connecting…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 16) {
                    Label("Connect to Music Assistant", systemImage: "server.rack")
                        .font(.headline)
                    NavigationLink("Server and account", value: DevicePage.connection)
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationDestination(for: DevicePage.self) { devicePage($0, tab: tab) }
    }

    private func devicePage(_ page: DevicePage, tab: PhoneTab) -> some View {
        Group {
            switch page {
            case .connection: PhoneConnectionView(model: model)
            case .outputs: PhoneOutputsView(model: model)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { fullPageTabs.insert(tab) }
        .onDisappear { fullPageTabs.remove(tab) }
    }

    private func tabLayout<Content: View>(_ tab: PhoneTab, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !fullPageTabs.contains(tab), let player = model.selected {
                Divider()
                miniPlayer(player)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(edges: .top))
        .toolbarBackground(.visible, for: .tabBar)
    }

    private func miniPlayer(_ player: PhonePlayerState) -> some View {
        HStack(spacing: 12) {
            Button {
                model.showPlayer = true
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
        .background(Color(uiColor: .systemBackground))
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
    static func load(_ fetch: (@escaping @Sendable ([AppMediaItem]?) -> Void) -> Void) async -> [AppMediaItem]? {
        await withCheckedContinuation { continuation in
            fetch { continuation.resume(returning: $0) }
        }
    }
}

private struct PhoneMediaList: View {
    @ObservedObject var model: PhoneModel
    var context: ClickContext?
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
                        PhoneMediaRow(item: rows[index], model: model, clickContext: context)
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

struct PhoneMediaRow: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel
    var grid = false
    var clickContext: ClickContext? = nil
    var onOpen: () -> Void = {}
    var playlist: Playlist? = nil
    var onPlaylistChange: () -> Void = {}
    var playFromHere: (() -> Void)? = nil
    @State private var showPlaylists = false
    @State private var detailItem: AppMediaItem?
    @State private var showClickRules = false
    private let library = PhoneLibraryBridge.shared

    var body: some View {
        Group {
            if item.playsOnTap {
                Button {
                    onOpen()
                    if !library.playDefault(item: item, context: clickContext, fromHere: playFromHere) {
                        model.showPlaybackError = true
                    }
                } label: { label }
                    .foregroundStyle(.primary)
            } else {
                NavigationLink {
                    PhoneMediaDetails(item: item, model: model, context: clickContext).onAppear(perform: onOpen)
                } label: { label }
            }
        }
        .contextMenu {
            if item.isPlayable {
                Button { model.play(item, option: .replace) } label: { Label("Play now", systemImage: "play.fill") }
                if !(item is AudioSource) {
                    Button { model.play(item, option: .play) } label: { Label("Insert next and play", systemImage: "play.circle") }
                    Button { model.play(item, option: .next) } label: { Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") }
                    Button { model.play(item, option: .add) } label: { Label("Add to queue", systemImage: "text.badge.plus") }
                    Button { model.play(item, option: .replaceNext) } label: { Label("Replace next", systemImage: "arrow.triangle.swap") }
                    PhoneAdditionalPlaybackActions(item: item, model: model)
                }
            }
            if let playFromHere {
                Button(action: playFromHere) { Label("Play from here", systemImage: "play.circle") }
            }
            if item is Track || (item.playsOnTap && library.opensDetails(item: item)) {
                Button { detailItem = item } label: { Label("Media details", systemImage: "info.circle") }
            }
            PhoneRelatedMediaActions(item: item, container: nil, model: model) { detailItem = $0 }
            if !library.clickRules(item: item).isEmpty {
                Button { showClickRules = true } label: { Label("Customize playback actions", systemImage: "slider.horizontal.3") }
            }
            if model.canEditLibrary {
                if library.canFavorite(item: item) {
                    PhoneFavoriteActions(item: item, model: model)
                }
                if item.uri != nil {
                    Button { library.toggleLibrary(item: item) } label: {
                        Label(item.isInLibrary ? "Remove from library" : "Add to library",
                              systemImage: item.isInLibrary ? "minus.circle" : "plus.circle")
                    }
                }
                if item.isPlayable && item.uri != nil {
                    Button { showPlaylists = true } label: { Label("Add to playlist", systemImage: "music.note.list") }
                }
                if library.canMark(item: item) {
                    Button { library.mark(item: item, played: true) } label: {
                        Label("Mark as played", systemImage: "checkmark.circle")
                    }
                    Button { library.mark(item: item, played: false) } label: {
                        Label("Mark as unplayed", systemImage: "arrow.counterclockwise")
                    }
                }
                if let playlist, playlist.isEditable, !playlist.isDynamic, library.hasPlaylistPosition(item: item) {
                    Button(role: .destructive) {
                        library.removeFromPlaylist(item: item, playlist: playlist, removed: onPlaylistChange)
                    } label: { Label("Remove from playlist", systemImage: "trash") }
                }
            }
        }
        .sheet(isPresented: $showPlaylists) { PhonePlaylistPicker(item: item, model: model) }
        .sheet(isPresented: $showClickRules) { PhoneClickRulesView(item: item) }
        .sheet(isPresented: Binding(get: { detailItem != nil }, set: { if !$0 { detailItem = nil } })) {
            NavigationStack {
                if let detailItem {
                    PhoneItemDetailView(item: detailItem, model: model).onAppear(perform: onOpen)
                }
            }
        }
    }

    @ViewBuilder private var label: some View {
        if grid {
            let subtitle = item.subtitle ?? ""
            VStack(spacing: 8) {
                PhoneArtwork(url: item.image(type: .thumb)?.url, size: 125)
                VStack(spacing: 3) {
                    Text(item.displayName)
                        .lineLimit(2, reservesSpace: true)
                    Text(subtitle.isEmpty ? " " : subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1, reservesSpace: true)
                        .accessibilityHidden(subtitle.isEmpty)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
        } else {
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
}

struct PhoneMediaDetails: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel
    let context: ClickContext?

    var body: some View {
        if let folder = item as? RecommendationFolder {
            PhoneMediaList(model: model, context: context, showEmpty: true) {
                if let items = folder.items { return items }
                return await MediaFetch.load { KmpHelper.shared.browse(path: folder.uri ?? folder.path, completion: $0) }
            }
            .navigationTitle(folder.displayName)
        } else {
            PhoneItemDetailView(item: item, model: model)
        }
    }
}

struct PhoneArtwork: View {
    let url: String?
    let size: CGFloat
    var didLoad: ((UIImage?) -> Void)? = nil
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
        didLoad?(nil)
        guard let url, !url.isEmpty else { return }
        request = NativeArtworkLoader.loadArtwork(urlString: url) { image in
            guard requestId == id else { return }
            artwork = image
            didLoad?(image)
        }
    }
}

struct PhonePlaybackProgress: View {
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

struct PhoneVolumeSlider: View {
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

import ComposeApp
import SwiftUI

struct PhoneLibraryCategorySettings: View {
    @State var categories: [PhoneLibraryCategory]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach($categories, id: \.id) { $entry in
                if let category = LibrarySection(rawValue: entry.id) {
                    Toggle(isOn: Binding(
                        get: { entry.enabled },
                        set: { entry = PhoneLibraryCategory(id: entry.id, enabled: $0) }
                    )) { Label(category.title, systemImage: category.icon) }
                }
            }
            .onMove { categories.move(fromOffsets: $0, toOffset: $1) }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Customize Library")
        .toolbar {
            Button("Save") {
                PhoneLibraryBridge.shared.saveCategories(categories: categories)
                dismiss()
            }
        }
    }
}

struct PhoneFavoriteActions: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel

    var body: some View {
        let state = PhoneLibraryBridge.shared.favoriteState(item: item)
        let liked = state == 1
        Button { PhoneLibraryBridge.shared.favorite(item: item, value: liked ? 0 : 1) } label: {
            Label(liked ? "Remove favorite" : "Favorite", systemImage: liked ? "heart.slash" : "heart")
        }
        if model.supportsDislike {
            let disliked = state == -1
            Button { PhoneLibraryBridge.shared.favorite(item: item, value: disliked ? 0 : -1) } label: {
                Label(disliked ? "Remove dislike" : "Dislike", systemImage: disliked ? "hand.thumbsup" : "hand.thumbsdown")
            }
        }
    }
}

struct PhoneRelatedMediaActions: View {
    let item: AppMediaItem
    let container: AppMediaItem?
    let model: PhoneModel
    var open: ((AppMediaItem) -> Void)? = nil

    var body: some View {
        let related = PhoneLibraryBridge.shared.relatedMedia(item: item, container: container)
        ForEach(related.indices, id: \.self) { index in
            let destination = related[index]
            if let open {
                Button { open(destination.item) } label: { label(destination) }
            } else {
                NavigationLink {
                    PhoneItemDetailView(item: destination.item, model: model)
                } label: { label(destination) }
            }
        }
    }

    private func label(_ destination: PhoneRelatedMedia) -> some View {
        Label {
            switch destination.type {
            case "album": Text("Go to album")
            case "podcast": Text("Go to podcast")
            default: Text(destination.item.displayName)
            }
        } icon: {
            Image(systemName: destination.type == "album" ? "square.stack" : destination.type == "podcast" ? "waveform" : "person")
        }
    }
}

struct PhoneAdditionalPlaybackActions: View {
    let item: AppMediaItem
    let model: PhoneModel

    var body: some View {
        let bridge = PhoneLibraryBridge.shared
        ForEach(bridge.additionalPlaybackActions(item: item), id: \.self) { action in
            Button {
                if !bridge.playAdditional(item: item, id: action) { model.showPlaybackError = true }
            } label: {
                switch action {
                case "shuffle": Label("Play shuffled", systemImage: "shuffle")
                case "endless": Label("Start endless mix", systemImage: "infinity")
                default: Label("Play from beginning", systemImage: "backward.end")
                }
            }
        }
    }
}

struct PhoneClickRulesView: View {
    let item: AppMediaItem
    @State private var rules: [PhoneClickRule]
    @Environment(\.dismiss) private var dismiss

    init(item: AppMediaItem) {
        self.item = item
        _rules = State(initialValue: PhoneLibraryBridge.shared.clickRules(item: item))
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach($rules, id: \.context) { $rule in
                    Picker(selection: Binding(
                        get: { rule.selected },
                        set: { rule = PhoneClickRule(context: rule.context, selected: $0, options: rule.options) }
                    )) {
                        ForEach(rule.options, id: \.self) { option in
                            Text(title(option)).tag(option)
                        }
                    } label: { Text(title(rule.context)) }
                }
            }
            .navigationTitle("Customize playback actions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        PhoneLibraryBridge.shared.saveClickRules(item: item, rules: rules)
                        dismiss()
                    }
                }
            }
        }
    }

    private func title(_ action: DefaultClickOption) -> LocalizedStringKey {
        switch action {
        case .insertNextAndPlay: "Insert next and play"
        case .insertNext: "Play next"
        case .addToQueue: "Add to queue"
        case .startEndlessMix: "Start endless mix"
        case .playFromHere: "Play from here"
        case .playShuffled: "Play shuffled"
        default: "Play now"
        }
    }

    private func title(_ context: ClickContext) -> LocalizedStringKey {
        switch context {
        case .home: "Home"
        case .library: "Library"
        case .browse: "Browse providers"
        case .album: "Albums"
        case .playlist: "Playlists"
        case .artist: "Artists"
        case .search: "Search"
        case .podcast: "Podcasts"
        default: "Media details"
        }
    }
}

struct PhoneHomeView: View {
    @ObservedObject var model: PhoneModel
    @State private var listing: PhoneHomeListing?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var editRows = false
    private let bridge = PhoneLibraryBridge.shared

    var body: some View {
        Group {
            if let listing, !listing.rows.isEmpty {
                List {
                    ForEach(listing.rows.filter { $0.enabled }, id: \.id) { row in
                        Section {
                            if row.items.isEmpty { ProgressView() }
                            ForEach(row.items.indices, id: \.self) { index in
                                PhoneMediaRow(item: row.items[index], model: model, clickContext: .home)
                            }
                        } header: {
                            if row.id == "shortcuts" { Text("Shortcuts") }
                            else { Text(row.name) }
                        }
                    }
                }
                .refreshable { bridge.reloadHome() }
            } else if listing?.failed == true {
                Button("Try again") { bridge.reloadHome() }
            } else if listing?.loading != false {
                ProgressView()
            } else {
                List { Text("No items").foregroundStyle(.secondary) }
                    .refreshable { bridge.reloadHome() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editRows = true } label: { Label("Customize Home", systemImage: "line.3.horizontal.decrease.circle") }
                    .disabled(listing?.rows.isEmpty != false)
            }
        }
        .sheet(isPresented: $editRows) {
            if let rows = listing?.rows { PhoneHomeOrderView(rows: rows) }
        }
        .onAppear {
            subscription = bridge.observeHome { listing = $0 }
            bridge.reloadHome()
        }
        .onDisappear { subscription?.cancel() }
    }
}

private struct PhoneHomeOrderView: View {
    @State private var rows: [PhoneHomeRow]
    @State private var hidden: Set<String>
    @Environment(\.dismiss) private var dismiss

    init(rows: [PhoneHomeRow]) {
        _rows = State(initialValue: rows)
        _hidden = State(initialValue: Set(rows.filter { !$0.enabled }.map(\.id)))
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(rows, id: \.id) { row in
                    Toggle(isOn: Binding(get: { !hidden.contains(row.id) }, set: { visible in
                        if visible { hidden.remove(row.id) } else { hidden.insert(row.id) }
                    })) {
                        if row.id == "shortcuts" { Text("Shortcuts") }
                        else { Text(row.name) }
                    }
                }
                .onMove { rows.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        PhoneLibraryBridge.shared.saveHomeRows(ids: rows.map(\.id), hidden: Array(hidden))
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PhoneLibraryView: View {
    let category: LibrarySection
    @ObservedObject var model: PhoneModel
    @State private var state: PhoneLibraryListing?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var query = ""
    @State private var showFilters = false
    @State private var createPlaylist = false
    @State private var playlistName = ""
    private let bridge = PhoneLibraryBridge.shared
    private var section: String { category.rawValue }

    var body: some View {
        Group {
            if let state, let items = state.items {
                if state.grid {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 12, alignment: .top)], spacing: 18) {
                            ForEach(items.indices, id: \.self) { index in
                                PhoneMediaRow(item: items[index], model: model, grid: true, clickContext: .library)
                            }
                        }
                        .padding()
                        more(state)
                    }
                } else {
                    List {
                        ForEach(items.indices, id: \.self) { index in
                            PhoneMediaRow(item: items[index], model: model, clickContext: .library)
                        }
                        more(state)
                        if items.isEmpty { Text("No items").foregroundStyle(.secondary) }
                    }
                }
            } else if state?.failed == true {
                Button("Try again") { bridge.libraryQuery(section: section, query: query) }
            } else { ProgressView() }
        }
        .navigationTitle(category.title)
        .searchable(text: $query, prompt: "Search this category")
        .onChange(of: query) { bridge.libraryQuery(section: section, query: $0) }
        .refreshable { bridge.libraryQuery(section: section, query: query) }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if category == .playlists, model.canEditLibrary {
                    Button { createPlaylist = true } label: { Label("Create playlist", systemImage: "plus") }
                }
                if let state {
                    Menu {
                        Button { bridge.libraryGrid(section: section, grid: !state.grid) } label: {
                            Label(state.grid ? "List view" : "Grid view", systemImage: state.grid ? "list.bullet" : "square.grid.2x2")
                        }
                        Button {
                            bridge.libraryOptions(section: section)
                            showFilters = true
                        } label: { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
                        if category == .audiobooks {
                            Button { bridge.librarySeries(section: section) } label: {
                                Label("Group by series", systemImage: state.groupsSeries ? "checkmark" : "books.vertical")
                            }
                        }
                        if !state.sorts.isEmpty {
                            Menu {
                                ForEach(state.sorts, id: \.field.name) { option in
                                    Button {
                                        let descending = state.sort.field == option.field && option.supportsDirection
                                            ? !state.sort.descending : option.defaultDescending
                                        bridge.librarySort(section: section, field: option.field, descending: descending)
                                    } label: {
                                        if state.sort.field == option.field {
                                            Label(option.field.displayName, systemImage: state.sort.descending ? "arrow.down" : "arrow.up")
                                        } else { Text(option.field.displayName) }
                                    }
                                }
                            } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                        }
                    } label: { Label("Library options", systemImage: "ellipsis.circle") }
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            if let state {
                PhoneLibraryFilters(section: section, listing: state)
            }
        }
        .alert("Create playlist", isPresented: $createPlaylist) {
            TextField("Playlist name", text: $playlistName)
            Button("Cancel", role: .cancel) { playlistName = "" }
            Button("Create") {
                let name = playlistName
                playlistName = ""
                bridge.createPlaylist(name: name) { playlist in
                    if playlist != nil { bridge.libraryQuery(section: section, query: query) }
                }
            }
            .disabled(playlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .onAppear {
            subscription = bridge.observeLibrary(section: section) { state = $0 }
            bridge.libraryQuery(section: section, query: query)
        }
        .onDisappear { subscription?.cancel() }
    }

    @ViewBuilder private func more(_ state: PhoneLibraryListing) -> some View {
        if state.loadingMore {
            ProgressView().frame(maxWidth: .infinity).padding()
        } else if state.canLoadMore {
            Button("Load more") { bridge.libraryMore(section: section) }
                .frame(maxWidth: .infinity)
        }
    }
}

private struct PhoneLibraryFilters: View {
    let section: String
    let listing: PhoneLibraryListing
    @State private var favorites: Bool
    @State private var albumArtists: Bool
    @State private var providers: Set<String>
    @State private var genres: Set<String>
    @State private var albumTypes: Set<AlbumType>
    @State private var authorType: ArtistType?
    @State private var hideEmpty: GenreEmptyFilter
    @State private var genreContentType: GenreContentType?
    @State private var genreMediaType: MediaType?
    @Environment(\.dismiss) private var dismiss

    init(section: String, listing: PhoneLibraryListing) {
        self.section = section
        self.listing = listing
        _favorites = State(initialValue: listing.filters.favorite)
        _albumArtists = State(initialValue: listing.filters.albumArtistsOnly)
        _providers = State(initialValue: Set(listing.filters.providers))
        _genres = State(initialValue: Set(listing.filters.genres.map { String($0.intValue) }))
        _albumTypes = State(initialValue: Set(listing.filters.albumTypes))
        _authorType = State(initialValue: listing.filters.audiobookArtistType)
        _hideEmpty = State(initialValue: listing.filters.hideEmpty)
        _genreContentType = State(initialValue: listing.filters.genreContentType)
        _genreMediaType = State(initialValue: listing.filters.genreMediaType)
    }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Favorites only", isOn: $favorites)
                if section == "ARTIST" { Toggle("Album artists only", isOn: $albumArtists) }
                if section == "ALBUM" {
                    DisclosureGroup("Album types") {
                        ForEach(AlbumType.entries, id: \.name) { type in
                            Toggle(type.name.capitalized, isOn: phoneMembership(type, set: $albumTypes))
                        }
                    }
                }
                if section == "GENRE" { genreVisibility }
                if section == "AUDIOBOOK" && (!listing.authorTypes.isEmpty || authorType != nil) {
                    Picker("Audiobook artists", selection: $authorType) {
                        Text("Books").tag(nil as ArtistType?)
                        ForEach(authorTypes, id: \.name) { type in
                            Text(type.name.capitalized).tag(Optional(type))
                        }
                    }
                }
                if !listing.providers.isEmpty {
                    DisclosureGroup("Sources") {
                        ForEach(listing.providers, id: \.id) { item in
                            Toggle(item.name, isOn: phoneMembership(item.id, set: $providers))
                        }
                    }
                }
                if !listing.genres.isEmpty {
                    DisclosureGroup("Genres") {
                        ForEach(listing.genres, id: \.id) { item in
                            Toggle(item.name, isOn: phoneMembership(item.id, set: $genres))
                        }
                    }
                }
                Button("Reset filters", role: .destructive) {
                    PhoneLibraryBridge.shared.resetLibraryFilters(section: section)
                    dismiss()
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        PhoneLibraryBridge.shared.setLibraryFilters(
                            section: section, favorite: favorites, providers: providers.sorted(), genres: genres.sorted(),
                            albumArtistsOnly: albumArtists, albumTypes: albumTypes.sorted { $0.name < $1.name },
                            authorType: authorType, hideEmpty: hideEmpty,
                            genreContentType: genreContentType, genreMediaType: genreMediaType
                        )
                        dismiss()
                    }
                }
            }
        }
    }

    private var authorTypes: [ArtistType] {
        guard let authorType, !listing.authorTypes.contains(authorType) else { return listing.authorTypes }
        return listing.authorTypes + [authorType]
    }

    private var genreVisibility: some View {
        Section("Genres") {
            Picker("Show genres", selection: $hideEmpty) {
                Text("Server default").tag(GenreEmptyFilter.default_)
                Text("Genres with items").tag(GenreEmptyFilter.nonEmpty)
                Text("All genres").tag(GenreEmptyFilter.all)
            }
            Picker("Content type", selection: $genreContentType) {
                Text("All content types").tag(nil as GenreContentType?)
                Text("Music").tag(Optional(GenreContentType.music))
                Text("Podcasts").tag(Optional(GenreContentType.podcast))
                Text("Audiobooks").tag(Optional(GenreContentType.audiobook))
            }
            .onChange(of: genreContentType) { if $0 != .music { genreMediaType = nil } }
            if genreContentType == .music {
                Picker("Music media type", selection: $genreMediaType) {
                    Text("All media types").tag(nil as MediaType?)
                    Text("Artists").tag(Optional(MediaType.artist))
                    Text("Albums").tag(Optional(MediaType.album))
                    Text("Tracks").tag(Optional(MediaType.track))
                }
            }
        }
    }
}

func phoneMembership<Value: Hashable>(_ value: Value, set: Binding<Set<Value>>) -> Binding<Bool> {
    Binding(get: { set.wrappedValue.contains(value) }, set: { selected in
        if selected { set.wrappedValue.insert(value) } else { set.wrappedValue.remove(value) }
    })
}

struct PhoneSearchView: View {
    @ObservedObject var model: PhoneModel
    @State private var query = ""
    @State private var submitted = ""
    @State private var submittedRequest: Int64 = 0
    @State private var listing: PhoneSearchListing?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var showFilters = false
    @AppStorage("phoneSearchMediaTypes") private var mediaTypes = ""
    @AppStorage("phoneSearchLibraryOnly") private var libraryOnly = false
    @State private var confirmClearRecents = false
    @State private var clearingRecents = false
    @State private var clearRecentsFailed = false
    private let bridge = PhoneLibraryBridge.shared

    private var isSearching: Bool {
        !submitted.isEmpty && (listing?.requestId != submittedRequest || listing?.loading == true)
    }

    var body: some View {
        List {
            if submitted.isEmpty {
                if let recents = listing?.recents, !recents.isEmpty {
                    Section("Recent searches") {
                        ForEach(recents, id: \.self) { term in
                            Button { query = term; search() } label: {
                                Label(term, systemImage: "clock.arrow.circlepath")
                            }
                        }
                        Button(role: .destructive) { confirmClearRecents = true } label: {
                            Label("Clear search history", systemImage: "trash")
                        }
                        .disabled(clearingRecents)
                    }
                } else {
                    Text("Search your music library").foregroundStyle(.secondary)
                }
            } else if !isSearching {
                if listing?.failed == true {
                    Button("Try again") { search() }
                } else if let sections = listing?.sections, !sections.isEmpty {
                    ForEach(sections, id: \.type) { group in
                        Section {
                            ForEach(group.items.indices, id: \.self) { index in
                                PhoneMediaRow(item: group.items[index], model: model, clickContext: .search, onOpen: bridge.searchOpened)
                            }
                        } header: {
                            if let category = LibrarySection(rawValue: group.type) { Text(category.title) }
                            else { Text(group.type) }
                        }
                    }
                } else {
                    Text("No items").foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if isSearching {
                ProgressView()
                    .progressViewStyle(.circular)
                    .controlSize(.large)
                    .accessibilityLabel("Searching…")
                    .allowsHitTesting(false)
            }
        }
        .searchable(text: $query, prompt: "Artists, albums, tracks and more")
        .onSubmit(of: .search, search)
        .onChange(of: query) { value in if value.isEmpty { submitted = ""; search() } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showFilters = true } label: { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
                    .disabled(listing == nil)
            }
        }
        .sheet(isPresented: $showFilters) {
            if let listing {
                PhoneSearchFilters(categories: Set(selectedMediaTypes), libraryOnly: libraryOnly, listing: listing) { categories, libraryOnly in
                    mediaTypes = categories.sorted().joined(separator: ",")
                    self.libraryOnly = libraryOnly
                    search()
                }
            }
        }
        .confirmationDialog("Clear search history?", isPresented: $confirmClearRecents, titleVisibility: .visible) {
            Button("Clear search history", role: .destructive, action: clearRecentSearches)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the search history saved to your account.")
        }
        .alert("Couldn’t clear search history", isPresented: $clearRecentsFailed) {
            Button("OK", role: .cancel) {}
        }
        .onAppear { subscription = bridge.observeSearch { listing = $0 } }
        .onDisappear { subscription?.cancel() }
    }

    private func clearRecentSearches() {
        clearingRecents = true
        bridge.clearRecentSearches { success in
            clearingRecents = false
            clearRecentsFailed = !success.boolValue
        }
    }

    private var selectedMediaTypes: [String] { mediaTypes.split(separator: ",").map(String.init) }

    private func search() {
        submitted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        submittedRequest = bridge.search(query: submitted, types: selectedMediaTypes, libraryOnly: libraryOnly)
    }
}

private struct PhoneSearchFilters: View {
    let listing: PhoneSearchListing
    let apply: (Set<String>, Bool) -> Void
    @State private var categories: Set<String>
    @State private var libraryOnly: Bool
    @State private var sources: Set<String>
    @State private var initialSources: Set<String>
    @State private var saving = false
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(categories: Set<String>, libraryOnly: Bool, listing: PhoneSearchListing, apply: @escaping (Set<String>, Bool) -> Void) {
        self.listing = listing
        self.apply = apply
        let selected = Set(PhoneLibraryBridge.shared.selectedSearchSources())
        _sources = State(initialValue: selected)
        _initialSources = State(initialValue: selected)
        _categories = State(initialValue: categories)
        _libraryOnly = State(initialValue: libraryOnly)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Media types") {
                    ForEach(LibrarySection.searchable) { category in
                        Toggle(isOn: phoneMembership(category.rawValue, set: $categories)) {
                            Label(category.title, systemImage: category.icon)
                        }
                    }
                }
                if listing.sourcesSupported {
                    Section("Sources") {
                        Toggle("Library", isOn: phoneMembership("library", set: $sources))
                        ForEach(listing.sources, id: \.id) { source in
                            Toggle(source.name, isOn: phoneMembership(source.id, set: $sources))
                        }
                    }
                } else {
                    Toggle("Search library only", isOn: $libraryOnly)
                }
            }
            .disabled(saving)
            .navigationTitle("Search filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply", action: save).disabled(saving)
                }
            }
            .alert("Couldn’t save search filters", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard listing.sourcesSupported && sources != initialSources else {
            finish()
            return
        }
        saving = true
        PhoneLibraryBridge.shared.saveSearchSources(ids: sources.sorted()) { success in
            saving = false
            if success.boolValue { finish() }
            else { saveFailed = true }
        }
    }

    private func finish() {
        apply(categories, libraryOnly)
        dismiss()
    }
}

struct PhonePlaylistPicker: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @State private var playlists: [Playlist]?
    @State private var request: ComposeApp.Cancellable?
    @State private var creating = false
    @State private var name = ""
    private let bridge = PhoneLibraryBridge.shared

    var body: some View {
        NavigationStack {
            List {
                if let playlists {
                    ForEach(playlists, id: \.itemId) { playlist in
                        Button {
                            bridge.addToPlaylist(item: item, playlist: playlist)
                            dismiss()
                        } label: { Label(playlist.displayName, systemImage: "music.note.list") }
                    }
                } else { ProgressView() }
            }
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: { Label("Create playlist", systemImage: "plus") }
                }
            }
            .alert("Create playlist", isPresented: $creating) {
                TextField("Playlist name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    bridge.createPlaylist(name: name) { playlist in
                        if let playlist {
                            bridge.addToPlaylist(item: item, playlist: playlist)
                            dismiss()
                        }
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear { request = bridge.loadPlaylists { playlists = $0 } }
        .onDisappear { request?.cancel() }
    }
}

struct PhoneAiRadioView: View {
    @State private var stations: [ServerAiRadioStation]?
    @State private var failed = false

    var body: some View {
        List {
            if let stations {
                ForEach(stations, id: \.id) { station in
                    Button {
                        failed = !PhoneLibraryBridge.shared.startStation(id: station.id)
                    } label: { Label(station.name, systemImage: "radio") }
                }
                if stations.isEmpty { Text("No items").foregroundStyle(.secondary) }
            } else { ProgressView() }
        }
        .navigationTitle("AI Radio")
        .onAppear(perform: load)
        .refreshable { load() }
        .alert("Playback is unavailable", isPresented: $failed) { Button("OK", role: .cancel) {} }
    }

    private func load() { KmpHelper.shared.fetchAiRadioStations { stations = $0 ?? [] } }
}

private final class PhoneItemDetailOwner: ObservableObject {
    let session: PhoneItemDetails
    init(item: AppMediaItem) { session = PhoneItemDetails(item: item) }
    deinit { session.close() }
}

private final class PhoneArtistListOwner: ObservableObject {
    let session: PhoneArtistItemList
    init(list: ItemList) { session = PhoneArtistItemList(list: list) }
    deinit { session.close() }
}

private struct PhoneArtistListView: View {
    let title: LocalizedStringKey
    @ObservedObject var model: PhoneModel
    @StateObject private var owner: PhoneArtistListOwner
    @State private var listing: PhoneArtistItems?
    @State private var request: ComposeApp.Cancellable?
    @State private var query = ""

    init(title: LocalizedStringKey, list: ItemList, model: PhoneModel) {
        self.title = title
        self.model = model
        _owner = StateObject(wrappedValue: PhoneArtistListOwner(list: list))
    }

    var body: some View {
        List {
            if let items = listing?.items {
                if items.isEmpty { Text("No items").foregroundStyle(.secondary) }
                ForEach(items.indices, id: \.self) { index in
                    PhoneMediaRow(item: items[index], model: model, clickContext: .artist)
                }
            } else if listing?.failed == true {
                Text("Couldn’t load media").foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(title)
        .searchable(text: $query, prompt: "Search library")
        .onChange(of: query) { owner.session.filter(query: $0) }
        .toolbar {
            if let listing, !listing.sorts.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(listing.sorts, id: \.name) { field in
                            Button {
                                let reverse = listing.sort?.field == field && listing.sort?.descending == false
                                owner.session.sort(field: field, descending: reverse)
                            } label: { Text(LocalizedStringKey(field.displayName)) }
                        }
                    } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                }
            }
        }
        .onAppear { request = owner.session.observe { listing = $0 } }
        .onDisappear { request?.cancel() }
    }
}

struct PhoneItemDetailView: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel
    @StateObject private var owner: PhoneItemDetailOwner
    @State private var state: PhoneItemDetailsState?
    @State private var request: ComposeApp.Cancellable?
    @State private var query = ""
    @State private var playlist = false
    @State private var showMetadata = false
    @State private var showClickRules = false
    @State private var relatedItem: AppMediaItem?
    @State private var artistSections: [PhoneArtistSection] = []
    @State private var artistRequest: ComposeApp.Cancellable?

    init(item: AppMediaItem, model: PhoneModel) {
        self.item = item
        self.model = model
        _owner = StateObject(wrappedValue: PhoneItemDetailOwner(item: item))
    }

    private var current: AppMediaItem { state?.item ?? item }
    private var session: PhoneItemDetails { owner.session }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let artist = current as? Artist { artistContent(artist) }
                if let state {
                    if state.tabs.count > 1 {
                        Picker("Media details", selection: Binding(
                            get: { state.selected },
                            set: { if let selected = $0 { session.selectTab(tab: selected) } }
                        )) {
                            ForEach(state.tabs, id: \.name) { tab in
                                Text(detailTitle(tab)).tag(Optional(tab))
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    if let book = current as? Audiobook, let chapters = book.chapters, !chapters.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Chapters").font(.headline)
                            ForEach(chapters, id: \.position) { chapter in
                                Button {
                                    session.chapter(index: chapter.position)
                                } label: {
                                    Label(chapter.name, systemImage: "list.number")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 9)
                                }
                                Divider()
                            }
                        }
                    }
                    if !state.tracks.isEmpty {
                        mediaRows(state.tracks, grid: state.grid)
                    }
                    ForEach(state.sections, id: \.title) { section in
                        Text(LocalizedStringKey(section.title)).font(.headline)
                        mediaRows(section.items, grid: state.grid)
                    }
                    if !state.genres.isEmpty {
                        Text("Genres").font(.headline)
                        mediaRows(state.genres, grid: false)
                    }
                    if state.loading { ProgressView().frame(maxWidth: .infinity) }
                } else { ProgressView().frame(maxWidth: .infinity) }
            }
            .padding(18)
        }
        .navigationTitle(current.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search tracks")
        .onChange(of: query) { session.query(value: $0) }
        .toolbar { ToolbarItem(placement: .primaryAction) { options } }
        .sheet(isPresented: $playlist) { PhonePlaylistPicker(item: current, model: model) }
        .sheet(isPresented: $showClickRules) { PhoneClickRulesView(item: current) }
        .navigationDestination(isPresented: Binding(get: { relatedItem != nil }, set: { if !$0 { relatedItem = nil } })) {
            if let relatedItem { PhoneItemDetailView(item: relatedItem, model: model) }
        }
        .onAppear {
            request?.cancel()
            request = session.observe { state = $0 }
            if current is Artist {
                artistRequest?.cancel()
                artistRequest = session.observeArtist { artistSections = $0 }
            }
        }
        .onDisappear {
            request?.cancel()
            artistRequest?.cancel()
        }
    }

    private func artistContent(_ artist: Artist) -> some View {
        ForEach(artistSections, id: \.id) { section in
            if !section.items.isEmpty || section.loading || section.sources.count > 1 {
                let title = artistSectionTitle(section.id, audiobooks: artist.isAudiobookArtist)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(title).font(.headline)
                        Spacer()
                        if section.sources.count > 1 {
                            Menu {
                                ForEach(section.sources.indices, id: \.self) { index in
                                    let source = section.sources[index]
                                    Button(source.name) { session.selectArtistSource(section: section.id, list: source.list) }
                                }
                            } label: { Label("Sources", systemImage: "line.3.horizontal.decrease.circle").labelStyle(.iconOnly) }
                        }
                        if let list = section.list {
                            NavigationLink {
                                PhoneArtistListView(title: title, list: list, model: model)
                            } label: { Text("View all") }
                        }
                    }
                    if section.loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        ForEach(section.items.indices, id: \.self) { index in
                            PhoneMediaRow(item: section.items[index], model: model, clickContext: .artist)
                        }
                    }
                }
            }
        }
    }

    private func artistSectionTitle(_ id: String, audiobooks: Bool) -> LocalizedStringKey {
        switch id {
        case "library": "In library"
        case "top": "Top tracks"
        default: audiobooks ? "All audiobooks" : "All albums"
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            PhoneArtwork(url: current.image(type: .thumb)?.url, size: 158)
            Text(current.displayName).font(.title2.bold()).multilineTextAlignment(.center)
            if let subtitle = current.subtitle { Text(subtitle).foregroundStyle(.secondary) }
            if current.isPlayable {
                HStack {
                    Button("Play") {
                        if !PhoneLibraryBridge.shared.playDefault(item: current, context: .detail, fromHere: nil) {
                            model.showPlaybackError = true
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Add to queue") { model.play(current, option: .add) }.buttonStyle(.bordered)
                }
            }
            if let description = current.metadata?.description, !description.isEmpty {
                DisclosureGroup("About", isExpanded: $showMetadata) {
                    Text(description).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let lyrics = state?.lyrics {
                DisclosureGroup(current is PodcastEpisode ? "Transcript" : "Lyrics") {
                    Text(lyrics.text ?? lyrics.lines.map(\.text).joined(separator: "\n"))
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func mediaRows(_ items: [AppMediaItem], grid: Bool) -> some View {
        let content = ForEach(items.indices, id: \.self) { index in
            let row = items[index]
            PhoneMediaRow(
                item: row, model: model, grid: grid,
                clickContext: PhoneLibraryBridge.shared.clickContext(context: state?.selected?.sortContext),
                playlist: current as? Playlist,
                onPlaylistChange: session.refreshPlaylist,
                playFromHere: supportsPlayFromHere ? { session.playFromHere(item: row) } : nil
            )
        }
        return Group {
            if grid {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 14, alignment: .top)], spacing: 16) { content }
            } else {
                LazyVStack(alignment: .leading, spacing: 14) { content }
            }
        }
    }

    private var supportsPlayFromHere: Bool {
        guard let context = PhoneLibraryBridge.shared.clickContext(context: state?.selected?.sortContext) else { return false }
        return context == .album || context == .playlist || context == .podcast
    }

    private var options: some View {
        Menu {
            PhoneRelatedMediaActions(item: current, container: current, model: model) { relatedItem = $0 }
            if !PhoneLibraryBridge.shared.clickRules(item: current).isEmpty {
                Button { showClickRules = true } label: { Label("Customize playback actions", systemImage: "slider.horizontal.3") }
            }
            if model.canEditLibrary && PhoneLibraryBridge.shared.canFavorite(item: current) {
                PhoneFavoriteActions(item: current, model: model)
                Button { PhoneLibraryBridge.shared.toggleLibrary(item: current) } label: {
                    Label(current.isInLibrary ? "Remove from library" : "Add to library",
                          systemImage: current.isInLibrary ? "minus.circle" : "plus.circle")
                }
            }
            if let state {
                Button { session.grid(enabled: !state.grid) } label: {
                    Label(state.grid ? "List view" : "Grid view", systemImage: state.grid ? "list.bullet" : "square.grid.2x2")
                }
                if state.canRefresh {
                    Button { session.refresh() } label: { Label("Refresh metadata", systemImage: "arrow.clockwise") }
                        .disabled(state.refreshing)
                }
                if state.canFilterEpisodes {
                    Button { session.togglePlayed() } label: {
                        Label(state.hidePlayedEpisodes ? "Show played episodes" : "Hide played episodes",
                              systemImage: "checkmark.circle")
                    }
                }
                if !state.sortFields.isEmpty {
                    Menu {
                        ForEach(state.sortFields, id: \.name) { field in
                            Button {
                                session.sort(field: field, descending: state.sort?.field == field && state.sort?.descending == false)
                            } label: {
                                if state.sort?.field == field {
                                    Label(field.displayName, systemImage: state.sort?.descending == true ? "arrow.down" : "arrow.up")
                                } else { Text(LocalizedStringKey(field.displayName)) }
                            }
                        }
                    } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                }
            }
            if current is Artist {
                Button { session.similarArtists() } label: { Label("Similar artists", systemImage: "person.2") }
            }
            PhoneAdditionalPlaybackActions(item: current, model: model)
            if model.canEditLibrary, current.isPlayable, current.uri != nil {
                Button { playlist = true } label: { Label("Add to playlist", systemImage: "music.note.list") }
            }
        } label: { Label("Media options", systemImage: "ellipsis.circle") }
    }

    private func detailTitle(_ tab: ItemDetailsTab) -> LocalizedStringKey {
        switch tab.name {
        case "GENRE_ARTISTS": "Artists"
        case "GENRE_ALBUMS", "TRACK_ALBUMS": "Albums"
        case "TRACK_VERSIONS", "RADIO_VERSIONS": "Versions"
        case "SIMILAR_TRACKS": "Similar tracks"
        case "PODCAST_EPISODES", "OTHER_EPISODES": "Episodes"
        case "COLLECTION_ITEMS": "Audiobooks"
        case "AUDIOBOOK_CHAPTERS": "Chapters"
        default: "Tracks"
        }
    }
}

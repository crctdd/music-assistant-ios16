import ComposeApp
import SwiftUI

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
                                PhoneMediaRow(item: row.items[index], model: model)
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
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 12)], spacing: 18) {
                            ForEach(items.indices, id: \.self) { index in
                                PhoneMediaRow(item: items[index], model: model, grid: true)
                            }
                        }
                        .padding()
                        more(state)
                    }
                } else {
                    List {
                        ForEach(items.indices, id: \.self) { index in
                            PhoneMediaRow(item: items[index], model: model)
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
                if !listing.authorTypes.isEmpty {
                    Picker("Audiobook artists", selection: $authorType) {
                        Text("Books").tag(nil as ArtistType?)
                        ForEach(listing.authorTypes, id: \.name) { type in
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
                            authorType: authorType
                        )
                        dismiss()
                    }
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
    @State private var listing: PhoneSearchListing?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var showFilters = false
    @State private var categories = Set<String>()
    @State private var libraryOnly = false
    private let bridge = PhoneLibraryBridge.shared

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
                    }
                } else {
                    Text("Search your music library").foregroundStyle(.secondary)
                }
            } else if listing?.loading == true {
                ProgressView()
            } else if listing?.failed == true {
                Button("Try again") { search() }
            } else if let sections = listing?.sections, !sections.isEmpty {
                ForEach(sections, id: \.type) { group in
                    Section {
                        ForEach(group.items.indices, id: \.self) { index in
                            PhoneMediaRow(item: group.items[index], model: model, onOpen: bridge.searchOpened)
                        }
                    } header: {
                        if let category = LibrarySection(rawValue: group.type) { Text(category.title) }
                        else { Text(group.type) }
                    }
                }
            } else { Text("No items").foregroundStyle(.secondary) }
        }
        .searchable(text: $query, prompt: "Artists, albums, tracks and more")
        .onSubmit(of: .search, search)
        .onChange(of: query) { value in if value.isEmpty { submitted = ""; search() } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showFilters = true } label: { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
            }
        }
        .sheet(isPresented: $showFilters) {
            PhoneSearchFilters(categories: $categories, libraryOnly: $libraryOnly, listing: listing) { ids in
                search(sources: ids)
            }
        }
        .onAppear { subscription = bridge.observeSearch { listing = $0 } }
        .onDisappear { subscription?.cancel() }
    }

    private func search() { search(sources: nil) }
    private func search(sources: [String]?) {
        submitted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        bridge.search(query: submitted, types: categories.sorted(), libraryOnly: libraryOnly,
                      sourceIds: sources ?? listing?.selectedSources ?? [])
    }
}

private struct PhoneSearchFilters: View {
    @Binding var categories: Set<String>
    @Binding var libraryOnly: Bool
    let listing: PhoneSearchListing?
    let apply: ([String]) -> Void
    @State private var sources = Set<String>()
    @Environment(\.dismiss) private var dismiss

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
                if listing?.sourcesSupported == true {
                    Section("Sources") {
                        Toggle("Library", isOn: phoneMembership("library", set: $sources))
                        ForEach(listing?.sources ?? [], id: \.id) { source in
                            Toggle(source.name, isOn: phoneMembership(source.id, set: $sources))
                        }
                    }
                } else {
                    Toggle("Search library only", isOn: $libraryOnly)
                }
            }
            .navigationTitle("Search filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        apply(sources.sorted())
                        dismiss()
                    }
                }
            }
            .onAppear { sources = Set(listing?.selectedSources ?? []) }
        }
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

struct PhoneItemDetailView: View {
    let item: AppMediaItem
    @ObservedObject var model: PhoneModel
    @StateObject private var owner: PhoneItemDetailOwner
    @State private var state: PhoneItemDetailsState?
    @State private var request: ComposeApp.Cancellable?
    @State private var query = ""
    @State private var playlist = false
    @State private var showMetadata = false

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
        .onAppear {
            request?.cancel()
            request = session.observe { state = $0 }
        }
        .onDisappear { request?.cancel() }
    }

    private var header: some View {
        VStack(spacing: 12) {
            PhoneArtwork(url: current.image(type: .thumb)?.url, size: 158)
            Text(current.displayName).font(.title2.bold()).multilineTextAlignment(.center)
            if let subtitle = current.subtitle { Text(subtitle).foregroundStyle(.secondary) }
            if current.isPlayable {
                HStack {
                    Button("Play") { model.play(current) }.buttonStyle(.borderedProminent)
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
                item: row, model: model, grid: grid, playlist: current as? Playlist,
                onPlaylistChange: session.refreshPlaylist,
                playFromHere: state?.selected?.sortContext == nil ? nil : { session.play(item: row, mode: "fromHere") }
            )
        }
        return Group {
            if grid {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 14)], spacing: 16) { content }
            } else {
                LazyVStack(alignment: .leading, spacing: 14) { content }
            }
        }
    }

    private var options: some View {
        Menu {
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
            if current is Album || current is Playlist {
                Button { session.play(item: current, mode: "shuffle") } label: {
                    Label("Play shuffled", systemImage: "shuffle")
                }
            }
            if current.canStartEndlessMix {
                Button { session.play(item: current, mode: "endless") } label: {
                    Label("Start endless mix", systemImage: "infinity")
                }
            }
            if current is PodcastEpisode {
                Button { session.play(item: current, mode: "beginning") } label: {
                    Label("Play from beginning", systemImage: "backward.end")
                }
            }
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

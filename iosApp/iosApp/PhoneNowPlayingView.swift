import AVFoundation
import ComposeApp
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct PhoneNowPlayingView: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var coverColor = Color(red: 0.12, green: 0.27, blue: 0.30)
    @State private var panel: Panel?
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showFavoriteError = false
    @State private var clearQueue = false
    @State private var playlistItem: AppMediaItem?
    @State private var scrollingPanelFrame: CGRect = .null
    private let bridge = PhonePlaybackBridge.shared
    private let library = PhoneLibraryBridge.shared

    private enum CoordinateSpaceName: Hashable { case player }

    private enum Panel: String, Identifiable {
        case outputs, history, chapters, sleep, dsp, announcement, ambient, audioChain, mediaDetails
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: 0) {
            collapseHandle
            GeometryReader { geometry in
                let wide = geometry.size.width > geometry.size.height
                ScrollView {
                    if let player = model.selected {
                        if wide {
                            HStack(alignment: .center, spacing: 28) {
                                playerArtwork(player, size: min(geometry.size.height * 0.80, 320))
                                playerControls(player).frame(maxWidth: 540)
                            }
                            .padding(.horizontal, 28)
                            .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                        } else {
                            let artworkSize = min(geometry.size.width - 56, max(156, geometry.size.height - 330), 410)
                            VStack(spacing: 0) {
                                Spacer(minLength: 10)
                                playerArtwork(player, size: artworkSize)
                                Spacer(minLength: 26)
                                playerControls(player)
                                Spacer(minLength: 12)
                            }
                            .frame(maxWidth: 480, minHeight: geometry.size.height)
                            .padding(.horizontal, 28)
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 18) {
                            Image(systemName: "music.note").font(.system(size: 56, weight: .light))
                            Text("No players available")
                            Button { panel = .outputs } label: {
                                Label("Output & Control", systemImage: "speaker.wave.2")
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(32)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .coordinateSpace(name: CoordinateSpaceName.player)
        .onPreferenceChange(PlayerScrollingPanelFrameKey.self) { scrollingPanelFrame = $0 }
        .background {
            PlayerDismissPan(
                acceptsTouch: { point in
                    guard panel == nil, playlistItem == nil, !showFavoriteError,
                          !clearQueue, model.actionMessage == nil else { return false }
                    return !scrollingPanelFrame.contains(point)
                },
                onDismiss: { dismiss() }
            )
        }
        .preferredColorScheme(.dark)
        .foregroundStyle(.white)
        .background {
            LinearGradient(
                colors: [coverColor, coverColor.opacity(0.44), Color(red: 0.06, green: 0.09, blue: 0.12)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .background(.black)
            .ignoresSafeArea()
        }
        .sheet(item: $panel) { destination in
            switch destination {
            case .outputs:
                NavigationStack {
                    PhoneOutputsView(model: model, showsCloseButton: true)
                }
            case .history: PhonePlaybackHistoryView()
            case .audioChain:
                if let id = model.selectedId, let chain = bridge.audioChain(id: id) {
                    PhonePlayerList(title: "Audio signal path") {
                        Section("Audio input") {
                            audioStage(chain.input)
                            if let origin = chain.origin {
                                if library.opensDetails(item: origin) || origin is RecommendationFolder {
                                    NavigationLink {
                                        PhoneMediaDetails(item: origin, model: model, context: nil)
                                    } label: { Text("Playing from \(origin.displayName)") }
                                } else {
                                    Text("Playing from \(origin.displayName)").foregroundStyle(.secondary)
                                }
                            }
                        }
                        if !chain.outputs.isEmpty {
                            Section("Audio output") {
                                ForEach(chain.outputs.indices, id: \.self) { audioStage(chain.outputs[$0]) }
                            }
                        }
                    }
                }
            case .mediaDetails:
                if let player = model.selected, let item = bridge.playbackDetails(id: player.id)?.item {
                    PhonePlayerList(title: "Media details") {
                        NavigationLink {
                            PhoneItemDetailView(item: item, model: model)
                        } label: { Label(item.displayName, systemImage: "info.circle") }
                        PhoneRelatedMediaActions(item: item, container: nil, model: model)
                    }
                }
            case .chapters:
                if let player = model.selected, let details = bridge.playbackDetails(id: player.id) {
                    PhonePlayerList(title: "Chapters") {
                        ForEach(details.chapters, id: \.start) { chapter in
                            Button(chapter.title) {
                                model.command("seek", player: player, value: Double(chapter.start))
                                panel = nil
                            }
                        }
                    }
                }
            case .sleep:
                if let player = model.selected {
                    PhonePlayerList(title: "Sleep timer") {
                        ForEach([5, 10, 15, 30, 45, 60, 90], id: \.self) { minutes in
                            Button("\(minutes) minutes") {
                                bridge.setSleepTimer(id: player.id, seconds: Int32(minutes * 60))
                                panel = nil
                            }
                        }
                        Button("Turn off timer", role: .destructive) {
                            bridge.setSleepTimer(id: player.id, seconds: 0)
                            panel = nil
                        }
                    }
                }
            case .dsp:
                if let id = model.selectedId { PhoneDspView(playerId: id) }
            case .announcement:
                if let id = model.selectedId { PhoneAnnouncementView(playerId: id) }
            case .ambient:
                if let id = model.selectedId { PhoneAmbientSoundView(playerId: id) }
            }
        }
        .sheet(isPresented: Binding(get: { playlistItem != nil }, set: { if !$0 { playlistItem = nil } })) {
            if let playlistItem { PhonePlaylistPicker(item: playlistItem, model: model) }
        }
        .alert("Couldn’t favorite the current track.", isPresented: $showFavoriteError) {
            Button("OK", role: .cancel) {}
        }
        .confirmationDialog("Clear the playback queue?", isPresented: $clearQueue, titleVisibility: .visible) {
            Button("Clear queue", role: .destructive) {
                if let id = model.selectedId { bridge.clearQueue(id: id) }
            }
        }
        .alert("Music Assistant", isPresented: Binding(
            get: { model.actionMessage != nil && panel == nil && playlistItem == nil },
            set: { if !$0 { model.actionMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.actionMessage = nil }
        } message: { Text(model.actionMessage ?? "") }
        .accessibilityAction(.escape) { dismiss() }
    }

    private func audioStage(_ stage: PhoneAudioStage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let name = stage.name { Text(name).font(.headline) }
            if let format = stage.format { Text(format).foregroundStyle(.secondary) }
            if stage.name == nil && stage.format == nil { Text("Unknown").foregroundStyle(.secondary) }
        }
    }

    private var collapseHandle: some View {
        Button { dismiss() } label: {
            Capsule()
                .fill(.white.opacity(0.46))
                .frame(width: 44, height: 5)
                .frame(width: 110, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close player")
    }

    @ViewBuilder
    private func playerArtwork(_ player: PhonePlayerState, size: CGFloat) -> some View {
        if showLyrics {
            PhoneLyricsView(playerId: player.id, trackId: player.trackId)
                .frame(width: max(size, 1), height: max(size, 1))
                .background(scrollingPanelBounds)
        } else if showQueue {
            queue(player)
                .frame(width: max(size, 1), height: max(size, 1))
                .background(scrollingPanelBounds)
        } else {
            PhoneArtwork(url: player.artworkUrl, size: max(size, 1)) { image in
                let settings = PhoneSettingsBridge.shared
                let next = settings.useCoverColors() ? PhoneArtworkTone.color(image) : PhoneArtworkTone.defaultColor
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { coverColor = next }
            }
            .shadow(color: .black.opacity(0.36), radius: 24, x: 0, y: 12)
        }
    }

    private var scrollingPanelBounds: some View {
        GeometryReader { panel in
            Color.clear.preference(key: PlayerScrollingPanelFrameKey.self,
                                   value: panel.frame(in: .named(CoordinateSpaceName.player)))
        }
    }

    private func playerControls(_ player: PhonePlayerState) -> some View {
        let details = bridge.playbackDetails(id: player.id)
        return VStack(spacing: 21) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    if let title = player.title { Text(title).font(.title2.weight(.semibold)).lineLimit(2) }
                    else { Text("No track selected").font(.title2.weight(.semibold)) }
                    Text(player.subtitle ?? player.name).foregroundStyle(.white.opacity(0.72)).lineLimit(2)
                    if let expiry = details?.sleepTimer?.doubleValue, expiry > Date().timeIntervalSince1970 {
                        Label {
                            Text(Date(timeIntervalSince1970: expiry), style: .timer)
                        } icon: { Image(systemName: "timer") }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                    }
                }
                Spacer()
                if let details, details.canEditLibrary, let item = details.item, library.canFavorite(item: item) {
                    let state = library.favoriteState(item: item)
                    if model.supportsDislike {
                        Menu {
                            PhoneFavoriteActions(item: item, model: model)
                        } label: {
                            Image(systemName: state == -1 ? "hand.thumbsdown.fill" : state == 1 ? "heart.fill" : "heart")
                                .font(.title2)
                        }
                        .accessibilityLabel(state == -1 ? "Disliked" : "Favorite")
                    } else {
                        Button {
                            library.favorite(item: item, value: state == 1 ? 0 : 1)
                        } label: {
                            Image(systemName: state == 1 ? "heart.fill" : "heart").font(.title2)
                        }
                        .accessibilityLabel(state == 1 ? "Remove favorite" : "Favorite")
                    }
                }
                playerMenu(details, player: player)
            }
            .buttonStyle(.plain)
            if let duration = player.duration?.doubleValue, duration.isFinite, duration > 0 {
                PhonePlaybackProgress(player: player, duration: duration, model: model)
                    .tint(.white)
                    .id(player.trackId ?? player.id)
            }
            HStack(spacing: 8) {
                if let shuffle = player.shuffle?.boolValue {
                    command("Shuffle", icon: "shuffle", value: "shuffle", player: player, active: shuffle)
                }
                command("Previous", icon: "backward.fill", value: "previous", player: player)
                command(
                    player.isPlaying ? (player.canPause ? "Pause" : "Stop") : "Play",
                    icon: player.isPlaying ? (player.canPause ? "pause.fill" : "stop.fill") : "play.fill",
                    value: "toggle", player: player, primary: true
                )
                command("Next", icon: "forward.fill", value: "next", player: player)
                if let mode = player.repeatMode {
                    command("Repeat", icon: mode == "ONE" ? "repeat.1" : "repeat",
                            value: "repeat", player: player, active: mode != "OFF")
                }
            }
            if let volume = player.volume?.doubleValue, volume.isFinite {
                HStack {
                    Image(systemName: "speaker.fill").accessibilityHidden(true)
                    PhoneVolumeSlider(player: player, volume: volume, model: model)
                        .tint(.white.opacity(0.85)).id(player.id)
                    Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                }
            }
            HStack {
                Button {
                    showLyrics.toggle()
                    if showLyrics { showQueue = false }
                } label: {
                    Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Lyrics")
                .accessibilityAddTraits(showLyrics ? .isSelected : [])
                .frame(maxWidth: .infinity)
                Button { panel = .outputs } label: {
                    Image(systemName: "speaker.wave.2").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Output & Control")
                .frame(maxWidth: .infinity)
                Button {
                    showQueue.toggle()
                    if showQueue { showLyrics = false }
                } label: {
                    Image(systemName: showQueue ? "list.bullet.circle.fill" : "list.bullet")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Queue")
                .accessibilityAddTraits(showQueue ? .isSelected : [])
                .frame(maxWidth: .infinity)
            }
            .font(.title2)
            .buttonStyle(.plain)
        }
    }

    private func command(
        _ label: LocalizedStringKey, icon: String, value: String,
        player: PhonePlayerState, primary: Bool = false, active: Bool = false
    ) -> some View {
        Button { model.command(value, player: player) } label: {
            Image(systemName: icon)
                .font(.system(size: primary ? 39 : (value == "previous" || value == "next" ? 28 : 17), weight: .semibold))
                .frame(minWidth: primary ? 72 : 44, minHeight: 58)
                .frame(maxWidth: primary ? 88 : 58)
                .background {
                    if primary { RoundedRectangle(cornerRadius: 22).fill(.white.opacity(0.18)) }
                }
                .foregroundStyle(active ? .mint : .white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func playerMenu(_ details: PhonePlaybackDetails?, player: PhonePlayerState) -> some View {
        Menu {
            Button { panel = .history } label: { Label("Playback history", systemImage: "clock.arrow.circlepath") }
            if bridge.audioChain(id: player.id) != nil {
                Button { panel = .audioChain } label: { Label("Audio signal path", systemImage: "waveform.path") }
            }
            if let details {
                if let item = details.item, item is Track || library.opensDetails(item: item) {
                    Button { panel = .mediaDetails } label: { Label("Media details", systemImage: "info.circle") }
                }
                if !details.chapters.isEmpty {
                    Button { panel = .chapters } label: { Label("Chapters", systemImage: "list.number") }
                }
                if let speed = details.speed?.doubleValue {
                    Menu {
                        ForEach([0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3], id: \.self) { value in
                            Button {
                                bridge.setSpeed(id: player.id, speed: value)
                            } label: {
                                if speed == value { Label(speedString(value), systemImage: "checkmark") }
                                else { Text(speedString(value)) }
                            }
                        }
                    } label: { Label("Playback speed", systemImage: "speedometer") }
                }
                if details.canSetSleepTimer {
                    Button { panel = .sleep } label: { Label("Sleep timer", systemImage: "timer") }
                }
                if details.canUseDsp {
                    Button { panel = .dsp } label: { Label("DSP", systemImage: "slider.horizontal.3") }
                }
                if details.canUseAmbient {
                    Button { panel = .ambient } label: { Label("Ambient sound", systemImage: "waveform") }
                }
                if details.canAnnounce {
                    Button { panel = .announcement } label: { Label("Announcement", systemImage: "mic") }
                }
                if details.canEditLibrary, let item = details.item, item.uri != nil {
                    Button { playlistItem = item } label: { Label("Add to playlist", systemImage: "text.badge.plus") }
                }
                if details.canFavoriteStream {
                    Button {
                        bridge.favoriteStream(id: player.id) { showFavoriteError = !$0.boolValue }
                    } label: { Label("Favorite", systemImage: "heart") }
                }
            }
            if let dj = bridge.queueDjMenu(id: player.id) {
                Menu {
                    Button("Off") { bridge.setQueueDj(id: player.id, hostId: nil) }
                    ForEach(dj.hosts, id: \.id) { host in
                        Button { bridge.setQueueDj(id: player.id, hostId: host.id) } label: {
                            if dj.selectedHostId == host.id { Label(host.name, systemImage: "checkmark") }
                            else { Text(host.name) }
                        }
                    }
                } label: { Label("Queue DJ", systemImage: "radio") }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title2).frame(minWidth: 36, minHeight: 44)
        }
        .accessibilityLabel("Playback options")
    }

    private func speedString(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }

    @ViewBuilder private func queue(_ player: PhonePlayerState) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text("Queue").font(.headline)
                Spacer()
                if let items = player.queue, !items.isEmpty {
                    EditButton()
                    Button { clearQueue = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Clear queue")
                }
            }
            .padding(.horizontal, 10)
            if let items = player.queue, !items.isEmpty {
                List {
                    ForEach(items, id: \.id) { item in
                        Button { model.playQueueItem(item, player: player) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                if player.currentItemId == item.id { Label(item.title, systemImage: "waveform") }
                                else { Text(item.title) }
                                if let subtitle = item.subtitle {
                                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(!item.isPlayable)
                        .contextMenu {
                            if model.canEditLibrary, let item = bridge.queueMedia(id: player.id, item: item.id) {
                                Button { playlistItem = item } label: {
                                    Label("Add to playlist", systemImage: "text.badge.plus")
                                }
                            }
                        }
                        .listRowBackground(Color.clear)
                        .deleteDisabled(item.id == player.currentItemId)
                        .moveDisabled(items.firstIndex { $0.id == item.id }.map {
                            $0 <= (items.firstIndex { $0.id == player.currentItemId } ?? -1)
                        } ?? true)
                    }
                    .onDelete { offsets in bridge.removeQueueItems(id: player.id, itemIds: offsets.map { items[$0].id }) }
                    .onMove { offsets, destination in
                        guard offsets.count == 1, let start = offsets.first else { return }
                        let index = destination > start ? destination - 1 : destination
                        bridge.moveQueueItem(id: player.id, item: items[start].id, index: Int32(index))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.colorScheme, .dark)
            } else {
                Spacer()
                Text("Queue is empty").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(10)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct PlayerDismissPan: UIViewRepresentable {
    let acceptsTouch: (CGPoint) -> Bool
    let onDismiss: () -> Void

    func makeUIView(context: Context) -> GestureAnchor {
        let anchor = GestureAnchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ anchor: GestureAnchor, context: Context) {
        anchor.acceptsTouch = acceptsTouch
        anchor.onDismiss = onDismiss
    }

    static func dismantleUIView(_ anchor: GestureAnchor, coordinator: ()) {
        anchor.detachPan()
    }

    final class GestureAnchor: UIView, UIGestureRecognizerDelegate {
        var acceptsTouch: ((CGPoint) -> Bool)?
        var onDismiss: (() -> Void)?

        private lazy var pan: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            recognizer.delegate = self
            recognizer.maximumNumberOfTouches = 1
            recognizer.cancelsTouchesInView = false
            return recognizer
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detachPan()
            // A recognizer on the window sees the same touch as the player's scroll view.
            window?.addGestureRecognizer(pan)
        }

        func detachPan() {
            pan.view?.removeGestureRecognizer(pan)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let point = touch.location(in: self)
            guard bounds.contains(point), acceptsTouch?(point) == true else { return false }
            var touchedView = touch.view
            while let view = touchedView {
                if view is UISlider { return false }
                if let scroll = view as? UIScrollView,
                   scroll.contentOffset.y > -scroll.adjustedContentInset.top + 3 {
                    return false
                }
                touchedView = view.superview
            }
            return true
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let translation = pan.translation(in: self)
            let direction = translation == .zero ? pan.velocity(in: self) : translation
            return direction.y > abs(direction.x) * 1.25
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func handlePan(_ sender: UIPanGestureRecognizer) {
            guard sender.state == .ended else { return }
            let distance = sender.translation(in: self)
            guard distance.y > abs(distance.x) * 1.25 else { return }
            if distance.y >= 65 || (distance.y >= 32 && sender.velocity(in: self).y >= 500) {
                onDismiss?()
            }
        }
    }
}

private struct PlayerScrollingPanelFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .null
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

private enum PhoneArtworkTone {
    static let defaultColor = Color(red: 0.12, green: 0.27, blue: 0.30)
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    static func color(_ image: UIImage?) -> Color {
        guard let image = image?.cgImage else { return defaultColor }
        let input = CIImage(cgImage: image)
        let filter = CIFilter.areaAverage()
        filter.inputImage = input
        filter.extent = input.extent
        guard let average = filter.outputImage else { return defaultColor }
        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes {
            context.render(average, toBitmap: $0.baseAddress!, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        }
        return Color(red: Double(rgba[0]) / 470, green: Double(rgba[1]) / 470, blue: Double(rgba[2]) / 470)
    }
}

private struct PhoneLyricsView: View {
    let playerId: String
    let trackId: String?
    @State private var lyrics: PhoneLyrics?
    @State private var request: ComposeApp.Cancellable?
    @State private var loading = true
    @State private var offset = 0
    @State private var requestId = UUID()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 9) {
            if loading { ProgressView().padding() }
            else if let lyrics {
                if let text = lyrics.text {
                    ScrollView { Text(text).frame(maxWidth: .infinity, alignment: .leading).padding(12) }
                } else {
                    synced(lyrics.lines)
                    Stepper("Lyrics offset: \(offset) ms", value: $offset, in: -2000...2000, step: 100)
                        .font(.caption).padding(.horizontal, 10)
                }
            } else {
                Text("No lyrics available").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 22))
        .onAppear(perform: load)
        .onChange(of: trackId) { _ in load() }
        .onChange(of: playerId) { _ in load() }
        .onDisappear {
            requestId = UUID()
            request?.cancel()
        }
    }

    private func synced(_ lines: [LrcLine]) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let time = PhoneUiBridge.shared.position(playerId: playerId) * 1000 + Double(offset)
            let current = lines.lastIndex { Double($0.timeMs) <= time }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(lines.indices, id: \.self) { index in
                            Text(lines[index].text)
                                .font(.headline)
                                .foregroundStyle(current == index ? .white : .white.opacity(0.50))
                                .id(index)
                        }
                    }
                    .padding(13)
                }
                .onAppear {
                    if let current { proxy.scrollTo(current, anchor: .center) }
                }
                .onChange(of: current) { index in
                    if let index {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(index, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func load() {
        request?.cancel()
        let id = UUID()
        requestId = id
        loading = true
        lyrics = nil
        offset = 0
        request = PhonePlaybackBridge.shared.fetchLyrics(id: playerId) {
            guard requestId == id else { return }
            lyrics = $0
            loading = false
        }
    }
}

private struct PhonePlayerList<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(content: content)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct PhonePlaybackHistoryView: View {
    @State private var rows: [PlaybackHistoryTrack] = []
    @State private var status = ""
    @State private var subscription: ComposeApp.Cancellable?
    private let bridge = PhonePlaybackBridge.shared

    var body: some View {
        PhonePlayerList(title: "Playback history") {
            if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary) }
            ForEach(rows, id: \.uri) { track in
                Button { bridge.playHistory(track: track) } label: {
                    HStack {
                        PhoneArtwork(url: track.imageUrl, size: 38)
                        VStack(alignment: .leading) {
                            Text(track.name)
                            Text(track.artist).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .refreshable { bridge.loadHistory() }
        .onAppear {
            subscription = bridge.observeHistory { rows, status in
                self.rows = rows
                self.status = status
            }
            bridge.loadHistory()
        }
        .onDisappear { subscription?.cancel() }
    }
}

private struct PhoneDspView: View {
    let playerId: String
    @State private var state: DspSettingsViewModel.DspDialogState?
    @State private var subscription: ComposeApp.Cancellable?
    private let bridge = PhonePlaybackBridge.shared

    var body: some View {
        PhonePlayerList(title: "DSP") {
            if let content = state as? DspSettingsViewModel.DspDialogStateContent {
                Toggle("DSP", isOn: Binding(get: { content.config.enabled }, set: { _ in bridge.toggleDsp(id: playerId) }))
                ForEach(content.presets.indices, id: \.self) { index in
                    let preset = content.presets[index]
                    Button { bridge.applyDsp(id: playerId, preset: preset) } label: {
                        if content.config.presetId == preset.presetId && preset.presetId != nil {
                            Label(preset.name, systemImage: "checkmark")
                        } else { Text(preset.name) }
                    }
                }
            } else if state is DspSettingsViewModel.DspDialogStateError {
                Button("Try again") { bridge.loadDsp(id: playerId) }
            } else { ProgressView() }
        }
        .onAppear {
            subscription = bridge.observeDsp { state = $0 }
            bridge.loadDsp(id: playerId)
        }
        .onDisappear { subscription?.cancel() }
    }
}

private struct PhoneAnnouncementView: View {
    let playerId: String
    @State private var message = ""
    @State private var chime = true
    @State private var useVolume = false
    @State private var volume = 50.0
    @State private var held = false
    @State private var recording: LiveRecording?
    @State private var chimeRequest: ComposeApp.Cancellable?
    private let bridge = PhonePlaybackBridge.shared

    var body: some View {
        let availability = bridge.announcementAvailability(id: playerId)
        PhonePlayerList(title: "Announcement") {
            Toggle("Play a chime", isOn: $chime)
            Toggle("Set announcement volume", isOn: $useVolume)
            if useVolume {
                Slider(value: $volume, in: 0...100).accessibilityLabel("Volume")
            }
            if availability.text {
                TextField("Announcement message", text: $message, axis: .vertical)
                Button("Send announcement") {
                    bridge.announce(id: playerId, message: message, chime: chime, volume: useVolume ? Int32(volume) : -1)
                    message = ""
                }
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if availability.voice {
                Label(held ? "Recording…" : "Hold to talk", systemImage: held ? "mic.fill" : "mic")
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.08, perform: {}, onPressingChanged: hold)
                    .accessibilityAction(named: Text("Toggle recording")) { hold(!held) }
            }
        }
        .onAppear {
            chimeRequest = bridge.announcementChime(id: playerId) { value in
                if let value { chime = value.boolValue }
            }
        }
        .onDisappear {
            chimeRequest?.cancel()
            hold(false)
        }
    }

    private func hold(_ pressed: Bool) {
        guard pressed != held else { return }
        held = pressed
        if !pressed {
            recording?.finish()
            recording = nil
            return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                guard granted, held else { return }
                recording = bridge.startVoice(id: playerId, chime: chime, volume: useVolume ? Int32(volume) : -1)
            }
        }
    }
}

private struct PhoneAmbientSoundView: View {
    let playerId: String
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?
    @State private var volume = 100.0
    @State private var sounds: [PhoneChoice]?
    @State private var failed = false
    @State private var request: ComposeApp.Cancellable?
    private let bridge = PhonePlaybackBridge.shared

    var body: some View {
        PhonePlayerList(title: "Ambient sound") {
            if let sounds {
                Picker("Ambient sound", selection: $selected) {
                    Text("Off").tag(nil as String?)
                    if let selected, !sounds.contains(where: { $0.id == selected }) {
                        Text(bridge.currentOverlay(id: playerId)?.sourceName ?? selected).tag(Optional(selected))
                    }
                    ForEach(sounds, id: \.id) { sound in Text(sound.name).tag(Optional(sound.id)) }
                }
                if selected != nil {
                    Text("Volume: \(Int(volume))%")
                    Slider(value: $volume, in: 5...200, step: 5).accessibilityLabel("Volume")
                }
                Button("Apply") {
                    bridge.setAmbient(id: playerId, uri: selected, volume: Int32(volume))
                    dismiss()
                }
            } else if failed {
                Button("Try again", action: load)
            } else { ProgressView() }
        }
        .onAppear {
            if let overlay = bridge.currentOverlay(id: playerId) {
                selected = overlay.enabled ? overlay.sourceUri : nil
                volume = min(max(Double(overlay.volume), 5), 200)
            }
            load()
        }
        .onDisappear { request?.cancel() }
    }

    private func load() {
        failed = false
        request?.cancel()
        request = bridge.loadAmbient {
            sounds = $0
            failed = $0 == nil
        }
    }
}

import ComposeApp
import SwiftUI

func phoneColor(argb: Int32) -> Color {
    let value = UInt32(bitPattern: argb)
    return Color(
        red: Double((value >> 16) & 255) / 255,
        green: Double((value >> 8) & 255) / 255,
        blue: Double(value & 255) / 255
    )
}

struct PhoneAppearanceSettings: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var coverColors = PhoneSettingsBridge.shared.useCoverColors()
    private let bridge = PhoneSettingsBridge.shared

    var body: some View {
        Picker("Accent color", selection: Binding(
            get: { model.accent?.name ?? "DEFAULT" },
            set: { bridge.setAccent(name: $0) }
        )) {
            ForEach(bridge.accents(), id: \.name) { accent in
                Label {
                    Text(phoneSettingName(accent.name))
                } icon: {
                    Circle().fill(phoneColor(argb: colorScheme == .dark ? accent.dark : accent.light))
                        .frame(width: 16, height: 16)
                }
                .tag(accent.name)
            }
        }
        Toggle("Use artwork colors", isOn: $coverColors)
            .onChange(of: coverColors) { bridge.setCoverColors(enabled: $0) }
    }
}

struct PhoneDiagnosticsView: View {
    @State private var hasCrash = PhoneSettingsBridge.shared.hasCrashLog()
    @State private var confirmDelete = false
    private let bridge = PhoneSettingsBridge.shared

    var body: some View {
        List {
            Section {
                Button {
                    bridge.shareLogs(crash: false, title: String(localized: "Share logs"))
                } label: { Label("Share logs", systemImage: "square.and.arrow.up") }
                if hasCrash {
                    Button {
                        bridge.shareLogs(crash: true, title: String(localized: "Share crash report"))
                    } label: { Label("Share crash report", systemImage: "doc.text") }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete crash report", systemImage: "trash")
                    }
                }
            }
            Section("About") {
                let info = Bundle.main.infoDictionary
                LabeledContent("Version", value: info?["CFBundleShortVersionString"] as? String ?? "")
                LabeledContent("Build", value: info?["CFBundleVersion"] as? String ?? "")
                if let url = URL(string: "https://www.music-assistant.io") {
                    Link(destination: url) { Label("Music Assistant", systemImage: "safari") }
                }
            }
        }
        .navigationTitle("Diagnostics and About")
        .confirmationDialog("Delete the saved crash report?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete crash report", role: .destructive) {
                bridge.deleteCrashLog()
                hasCrash = bridge.hasCrashLog()
            }
        }
    }
}

struct PhoneSendspinView: View {
    @State private var state: PhoneSendspin?
    @State private var loaded = false
    @State private var subscription: ComposeApp.Cancellable?
    @State private var name = ""
    @State private var buffer = 10
    @State private var codec = ""
    @State private var depth = 16
    @State private var custom = false
    @State private var tls = false
    @State private var host = ""
    @State private var port = ""
    @State private var path = ""
    @State private var displayBuffer = true
    @State private var delay = 0
    @State private var invalid = false
    @State private var reset = false
    @State private var confirm = false
    private let bridge = PhoneSettingsBridge.shared

    var body: some View {
        Form {
            if loaded {
                Section("Local playback") {
                    TextField("Player name", text: $name)
                    Stepper("Buffer: \(buffer) s", value: $buffer, in: 5...30)
                    Picker("Codec", selection: $codec) {
                        ForEach(bridge.sendspinCodecs(), id: \.self) { Text($0).tag($0) }
                    }
                    if codec != "OPUS" {
                        Picker("Bit depth", selection: $depth) {
                            Text("16 bit").tag(16)
                            Text("24 bit").tag(24)
                        }
                    }
                    Toggle("Show playback buffer", isOn: $displayBuffer)
                        .onChange(of: displayBuffer) { bridge.setVisualBuffer(enabled: $0) }
                    Stepper("Playback delay: \(delay) ms", value: $delay, in: -2000...2000, step: 10)
                        .onChange(of: delay) { bridge.setDelay(milliseconds: Int32($0)) }
                }
                Section("Advanced connection") {
                    Toggle("Custom Sendspin server", isOn: $custom)
                    if custom {
                        TextField("Host", text: $host).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Port", text: $port).keyboardType(.numberPad)
                        TextField("Path", text: $path).textInputAutocapitalization(.never)
                        Toggle("Use TLS", isOn: $tls)
                    }
                }
                Section {
                    Button("Save", action: save)
                    Button("Restore defaults", role: .destructive) { reset = true }
                }
            } else { ProgressView() }
        }
        .navigationTitle("Sendspin")
        .onAppear { subscription = bridge.observeSendspin { value in
            let draftChanged = state.map {
                $0.name != value.name || $0.buffer != value.buffer || $0.codec != value.codec ||
                    $0.bitDepth != value.bitDepth || $0.custom != value.custom || $0.tls != value.tls ||
                    $0.host != value.host || $0.port != value.port || $0.path != value.path
            } ?? true
            let finishedConfirmation = state?.needsConfirmation == true && !value.needsConfirmation
            state = value
            if (draftChanged && !value.needsConfirmation) || finishedConfirmation {
                name = value.name
                buffer = Int(value.buffer)
                codec = value.codec
                depth = Int(value.bitDepth)
                custom = value.custom
                tls = value.tls
                host = value.host
                port = String(value.port)
                path = value.path
            }
            displayBuffer = value.visualBuffer
            delay = Int(value.delay)
            confirm = value.needsConfirmation
            loaded = true
        } }
        .onDisappear { subscription?.cancel() }
        .alert("Check the Sendspin settings", isPresented: $invalid) { Button("OK", role: .cancel) {} }
        .confirmationDialog("Restore Sendspin defaults?", isPresented: $reset, titleVisibility: .visible) {
            Button("Restore defaults", role: .destructive) { bridge.resetSendspin() }
        }
        .confirmationDialog("Apply settings and restart local playback?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Apply") { bridge.confirmSendspin() }
            Button("Cancel", role: .cancel) { bridge.cancelSendspin() }
        }
    }

    private func save() {
        invalid = !bridge.editSendspin(name: name, buffer: Int32(buffer), codec: codec, depth: Int32(depth), custom: custom,
                                     tls: tls, host: host, port: Int32(port) ?? (custom ? 0 : state?.port ?? 0), path: path)
    }
}

struct PhoneCarSettingsView: View {
    @State private var tabs: [PhoneCarTab] = []
    @State private var rules: [PhoneCarRule] = []
    @State private var presets: [DspConfigPreset] = []
    @State private var tabsRequest: ComposeApp.Cancellable?
    @State private var presetsRequest: ComposeApp.Cancellable?
    @State private var onConnect = ""
    @State private var onDisconnect = ""
    private let bridge = PhoneSettingsBridge.shared

    var body: some View {
        List {
            Section("CarPlay tabs") {
                ForEach(tabs, id: \.id) { tab in
                    Toggle(isOn: Binding(get: { tab.enabled }, set: { enabled in
                        bridge.saveCarTabs(tabs: tabs.map { $0.id == tab.id ? PhoneCarTab(id: $0.id, enabled: enabled) : $0 })
                    })) { Text(phoneSettingName(tab.id)) }
                }
                .onMove { from, to in
                    var tabs = tabs
                    tabs.move(fromOffsets: from, toOffset: to)
                    bridge.saveCarTabs(tabs: tabs)
                }
            }
            Section("CarPlay item actions") {
                ForEach(rules, id: \.kind) { rule in
                    if rule.bulk {
                        NavigationLink {
                            PhoneCarBulkRules(rule: rule) { reloadRules() }
                        } label: { Text(phoneSettingName(rule.kind)) }
                    } else {
                        Picker(selection: Binding(
                            get: { rule.selected.first ?? "PLAY_NOW" },
                            set: { bridge.saveCarRule(kind: rule.kind, options: [$0]); reloadRules() }
                        )) {
                            ForEach(rule.options, id: \.self) { Text(phoneSettingName($0)).tag($0) }
                        } label: { Text(phoneSettingName(rule.kind)) }
                    }
                }
            }
            Section("CarPlay DSP") {
                dspMenu(connect: true)
                dspMenu(connect: false)
            }
        }
        .navigationTitle("CarPlay")
        .toolbar { EditButton() }
        .onAppear {
            tabsRequest = bridge.observeCarTabs { tabs = $0 }
            presetsRequest = bridge.loadDspPresets { presets = $0 }
            reloadRules()
            reloadDsp()
        }
        .onDisappear {
            tabsRequest?.cancel()
            presetsRequest?.cancel()
        }
    }

    private func reloadRules() { rules = bridge.carRules() }
    private func reloadDsp() {
        onConnect = bridge.carDspSummary(connect: true)
        onDisconnect = bridge.carDspSummary(connect: false)
    }

    private func dspMenu(connect: Bool) -> some View {
        Menu {
            Button("Nothing") { bridge.setCarDsp(connect: connect, disable: false, preset: nil); reloadDsp() }
            Button("Disable DSP") { bridge.setCarDsp(connect: connect, disable: true, preset: nil); reloadDsp() }
            ForEach(presets.indices, id: \.self) { index in
                Button(presets[index].name) {
                    bridge.setCarDsp(connect: connect, disable: false, preset: presets[index])
                    reloadDsp()
                }
            }
        } label: {
            LabeledContent {
                Text(phoneSettingName(connect ? onConnect : onDisconnect)).foregroundStyle(.secondary)
            } label: {
                Text(connect ? "On connect" : "On disconnect")
            }
        }
    }
}

private struct PhoneCarBulkRules: View {
    let rule: PhoneCarRule
    let didSave: () -> Void
    @State private var actions: [String]
    @State private var selected: Set<String>
    @Environment(\.dismiss) private var dismiss

    init(rule: PhoneCarRule, didSave: @escaping () -> Void) {
        self.rule = rule
        self.didSave = didSave
        _actions = State(initialValue: rule.selected + rule.options.filter { !rule.selected.contains($0) })
        _selected = State(initialValue: Set(rule.selected))
    }

    var body: some View {
        List {
            ForEach(actions, id: \.self) { action in
                Toggle(isOn: phoneMembership(action, set: $selected)) { Text(phoneSettingName(action)) }
            }
            .onMove { actions.move(fromOffsets: $0, toOffset: $1) }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(Text(phoneSettingName(rule.kind)))
        .toolbar {
            Button("Save") {
                PhoneSettingsBridge.shared.saveCarRule(kind: rule.kind, options: actions.filter { selected.contains($0) })
                didSave()
                dismiss()
            }
        }
    }
}

private func phoneSettingName(_ value: String) -> LocalizedStringKey {
    let clean = value.replacingOccurrences(of: "_", with: " ")
    return LocalizedStringKey(clean == clean.uppercased() ? clean.capitalized : clean)
}

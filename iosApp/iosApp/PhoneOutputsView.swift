import AVKit
import ComposeApp
import SwiftUI

struct PhoneAirPlayButton: UIViewRepresentable {
    var onDarkBackground = false

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {
        picker.tintColor = onDarkBackground ? .white : .label
        picker.activeTintColor = .systemTeal
    }
}

struct PhoneOutputsView: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @State private var outputs: [PhoneOutput] = []
    @State private var hideUnavailable = false
    @State private var transferMode = false
    @State private var target: PhoneOutput?
    @State private var group: GroupTarget?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var errorSubscription: ComposeApp.Cancellable?
    @State private var transferFailed = false
    @State private var transferPending = false
    @State private var transferAttempt = 0
    @State private var discoveryHelp = false
    private let bridge = PhonePlaybackBridge.shared
    private struct GroupTarget: Identifiable { let id: String }

    private var visibleOutputs: [PhoneOutput] {
        hideUnavailable ? outputs.filter { $0.selectable } : outputs
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let player = model.selected {
                        LabeledContent("Current control", value: player.name)
                    }
                    Picker("Output mode", selection: $transferMode) {
                        Text("Control device only").tag(false)
                        Text("Transfer music").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(model.selected?.canTransfer != true || transferPending)
                    Text(transferMode
                         ? "The control target updates after the server confirms the transfer."
                         : "Selecting a device changes which player you control.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    HStack {
                        Label("System AirPlay", systemImage: "airplayaudio")
                        Spacer()
                        PhoneAirPlayButton().frame(width: 44, height: 44)
                    }
                    Text("AirPlay routes this iPhone’s audio.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Music Assistant devices") {
                    Toggle(isOn: Binding(
                        get: { hideUnavailable },
                        set: { bridge.setHideUnavailable(hide: $0) }
                    )) { Label("Hide unavailable devices", systemImage: "eye.slash") }
                    ForEach(visibleOutputs, id: \.id) { output in
                        outputRow(output)
                    }
                    .onMove { source, destination in
                        var ids = visibleOutputs.map(\.id)
                        ids.move(fromOffsets: source, toOffset: destination)
                        bridge.reorderOutputs(ids: ids)
                    }
                    if outputs.isEmpty {
                        Text("No players available").foregroundStyle(.secondary)
                    }
                    DisclosureGroup("Device sources and setup", isExpanded: $discoveryHelp) {
                        Text("Music Assistant players come from providers configured on the server. AirPlay devices on the same network are also available in the system route picker.")
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Output & Control")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
            .sheet(item: $group) { item in
                PhoneOutputGroupView(groupId: item.id, outputs: $outputs)
            }
        }
        .onAppear {
            bridge.clearTransferError()
            subscription = bridge.observeOutputs { outputs, hidden in
                self.outputs = outputs
                self.hideUnavailable = hidden.boolValue
            }
            errorSubscription = bridge.observeTransferError { failed in
                if failed.boolValue {
                    transferPending = false
                    transferFailed = true
                }
            }
        }
        .onDisappear {
            subscription?.cancel()
            errorSubscription?.cancel()
            subscription = nil
            errorSubscription = nil
        }
        .onChange(of: model.selectedId) { _ in transferPending = false }
        .onChange(of: model.selected?.canTransfer) { canTransfer in
            if canTransfer != true { transferMode = false }
        }
        .task(id: transferAttempt) {
            guard transferPending else { return }
            do {
                try await Task.sleep(nanoseconds: 15_000_000_000)
                transferPending = false
            } catch {}
        }
        .confirmationDialog(
            "Transfer music to this device?",
            isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
            titleVisibility: .visible,
            presenting: target
        ) { output in
            Button("Transfer music") {
                guard let source = model.selectedId else { return }
                transferPending = bridge.transfer(source: source, target: output.id)
                if transferPending { transferAttempt += 1 }
                else { transferFailed = true }
                target = nil
            }
        } message: { output in
            Text(output.name)
        }
        .alert("Music transfer failed", isPresented: $transferFailed) {
            Button("OK", role: .cancel) { bridge.clearTransferError() }
        }
    }

    private func outputRow(_ output: PhoneOutput) -> some View {
        HStack {
            Button {
                if transferMode { target = output }
                else { PhoneUiBridge.shared.selectPlayer(idOrName: output.id) }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(output.name).foregroundStyle(.primary)
                        Text(output.provider).font(.caption).foregroundStyle(.secondary)
                        if !output.available { Text("Unavailable").font(.caption).foregroundStyle(.secondary) }
                    }
                } icon: {
                    Image(systemName: output.local ? "iphone" : "hifispeaker")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!output.selectable || (transferMode && (!output.available || output.id == model.selectedId)) || transferPending)
            if output.id == model.selectedId {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                    .accessibilityLabel("Current control")
            }
            if output.canGroup {
                Button { group = GroupTarget(id: output.groupId ?? output.id) } label: {
                    Image(systemName: "speaker.2").frame(minWidth: 36, minHeight: 36)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Group members")
            }
        }
        .contextMenu {
            if output.canPower {
                Button { bridge.setPower(id: output.id, on: !output.powered) } label: {
                    Label(output.powered ? "Power off" : "Power on", systemImage: "power")
                }
            }
        }
    }
}


private struct PhoneOutputGroupView: View {
    let groupId: String
    @Binding var outputs: [PhoneOutput]
    @Environment(\.dismiss) private var dismiss
    private let bridge = PhonePlaybackBridge.shared

    private var group: PhoneOutput? { outputs.first { $0.id == groupId } }
    private var members: [PlayerData.ChildBind] { group?.members ?? [] }

    var body: some View {
        NavigationStack {
            List {
                if let group {
                    Section(group.name) {
                        PhoneOutputControls(output: group)
                    }
                }
                Section("Group members") {
                    if members.isEmpty {
                        Text("No compatible group members reported by the server.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(members, id: \.id) { member in
                        Toggle(isOn: Binding(
                            get: { member.isBound },
                            set: { _ = bridge.setMember(groupId: groupId, memberId: member.id, included: $0) }
                        )) { Text(member.name) }
                        .disabled(!member.isManageable)
                        if member.isBound, let output = outputs.first(where: { $0.id == member.id }) {
                            PhoneOutputControls(output: output)
                        }
                    }
                }
                if bridge.canLeaveGroup(id: groupId) {
                    Button("Leave group", role: .destructive) {
                        if bridge.leaveGroup(id: groupId) { dismiss() }
                    }
                }
            }
            .navigationTitle("Group members")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { bridge.loadDelays(ids: [groupId] + members.map(\.id)) }
            .onChange(of: members.map(\.id)) { bridge.loadDelays(ids: [groupId] + $0) }
        }
    }
}

private struct PhoneOutputControls: View {
    let output: PhoneOutput
    @State private var volumeDraft: Double?
    private let bridge = PhonePlaybackBridge.shared

    var body: some View {
        if let volume = output.volume?.doubleValue {
            Slider(value: Binding(get: { volumeDraft ?? volume }, set: { volumeDraft = $0 }), in: 0...100) { editing in
                if !editing, let volumeDraft {
                    bridge.setVolume(id: output.id, volume: volumeDraft)
                    self.volumeDraft = nil
                }
            }
            .accessibilityLabel("Volume")
        }
        if let muted = output.muted?.boolValue {
            Button { bridge.toggleMute(id: output.id) } label: {
                Label(muted ? "Unmute" : "Mute", systemImage: muted ? "speaker.wave.2" : "speaker.slash")
            }
        }
        if let delay = output.delay?.intValue {
            HStack {
                Text("Delay: \(delay) ms")
                Spacer()
                Button { bridge.adjustDelay(id: output.id, delta: -10) } label: { Image(systemName: "minus.circle") }
                    .accessibilityLabel("Slow down")
                    .disabled(!output.canSlowDown)
                Button { bridge.adjustDelay(id: output.id, delta: 10) } label: { Image(systemName: "plus.circle") }
                    .accessibilityLabel("Speed up")
                    .disabled(!output.canSpeedUp)
            }
            .buttonStyle(.borderless)
        }
    }
}

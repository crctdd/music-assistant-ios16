import AVFoundation
import ComposeApp
import UniformTypeIdentifiers
import SwiftUI

struct PhoneConnectionView: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @State private var address = PhoneUiBridge.shared.savedServerUrl() ?? ""
    @State private var remoteId = PhoneUiBridge.shared.savedRemoteId()
    @State private var useRemote = false
    @State private var invalidServer = false
    @State private var confirmLogout = false
    @State private var connections: [ConnectionHistoryEntry] = []
    @State private var certificate: String?
    @State private var subscription: ComposeApp.Cancellable?
    @State private var scan = false
    @State private var chooseCertificate = false
    @State private var confirmCertificate = false
    @State private var certificateBytes: Data?
    @State private var certificateName = ""
    @State private var certificatePassword = ""
    @State private var certificateIssue: LocalizedStringKey?
    @State private var certificateAlert = false
    private let settings = PhoneSettingsBridge.shared

    var body: some View {
        NavigationStack {
            Form {
                switch model.connection {
                case .connected:
                    Section("Connection") {
                        Label("Connected", systemImage: "checkmark.circle")
                        Button("Disconnect", role: .destructive) { PhoneUiBridge.shared.disconnect() }
                        Button("Sign out", role: .destructive) { confirmLogout = true }
                    }
                case .connecting:
                    Section {
                        ProgressView("Connecting…")
                        Button("Cancel connection", role: .cancel) { PhoneUiBridge.shared.disconnect() }
                    }
                case .awaitingLogin:
                    PhoneLoginForm(model: model)
                    Section {
                        Button("Change server") { PhoneUiBridge.shared.disconnect() }
                    }
                default:
                    Section("Connection") {
                        Picker("Connection method", selection: $useRemote) {
                            Text("Server address").tag(false)
                            Text("Remote access").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if useRemote {
                            TextField("Remote ID", text: $remoteId)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button { scan = true } label: { Label("Scan remote access QR code", systemImage: "qrcode.viewfinder") }
                        } else {
                            TextField("Server URL", text: $address, prompt: Text("http://server:8095"))
                                .keyboardType(.URL)
                                .textContentType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button("Connect", action: connect)
                            .disabled(useRemote ? trimmed(remoteId).isEmpty : trimmed(address).isEmpty)
                    }
                    if !connections.isEmpty {
                        Section("Connection history") {
                            ForEach(connections, id: \.historyKey) { entry in
                                Button {
                                    if let address = entry.connectionInfo?.webUrl {
                                        useRemote = false
                                        self.address = address
                                    } else if let id = entry.remoteId {
                                        useRemote = true
                                        remoteId = id
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.serverName ?? entry.displayAddress)
                                        if entry.serverName != nil { Text(entry.displayAddress).font(.caption).foregroundStyle(.secondary) }
                                    }
                                }
                                .swipeActions {
                                    Button(role: .destructive) { settings.removeConnection(entry: entry) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    if !useRemote {
                        Section("Client certificate") {
                            if let certificate {
                                Label(certificate, systemImage: "checkmark.shield")
                                Button("Remove certificate", role: .destructive) { settings.clearCertificate() }
                            }
                            Button { chooseCertificate = true } label: {
                                Label("Import PKCS#12 certificate", systemImage: "doc.badge.plus")
                            }
                        }
                    }
                    if model.connectionIssue == .localNetworkDenied {
                        Section {
                            Text("Allow local network access in iOS Settings to connect to your server.")
                            if let settings = URL(string: UIApplication.openSettingsURLString) {
                                Link("Open iOS Settings", destination: settings)
                            }
                        }
                    } else if model.connectionIssue == .connectionFailed {
                        Text("Couldn’t connect to the server.").foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                subscription = settings.observeConnections { rows, alias in
                    connections = rows
                    certificate = alias
                }
                settings.verifyCertificate()
            }
            .onDisappear { subscription?.cancel() }
            .sheet(isPresented: $scan) {
                PhoneQRScannerView { code in
                    if let parts = URLComponents(string: code),
                       let remote = parts.queryItems?.first(where: { $0.name == "remote_id" })?.value {
                        remoteId = remote
                    } else { remoteId = code }
                    scan = false
                }
            }
            .fileImporter(isPresented: $chooseCertificate, allowedContentTypes: [
                UTType(filenameExtension: "p12") ?? .data,
                UTType(filenameExtension: "pfx") ?? .data,
            ]) { result in
                guard case let .success(url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard (1...2_000_000).contains(length) else {
                        showCertificateError("Couldn’t read the certificate.")
                        return
                    }
                    certificateBytes = try Data(contentsOf: url)
                    certificateName = url.deletingPathExtension().lastPathComponent
                    confirmCertificate = true
                } catch { showCertificateError("Couldn’t read the certificate.") }
            }
            .alert("Certificate password", isPresented: $confirmCertificate) {
                SecureField("Password", text: $certificatePassword)
                Button("Cancel", role: .cancel) { clearCertificateDraft() }
                Button("Import") { importCertificate() }
            }
            .alert("Certificate", isPresented: $certificateAlert) {
                Button("OK", role: .cancel) { if certificateBytes != nil { confirmCertificate = true } }
            } message: { Text(certificateIssue ?? "Couldn’t read the certificate.") }
            .navigationTitle("Server and account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Check the server address or remote ID", isPresented: $invalidServer) {
                Button("OK", role: .cancel) {}
            }
            .confirmationDialog("Sign out of this server?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { PhoneUiBridge.shared.logout() }
            }
        }
    }

    private func clearCertificateDraft() {
        certificateBytes = nil
        certificatePassword = ""
        certificateName = ""
    }

    private func importCertificate() {
        guard let certificateBytes else { return }
        settings.importCertificate(bytes: certificateBytes, password: certificatePassword, name: certificateName) { result in
            if result.intValue == 0 { clearCertificateDraft() }
            else if result.intValue == 1 { showCertificateError("Incorrect certificate password.") }
            else {
                clearCertificateDraft()
                showCertificateError("Couldn’t import the certificate.")
            }
            certificatePassword = ""
        }
    }

    private func showCertificateError(_ issue: LocalizedStringKey) {
        certificateIssue = issue
        certificateAlert = true
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func connect() {
        if useRemote {
            invalidServer = !PhoneUiBridge.shared.connectRemote(remoteId: trimmed(remoteId))
            return
        }
        let server = trimmed(address)
        let input = server.contains("://") ? server : "http://" + server
        guard let url = URLComponents(string: input),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.percentEncodedHost, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
            invalidServer = true
            return
        }
        let secure = scheme == "https"
        let port = url.port ?? (secure ? 443 : 8095)
        guard (1...65535).contains(port) else {
            invalidServer = true
            return
        }
        PhoneUiBridge.shared.connectDirect(host: host, port: String(port), secure: secure, basePath: url.percentEncodedPath)
    }
}

private struct PhoneLoginForm: View {
    @ObservedObject var model: PhoneModel
    @State private var providers: [AuthProvider]?
    @State private var providerRequest: ComposeApp.Cancellable?
    @State private var providersFailed = false
    @State private var username = ""
    @State private var password = ""
    @State private var token = ""
    @State private var useToken = false
    @State private var signingIn = false
    @State private var error: String?

    private var builtin: AuthProvider? { providers?.first { $0.type == "builtin" } }
    private var identityProviders: [AuthProvider] { providers?.filter { $0.type != "builtin" } ?? [] }

    var body: some View {
        Section("Sign in") {
            Toggle("Use access token", isOn: $useToken)
            if useToken {
                SecureField("Access token", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Sign in") { login(provider: nil) }
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || signingIn)
            } else {
                if let builtin {
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                    Button("Sign in") { login(provider: builtin) }
                        .disabled(username.isEmpty || password.isEmpty || signingIn)
                }
                ForEach(identityProviders, id: \.id) { provider in
                    Button { login(provider: provider) } label: {
                        Label(provider.id, systemImage: "person.crop.circle.badge.checkmark")
                    }
                    .disabled(signingIn)
                }
                if providers == nil {
                    if providersFailed {
                        Button("Retry loading sign-in methods", action: loadProviders)
                    } else { ProgressView() }
                } else if providers?.isEmpty == true {
                    Text("Use an access token to sign in.").foregroundStyle(.secondary)
                }
            }
            if signingIn { ProgressView() }
            if let message = error ?? model.authError {
                Text(message).foregroundStyle(.red)
            }
        }
        .onAppear(perform: loadProviders)
        .onDisappear {
            providerRequest?.cancel()
            providerRequest = nil
            password = ""
            token = ""
        }
    }

    private func loadProviders() {
        providerRequest?.cancel()
        providersFailed = false
        providerRequest = PhoneUiBridge.shared.loadAuthProviders { result in
            providers = result
            providersFailed = result == nil
        }
    }

    private func login(provider: AuthProvider?) {
        error = nil
        model.authError = nil
        signingIn = true
        PhoneUiBridge.shared.login(
            provider: provider, username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password, token: token.trimmingCharacters(in: .whitespacesAndNewlines)
        ) { message in
            signingIn = false
            error = message
        }
    }
}

private struct PhoneQRScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var denied = false
    @State private var permitted = false
    let scanned: (String) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if permitted { PhoneCameraPreview(scanned: scanned) }
                else if denied { Text("Allow camera access in iOS Settings to scan a QR code.").padding() }
                else { ProgressView() }
            }
            .navigationTitle("Scan QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            permitted = await AVCaptureDevice.requestAccess(for: .video)
            denied = !permitted
        }
    }
}

private struct PhoneCameraPreview: UIViewControllerRepresentable {
    let scanned: (String) -> Void

    func makeUIViewController(context: Context) -> PhoneCameraController {
        PhoneCameraController(scanned: scanned)
    }

    func updateUIViewController(_ controller: PhoneCameraController, context: Context) {}
}

private final class PhoneCameraController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "io.music-assistant.qr-camera")
    private var preview: AVCaptureVideoPreviewLayer?
    private let scanned: (String) -> Void
    private var delivered = false

    init(scanned: @escaping (String) -> Void) {
        self.scanned = scanned
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard preview != nil else { return }
        captureQueue.async { [session] in session.startRunning() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        captureQueue.async { [session] in session.stopRunning() }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !delivered else { return }
        guard let value = (metadataObjects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        delivered = true
        scanned(value)
    }
}

import ComposeApp
import SwiftUI

struct PhoneConnectionView: View {
    @ObservedObject var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @State private var address = PhoneUiBridge.shared.savedServerUrl() ?? ""
    @State private var remoteId = PhoneUiBridge.shared.savedRemoteId()
    @State private var useRemote = false
    @State private var invalidServer = false
    @State private var confirmLogout = false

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

import Foundation
import SwiftUI
import ServiceManagement
import CryptoKit
import Security

/// Everything the menu shows: signing in, setting up this Mac, and connecting.
@MainActor
final class VPNModel: ObservableObject {
    enum Stage { case signIn, waiting, ready }
    enum Section: Hashable { case connection, workspace, files, ssh, profile, settings }
    /// The VPS's address inside the VPN (used for SSH). All traffic goes through the tunnel (full tunnel).
    static let serverAddress = "10.88.0.1"
    struct SSHServer: Identifiable { let id: String; let name: String; let host: String }
    static let sshServers = [SSHServer(id: "hn-vps", name: "Fasthosts", host: "10.88.0.1"), SSHServer(id: "home", name: "Home · Primary", host: "10.231.74.2")]
    @Published var sshServerID = UserDefaults.standard.string(forKey: "sshServerID") ?? "hn-vps" {
        didSet { UserDefaults.standard.set(sshServerID, forKey: "sshServerID"); serverReachable = nil; if connected && !preview { Task { await checkServer() } } }
    }
    var sshServer: SSHServer { Self.sshServers.first { $0.id == sshServerID } ?? Self.sshServers[0] }
    var sshServerAddress: String { sshServer.host }
    /// Bumped when this Mac's WireGuard configuration must be fetched and installed again
    /// (2: split tunnel; 3: full tunnel again, all traffic goes through the VPN).
    static let configVersion = "4"
    enum UpdateState: Equatable { case idle, checking, upToDate, downloading, installing, failed(String) }

    /// One model for the app, so links back from the browser reach it.
    static let shared = VPNModel(preview: CommandLine.arguments.contains("--test-window-lifecycle"))

    @Published var stage: Stage = .signIn
    @Published var busy = false
    @Published var connectionPhase: String?
    @Published var traffic = SATTraffic()
    private var trafficTask: Task<Void, Never>?
    @Published var error: String?
    @Published var user: User?
    @Published var deviceName: String?
    @Published var deviceAddress: String?
    @Published var isSetUp = false
    @Published var connected = false
    @Published var ip: IPInfo?
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var section: Section = .connection
    @Published var avatar: NSImage?
    @Published var devices: [Device] = []
    @Published var profile: Profile?
    @Published var update: AppRelease?
    @Published var updateState: UpdateState = .idle
    @Published var helperOutdated = Paths.helperOutdated
    @Published var needsReconfigure = false
    /// Whether the server's SSH port answers through the VPN (nil while unknown).
    @Published var serverReachable: Bool?
    @Published var sshUser: String = UserDefaults.standard.string(forKey: "sshUser") ?? "root"
    @Published var sshBusy = false
    /// When the VPN last came on (for the connection timer).
    @Published var connectedSince: Date?
    /// Connecting always asks for the person's six-digit Horizon Network PIN first (checked by the server).
    /// `ssh` holds a typed SSH password to use once connected, when the connection was asked for by SSH.
    struct PinRequest: Equatable { let id = UUID(); var ssh: String?; var sshServerID: String? = nil }
    @Published var pinRequest: PinRequest?
    @Published var pinError: String?
    @Published var pinBusy = false
    @Published var pinAccepted = false
    /// Screenshots mode (--snapshot): sample data, no network, no keychain.
    let preview: Bool
    private var avatarTag: String?
    private var lastUpdateCheck = Date.distantPast

    private let api = API()
    private var timer: Timer?
    private var checkingStatus = false
    private var serverTask: Task<Shell.Result, Never>?
    private var serverTaskHost: String?
    private var refreshingEpoch: Int?
    private var profileEpoch: Int?
    private var sessionEpoch = 0
    private var statusEpoch = 0

    init(preview: Bool = false) {
        self.preview = preview
        if preview || CommandLine.arguments.contains("--app-manager-login-item") { return }
        if let token = Keychain.get("token") {
            api.token = token
            stage = .ready
            Task { await refresh() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let model = self else { return }
            Task { @MainActor in
                await model.checkStatus()
                if Date().timeIntervalSince(model.lastUpdateCheck) > 6 * 3600 { await model.checkForUpdate(quietly: true) }
            }
        }
        Task { await checkStatus() }
    }

    var wireGuardInstalled: Bool { preview || Paths.wireGuardInstalled }

    // MARK: Signing in

    /// Signing in happens on Horizon Network Auth in the browser. The app sends a challenge (a hash of a secret
    /// only it knows); after Auth, the browser opens hnnetwork://signed-in?code=… and the app swaps
    /// the code and its secret for its own sign-in.
    func signIn() {
        guard !busy else { return }
        sessionEpoch += 1
        error = nil
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = bytes.map { String(format: "%02x", $0) }.joined()
        let challenge = SHA256.hash(data: Data(verifier.utf8)).map { String(format: "%02x", $0) }.joined()
        Keychain.set("signInVerifier", verifier)
        var url = URLComponents(url: API.base.appendingPathComponent("auth/login"), resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "app", value: challenge)]
        if let address = url.url { NSWorkspace.shared.open(address) }
        stage = .waiting
    }

    func cancelSignIn() { guard stage == .waiting else { return }; sessionEpoch += 1; Keychain.set("signInVerifier", nil); error = nil; stage = .signIn }

    /// Called with hnnetwork://signed-in?code=… when Auth hands the sign-in back to the app.
    func completeSignIn(_ url: URL) async {
        guard url.scheme == "hnnetwork", url.host == "signed-in",
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else { return }
        guard let verifier = Keychain.get("signInVerifier") else { error = "That sign-in wasn’t started from this Mac. Please sign in again."; stage = .signIn; return }
        guard stage == .waiting, !busy else { return }
        let epoch = sessionEpoch
        error = nil; busy = true; defer { busy = false }
        do {
            let result = try await api.send("api/app/exchange", method: "POST", body: ["code": code, "verifier": verifier], as: SignInResult.self)
            guard epoch == sessionEpoch else { return }
            Keychain.set("signInVerifier", nil)
            try await finishSignIn(result)
            NSApp.activate(ignoringOtherApps: true)
        } catch {
            guard epoch == sessionEpoch else { return }
            Keychain.set("signInVerifier", nil)
            self.error = error.localizedDescription
            stage = .signIn
        }
    }

    private func finishSignIn(_ result: SignInResult) async throws {
        guard let token = result.token else { throw APIError(message: "Sign-in didn’t complete. Please try again.", status: 0) }
        api.token = token
        Keychain.set("token", token)
        user = result.user; profile = nil; devices = []; avatar = nil; avatarTag = nil; section = .connection
        stage = .ready
        await loadAvatar(result.user)
        await refresh()
    }

    /// Signing out disconnects, removes this Mac from the VPN and forgets its key.
    func signOut() async {
        guard !busy else { return }
        sessionEpoch += 1; statusEpoch += 1; pinRequest = nil; pinError = nil; pinBusy = false; pinAccepted = false
        busy = true; defer { busy = false }
        if !preview, Paths.helperInstalled {
            let result = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "remove"])
            guard result.status == 0 else { error = "Couldn’t disconnect and remove this Mac. " + lastLine(result.output); return }
        }
        if let device = Keychain.get("deviceId") {
            _ = try? await api.send("api/devices/" + device, method: "DELETE", as: OKResponse.self)
        }
        _ = try? await api.send("api/sign-out", method: "POST", body: [:], as: OKResponse.self)
        for key in ["token", "deviceId", "privateKey", "configVersion"] { Keychain.set(key, nil) }
        api.token = nil; user = nil; isSetUp = false; deviceName = nil; connected = false; ip = nil
        connectedSince = nil; serverReachable = nil; deviceAddress = nil; stopTraffic(); traffic = SATTraffic()
        avatar = nil; avatarTag = nil; profile = nil; devices = []; update = nil; updateState = .idle; section = .connection
        stage = .signIn
    }

    // MARK: Status

    func refresh() async {
        let epoch = sessionEpoch
        guard refreshingEpoch != epoch, api.token != nil else { return }
        refreshingEpoch = epoch; defer { if refreshingEpoch == epoch { refreshingEpoch = nil } }
        do {
            let me = try await api.send("api/me", as: Me.self)
            guard epoch == sessionEpoch else { return }
            user = me.user
            devices = me.devices
            await loadAvatar(me.user)
            guard epoch == sessionEpoch else { return }
            if let release = me.macApp { noteRelease(release) }
            let deviceId = Keychain.get("deviceId")
            let device = me.devices.first { $0.id == deviceId }
            deviceName = device?.name; deviceAddress = device?.address
            if device == nil, deviceId != nil {
                // Removed on the website or by an administrator: this Mac needs setting up again.
                Keychain.set("deviceId", nil); Keychain.set("privateKey", nil)
                if Paths.helperInstalled { _ = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "remove"]) }
            }
            isSetUp = device != nil && Paths.helperInstalled && FileManager.default.fileExists(atPath: "/usr/local/etc/hn-vpn")
            helperOutdated = Paths.helperOutdated
            needsReconfigure = isSetUp && Keychain.get("configVersion") != VPNModel.configVersion
            if section == .profile { await loadProfile() }
            await checkStatus()
            if Date().timeIntervalSince(lastUpdateCheck) > 6 * 3600 { await checkForUpdate(quietly: true) }
        } catch let e as APIError where e.status == 401 {
            guard epoch == sessionEpoch else { return }
            Keychain.set("token", nil); api.token = nil; user = nil; profile = nil; devices = []; avatar = nil; avatarTag = nil; pinRequest = nil; stage = .signIn
            error = "Your sign-in has expired. Please sign in again."
        } catch { if epoch == sessionEpoch { self.error = error.localizedDescription } }
    }

    /// Poll only the local interface here. Optional network diagnostics must never hold a button busy.
    func checkStatus(force: Bool = false) async {
        guard force || (!checkingStatus && !busy) else { return }
        statusEpoch += 1
        let sequence = statusEpoch, epoch = sessionEpoch
        checkingStatus = true; defer { checkingStatus = false }
        guard Paths.helperInstalled else {
            if connected { connected = false; connectedSince = nil }
            if serverReachable != nil { serverReachable = nil }
            return
        }
        let result = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "status"])
        guard sequence == statusEpoch, epoch == sessionEpoch, force || !busy else { return }
        guard result.status == 0 else { serverReachable = nil; error = "Couldn’t check the local VPN connection. " + lastLine(result.output); return }
        let now = result.output.trimmingCharacters(in: .whitespacesAndNewlines) == "up"
        if now != connected {
            connected = now
            connectedSince = now ? Date() : nil
        }
        if now { Task { await checkServer() } }
        else if serverReachable != nil { serverReachable = nil }
    }

    /// Coalesce timer/manual/SSH probes and discard answers from a connection that has since ended.
    func checkServer() async {
        let since = connectedSince
        let host = sshServerAddress
        if let task = serverTask, serverTaskHost == host {
            let result = await task.value
            if connected && connectedSince == since && sshServerAddress == host && serverReachable != (result.status == 0) { serverReachable = result.status == 0 }
            return
        }
        let task = Task { await Shell.run("/usr/bin/nc", ["-z", "-G", "3", "-w", "3", host, "22"]) }
        serverTask = task; serverTaskHost = host
        let result = await task.value
        if serverTaskHost == host { serverTask = nil; serverTaskHost = nil }
        if connected && connectedSince == since && sshServerAddress == host && serverReachable != (result.status == 0) { serverReachable = result.status == 0 }
    }

    /// Fetches this Mac's current VPN configuration and installs it (one password prompt), for
    /// example when the VPN moved between a split and a full tunnel.
    func reconfigure() async {
        guard !busy, let deviceId = Keychain.get("deviceId"), let key = Keychain.get("privateKey") else { return }
        error = nil; busy = true; defer { busy = false }
        do {
            struct Wrapped: Decodable { let connection: Connection }
            let fresh = try await api.send("api/devices/" + deviceId + "/connection", as: Wrapped.self)
            let wasConnected = connected
            if wasConnected {
                let stopped = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "down"])
                guard stopped.status == 0 else { throw APIError(message: "Couldn’t stop the VPN before updating. " + lastLine(stopped.output), status: 0) }
            }
            try await install(config: fresh.connection.config.replacingOccurrences(of: "<this device’s private key>", with: key))
            Keychain.set("configVersion", VPNModel.configVersion)
            needsReconfigure = false
            if wasConnected {
                let started = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "up"])
                if started.status != 0 { error = "The VPN was updated, but couldn’t reconnect. " + lastLine(started.output) }
            }
            await checkStatus(force: true)
        } catch { self.error = error.localizedDescription }
    }

    func checkIP() async {
        ip = try? await API().send("api/ip", as: IPInfo.self)
    }

    // MARK: Setting up this Mac

    /// Registers this Mac with its own key, then installs the helper and configuration (one password prompt).
    func setUp() async {
        guard !busy else { return }
        guard Paths.wireGuardInstalled else { error = "Install the WireGuard tools first."; return }
        if Keychain.get("deviceId") != nil, Keychain.get("privateKey") != nil { await reconfigure(); return }
        error = nil; busy = true; defer { busy = false }
        var createdID: String?
        do {
            let key = Keychain.get("privateKey").flatMap { DeviceKey(base64: $0) } ?? DeviceKey()
            let name = Host.current().localizedName ?? "Mac"
            let created = try await api.send("api/devices", method: "POST", body: ["name": name, "publicKey": key.publicBase64], as: NewDevice.self)
            createdID = created.device.id
            let config = created.connection.config.replacingOccurrences(of: "<this device’s private key>", with: key.privateBase64)
            try await install(config: config)
            Keychain.set("privateKey", key.privateBase64)
            Keychain.set("deviceId", created.device.id)
            Keychain.set("configVersion", VPNModel.configVersion)
            needsReconfigure = false
            deviceName = created.device.name; deviceAddress = created.device.address
            isSetUp = true
        } catch {
            if let id = createdID { _ = try? await api.send("api/devices/" + id, method: "DELETE", as: OKResponse.self) }
            self.error = error.localizedDescription
        }
    }

    private func install(config: String) async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hn-vpn-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: dir) }
        let conf = dir.appendingPathComponent("hn-vpn.conf"), helper = dir.appendingPathComponent("hn-vpn-ctl"), rule = dir.appendingPathComponent("sudoers")
        try MacVPNRoutes.normalise(config).write(to: conf, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: conf.path)
        guard let bundled = Bundle.main.url(forResource: "hn-vpn-ctl", withExtension: nil) else { throw APIError(message: "The app is missing its helper. Download it again.", status: 0) }
        try FileManager.default.copyItem(at: bundled, to: helper)
        // Lets this Mac user start and stop the VPN without a password, through the helper only.
        try "\(NSUserName()) ALL=(root) NOPASSWD: \(Paths.helper)\n".write(to: rule, atomically: true, encoding: .utf8)
        let q = Shell.quote
        let command = [
            "set -e",
            "/usr/sbin/visudo -cf \(q(rule.path)) >/dev/null",
            "mkdir -p /usr/local/libexec/hn-vpn /usr/local/etc/hn-vpn",
            "chown root:wheel /usr/local/libexec/hn-vpn /usr/local/etc/hn-vpn",
            "chmod 755 /usr/local/libexec/hn-vpn; chmod 700 /usr/local/etc/hn-vpn",
            "install -m 755 -o root -g wheel \(q(helper.path)) \(Paths.helper)",
            "install -m 600 -o root -g wheel \(q(conf.path)) \(Paths.config)",
            "install -m 440 -o root -g wheel \(q(rule.path)) \(Paths.sudoers)",
        ].joined(separator: "; ")
        let result = await Shell.runAsAdmin(command, prompt: "HN Network needs to set up this Mac’s VPN connection.")
        if result.status != 0 {
            throw APIError(message: result.output.contains("User canceled") || result.output.contains("-128") ? "Setup was cancelled." : "Setup didn’t finish: " + result.output.trimmingCharacters(in: .whitespacesAndNewlines), status: 0)
        }
    }

    // MARK: Connecting

    func toggle() async {
        if connected { await disconnect() } else { requestConnect() }
    }

    /// Asks for the PIN; the VPN comes on once the server has accepted it.
    func requestConnect(ssh password: String? = nil, serverID: String? = nil) {
        guard !busy, !pinBusy, pinRequest == nil, stage == .ready, isSetUp, !connected || password != nil else { return }
        pinError = nil
        pinRequest = PinRequest(ssh: password, sshServerID: password == nil ? nil : (serverID ?? sshServerID))
    }

    func cancelPin() { pinRequest = nil; pinError = nil; pinAccepted = false }

    /// Checks the six-digit PIN with the server (it counts wrong tries and locks after five), then connects.
    func submitPin(_ pin: String) async {
        guard let request = pinRequest, !pinBusy else { return }
        guard pin.range(of: "^[0-9]{6}$", options: .regularExpression) != nil else { pinError = "Enter your six-digit PIN."; return }
        let epoch = sessionEpoch
        pinError = nil; pinBusy = true; pinAccepted = false
        defer { if epoch == sessionEpoch { pinAccepted = false } }
        do {
            if !preview { _ = try await api.send("api/app/verify-pin", method: "POST", body: ["pin": pin], as: OKResponse.self) }
            guard epoch == sessionEpoch else { return }
            guard pinRequest == request else { return }
            pinAccepted = true
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { try? await Task.sleep(nanoseconds: 180_000_000) }
            guard epoch == sessionEpoch, pinRequest == request else { return }
            pinAccepted = false; pinBusy = false; pinRequest = nil
            await connect()
            if let password = request.ssh, connected { await openSSH(password: password, serverID: request.sshServerID) }
        } catch let e as APIError where e.status == 401 {
            guard epoch == sessionEpoch else { return }
            pinBusy = false; pinRequest = nil
            Keychain.set("token", nil); api.token = nil; stage = .signIn
            error = "Your sign-in has expired. Please sign in again."
        } catch let e as APIError where e.status == 404 {
            guard epoch == sessionEpoch else { return }
            pinBusy = false
            pinError = "The VPN server needs its latest update before it can check PINs. Please try again later."
        } catch {
            guard epoch == sessionEpoch else { return }
            pinBusy = false
            pinError = error.localizedDescription
        }
    }

    /// Only after the PIN has been checked (see submitPin).
    private func connect() async {
        guard !busy else { return }
        statusEpoch += 1
        error = nil; busy = true; connectionPhase = "Connecting"
        defer { busy = false; connectionPhase = nil }
        // Native UI checks must never execute a real helper or alter the CI host's network.
        if preview { connected = true; connectedSince = Date(); return }
        if Paths.helperOutdated {
            busy = false; await updateHelper(); busy = true
            guard !Paths.helperOutdated, error == nil else { return }
        }
        let result = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "up"])
        if result.status != 0 { error = "Couldn’t connect. " + lastLine(result.output); await checkStatus(force: true); return }
        connectionPhase = "Checking internet access"
        var healthy = false
        for _ in 0..<10 {
            let handshake = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "handshake"])
            if let seconds = Double(handshake.output.trimmingCharacters(in: .whitespacesAndNewlines)), Date().timeIntervalSince1970 - seconds < 180 { healthy = true; break }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        if healthy {
            let check = await Shell.run("/usr/bin/curl", ["-4", "--fail", "--silent", "--max-time", "10", "https://vpn.horizon-network.uk/api/ip"])
            healthy = check.status == 0 && ((try? JSONDecoder().decode(IPInfo.self, from: Data(check.output.utf8)))?.viaVpn == true)
        }
        if !healthy {
            let stopped = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "down"])
            await checkStatus(force: true)
            error = stopped.status == 0 ? "The VPN could not pass internet traffic, so it was disconnected to restore your normal connection. Try again." : "The VPN could not pass internet traffic. Use Disconnect to restore your normal connection."
            return
        }
        await checkStatus(force: true)
    }

    /// Used when this Mac stops being approved on vpn.horizon-network.uk.
    func disconnectIfConnected() async {
        await checkStatus()
        if connected { await disconnect() }
    }

    func disconnect() async {
        guard !busy else { return }
        statusEpoch += 1
        error = nil; busy = true; connectionPhase = "Disconnecting"
        defer { busy = false; connectionPhase = nil }
        if preview { connected = false; connectedSince = nil; return }
        let result = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "down"])
        if result.status != 0 { error = "Couldn’t disconnect. " + lastLine(result.output) }
        connectionPhase = "Checking disconnection"
        await checkStatus(force: true)
    }

    func startTraffic() {
        guard !preview, trafficTask == nil else { return }
        trafficTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self = self else { return }
                if self.connected && !self.busy {
                    let session = self.connectedSince
                    let result = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "transfer"])
                    if !Task.isCancelled && self.connected && !self.busy && self.connectedSince == session {
                        self.traffic.accept(result.status == 0 ? result.output : "", at: ProcessInfo.processInfo.systemUptime)
                    }
                } else { self.traffic = SATTraffic() }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
    func stopTraffic() { trafficTask?.cancel(); trafficTask = nil }

    private func lastLine(_ text: String) -> String {
        text.split(separator: "\n").last.map(String.init) ?? ""
    }

    // MARK: Profile

    /// The staff profile picture from Horizon Network Auth, fetched again only when it changes.
    private func loadAvatar(_ user: User?) async {
        guard let user = user else { return }
        guard let tag = user.avatar else { avatar = nil; avatarTag = nil; return }
        if tag == avatarTag, avatar != nil { return }
        let epoch = sessionEpoch
        if let data = await api.data("api/avatar"), let image = NSImage(data: data), epoch == sessionEpoch, self.user?.avatar == tag { avatar = image; avatarTag = tag }
    }

    func loadProfile() async {
        let epoch = sessionEpoch
        guard profileEpoch != epoch else { return }
        profileEpoch = epoch; defer { if profileEpoch == epoch { profileEpoch = nil } }
        do {
            let p = try await api.send("api/profile", as: Profile.self)
            guard epoch == sessionEpoch else { return }
            profile = p; user = p.user; devices = p.devices
            await loadAvatar(p.user)
        } catch let e as APIError where e.status == 401 {
            guard epoch == sessionEpoch else { return }
            Keychain.set("token", nil); api.token = nil; user = nil; profile = nil; devices = []; avatar = nil; avatarTag = nil; pinRequest = nil; stage = .signIn
            error = "Your sign-in has expired. Please sign in again."
        } catch { if epoch == sessionEpoch { self.error = error.localizedDescription } }
    }

    func endSignIn(_ entry: SignInEntry) async {
        do {
            _ = try await api.send("api/sessions/" + entry.id, method: "DELETE", as: OKResponse.self)
            await loadProfile()
        } catch { self.error = error.localizedDescription }
    }

    func show(_ section: Section) {
        self.section = section
        if section == .profile && !preview { Task { await loadProfile() } }
    }

    // MARK: Updates

    /// Updates install in place: no need to download the app again from the website.
    func checkForUpdate(quietly: Bool = false) async {
        guard api.token != nil else { return }
        if !quietly { updateState = .checking }
        lastUpdateCheck = Date()
        do {
            noteRelease(try await api.send("api/mac-app/latest", as: AppRelease.self))
            if !quietly && update == nil { updateState = .upToDate }
        } catch {
            if !quietly { updateState = .failed(error.localizedDescription) }
        }
    }

    private func noteRelease(_ release: AppRelease) {
        update = release.build > AppInfo.build ? release : nil
        if update == nil, case .checking = updateState { updateState = .upToDate }
    }

    func installUpdate() async {
        guard let release = update, updateState != .downloading, updateState != .installing else { return }
        // Updates only install on a Mac approved on vpn.horizon-network.uk.
        guard DeviceGate.shared.allowed else { updateState = .failed("This Mac isn’t approved on vpn.horizon-network.uk, so HN Network can’t be updated here."); return }
        updateState = .downloading
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("hn-vpn-update-" + UUID().uuidString)
        do {
            let zip = try await api.download("api/mac-app")
            defer { try? FileManager.default.removeItem(at: zip) }
            let digest = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
            guard digest == release.sha256 else { throw APIError(message: "The update didn’t download correctly. Please try again.", status: 0) }
            updateState = .installing
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            guard await Shell.run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path]).status == 0,
                  let app = try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }),
                  let bundle = Bundle(url: app), bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
                  Int(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 > AppInfo.build
            else { throw APIError(message: "The update isn’t a newer HN Network app.", status: 0) }
            guard await Shell.run("/usr/bin/codesign", ["--verify", "--deep", app.path]).status == 0 else { throw APIError(message: "The update’s signature didn’t check out, so it wasn’t installed.", status: 0) }
            _ = await Shell.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])
            let installed = try await replaceApp(with: app)
            relaunch(installed)
        } catch {
            try? FileManager.default.removeItem(at: work)
            updateState = .failed(error.localizedDescription)
        }
    }

    /// Swaps this app's bundle for the new one (taking the new one's name, if the app was renamed).
    /// The running copy keeps going until it relaunches. Returns where the new app now is.
    private func replaceApp(with app: URL) async throws -> URL {
        let current = Bundle.main.bundleURL
        let target = current.deletingLastPathComponent().appendingPathComponent(app.lastPathComponent)
        do {
            if target.path == current.path {
                _ = try FileManager.default.replaceItemAt(target, withItemAt: app)
            } else {
                if FileManager.default.fileExists(atPath: target.path) { _ = try FileManager.default.replaceItemAt(target, withItemAt: app) }
                else { try FileManager.default.moveItem(at: app, to: target) }
                try? FileManager.default.removeItem(at: current)
            }
            return target
        } catch {
            // In a folder this Mac user can't change (such as /Applications on a shared Mac): ask once.
            let q = Shell.quote
            let command = "set -e; rm -rf \(q(target.path + ".new")); /usr/bin/ditto \(q(app.path)) \(q(target.path + ".new")); rm -rf \(q(current.path)) \(q(target.path)); mv \(q(target.path + ".new")) \(q(target.path))"
            let result = await Shell.runAsAdmin(command, prompt: "HN Network needs your password to install its update.")
            if result.status != 0 { throw APIError(message: result.output.contains("-128") ? "The update was cancelled." : "The update couldn’t be installed.", status: 0) }
            return target
        }
    }

    private func relaunch(_ app: URL) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while /bin/kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \(Shell.quote(app.path))"]
        try? process.run()
        NSApp.terminate(nil)
    }

    /// After an update that changed the helper, reinstall just the helper (one password prompt).
    func updateHelper() async {
        guard let bundled = Bundle.main.url(forResource: "hn-vpn-ctl", withExtension: nil) else { return }
        busy = true; defer { busy = false }
        let status = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "status"])
        let wasConnected = status.status == 0 && status.output.trimmingCharacters(in: .whitespacesAndNewlines) == "up"
        if wasConnected {
            let stopped = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "down"])
            guard stopped.status == 0 else { error = "Couldn’t stop the old VPN connection before repairing its routes."; return }
        }
        let result = await Shell.runAsAdmin("set -e; install -m 755 -o root -g wheel \(Shell.quote(bundled.path)) \(Paths.helper); \(Paths.helper) repair", prompt: "HN Network needs to repair this Mac’s VPN routes.")
        if result.status != 0 && !result.output.contains("-128") { error = "The update couldn’t finish: " + lastLine(result.output) }
        helperOutdated = Paths.helperOutdated
        if result.status == 0 && wasConnected {
            let started = await Shell.run("/usr/bin/sudo", ["-n", Paths.helper, "up"])
            if started.status != 0 { error = "The routes were repaired, but the VPN could not reconnect. Try Connect again." }
        }
        await checkStatus(force: true)
    }

    // MARK: SSH

    /// Opens an SSH session to the server in Terminal, signed in with the password typed in the app.
    /// The password is handed to ssh once through a private, self-deleting askpass helper; it's never
    /// saved, put on a command line or shown.
    func openSSH(password: String, serverID: String? = nil) async {
        guard let destination = Self.sshServers.first(where: { $0.id == (serverID ?? sshServerID) }) else { error = "Choose a registered HN server."; return }
        let host = destination.host
        guard !sshBusy else { return }
        let user = sshUser.trimmingCharacters(in: .whitespaces)
        guard user.range(of: "^[a-z_][a-z0-9_.-]{0,31}$", options: .regularExpression) != nil else { error = "Enter a valid username."; return }
        guard !password.isEmpty else { error = "Enter your password."; return }
        UserDefaults.standard.set(user, forKey: "sshUser")
        error = nil; sshBusy = true; defer { sshBusy = false }
        // Not connected yet: ask for the PIN, connect, then come back here with the password.
        if !connected { requestConnect(ssh: password, serverID: destination.id); return }
        guard connected else { error = error ?? "Connect to the VPN first."; return }
        // Probe the captured destination; switching the picker must never retarget a pending password.
        var result = await Shell.run("/usr/bin/nc", ["-z", "-G", "3", "-w", "3", host, "22"])
        if result.status != 0 { try? await Task.sleep(nanoseconds: 2_000_000_000); result = await Shell.run("/usr/bin/nc", ["-z", "-G", "3", "-w", "3", host, "22"]) }
        if sshServerAddress == host { serverReachable = result.status == 0 }
        guard connected, result.status == 0 else { error = "The VPN is connected, but " + destination.name + " is not answering. Check the server connection and try again."; return }
        do {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hn-ssh-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let secret = dir.appendingPathComponent("p"), askpass = dir.appendingPathComponent("askpass"), command = dir.appendingPathComponent(destination.name + ".command")
            FileManager.default.createFile(atPath: secret.path, contents: Data(password.utf8), attributes: [.posixPermissions: 0o600])
            let q = Shell.quote
            // Gives the password once, then deletes it.
            try "#!/bin/sh\nif [ -f \(q(secret.path)) ]; then cat \(q(secret.path)); rm -f \(q(secret.path)); else exit 1; fi\n"
                .write(to: askpass, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: askpass.path)
            let script = [
                "#!/bin/bash",
                "rm -f \"$0\"",
                "clear",
                "printf '\\033]0;" + destination.name + "\\007'",
                "echo 'HN Network · connecting to \(user)@\(host) through the VPN…'",
                "SSH_ASKPASS=\(q(askpass.path)) SSH_ASKPASS_REQUIRE=force DISPLAY=hn /usr/bin/ssh -o StrictHostKeyChecking=accept-new -o NumberOfPasswordPrompts=1 -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 \(q(user))@\(host)",
                "status=$?",
                "rm -f \(q(secret.path))",
                "if [ $status -eq 255 ]; then echo; echo 'HN Network couldn’t open the session: the server didn’t answer, or the password wasn’t accepted.'; echo 'Check the VPN is connected in HN Network, then try again.'; echo; read -r -p 'Press Return to close this window.' _; fi",
                "rm -rf \(q(dir.path))",
            ].joined(separator: "\n") + "\n"
            try script.write(to: command, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
            let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            _ = try await NSWorkspace.shared.open([command], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
            // If the session never asks for the password, don't leave it behind.
            Task { try? await Task.sleep(nanoseconds: 60_000_000_000); try? FileManager.default.removeItem(at: secret) }
        } catch { self.error = "Terminal couldn’t be opened: " + error.localizedDescription }
    }

    // MARK: Other

    func installWireGuard() {
        if let brew = Paths.homebrew {
            let script = "tell application \"Terminal\" to activate\ntell application \"Terminal\" to do script \"\(brew) install wireguard-tools\""
            NSAppleScript(source: script)?.executeAndReturnError(nil)
        } else {
            NSWorkspace.shared.open(URL(string: "https://brew.sh")!)
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { self.error = error.localizedDescription }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

import SwiftUI
import AppKit

// Mac-first presentation. Authentication, VPN, SSH and updater state remain in VPNModel.
enum AccessDesign {
    static let ink = Color(hex: 0x252629)
    static let violet = Theme.accent
    static let fill = LinearGradient(colors: [Theme.accent, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let line = Theme.border.opacity(0.65)
}

struct AccessSurface<Content: View>: View {
    var inset: CGFloat = 22
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(AccessDesign.line))
    }
}

struct AccessActionStyle: ButtonStyle {
    var primary = true
    var wide = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Theme.font(12, .bold))
            .foregroundStyle(primary ? Color(hex: 0x252629) : Theme.text)
            .padding(.horizontal, 18).frame(maxWidth: wide ? .infinity : nil, minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 12).fill(primary ? AnyShapeStyle(AccessDesign.fill) : AnyShapeStyle(Theme.surface2)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(primary ? Color.white.opacity(0.16) : Theme.border.opacity(0.6)))
            .shadow(color: primary && enabled ? Theme.purple.opacity(0.18) : .clear, radius: 8, y: 3)
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .modifier(SATHoverFeedback(corner: 12, pressed: configuration.isPressed))
    }
}

/// Pointer feedback is visual only; hit areas and layout never move.
struct SATHoverFeedback: ViewModifier {
    var corner: CGFloat = 18
    var lift: CGFloat = 2
    var pressed = false
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .overlay(RoundedRectangle(cornerRadius: corner).fill(LinearGradient(colors: [.white.opacity(hovering && enabled ? 0.065 : 0), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Theme.accent.opacity(hovering && enabled ? 0.4 : 0), lineWidth: 1).allowsHitTesting(false))
            .shadow(color: Theme.accent.opacity(hovering && enabled ? 0.12 : 0), radius: 12, y: 4)
            .scaleEffect(reduceMotion || !enabled ? 1 : pressed ? 0.98 : hovering ? 1.012 : 1)
            .offset(y: !reduceMotion && hovering && enabled && !pressed ? -lift : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: hovering)
            .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.75), value: pressed)
            .onHover { hovering = $0 && enabled }
            .onChange(of: enabled) { if !$0 { hovering = false } }
    }
}

/// Native material supplies vibrancy; the layered tint gives the glass a soft edge.
struct SATGlassBar: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        Rectangle().fill(reduceTransparency ? AnyShapeStyle(Theme.surface) : AnyShapeStyle(Material.ultraThin))
            .overlay(LinearGradient(colors: [Theme.accent.opacity(0.16), Color.white.opacity(0.045), Theme.accent.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .top) { Color.white.opacity(0.17).frame(height: 0.5) }
            .allowsHitTesting(false)
    }
}

struct AccessToolbar: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        HStack(spacing: 10) {
            AppMark(size: 20)
            Text("HN Network").font(Theme.font(11, .semibold)).foregroundStyle(Theme.muted).lineLimit(1).fixedSize()
            Spacer()
            if model.stage == .ready {
                Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise").frame(width: 28, height: 28) }
                    .buttonStyle(.plain).foregroundStyle(Theme.muted).help("Refresh connection and account")
            }
        }
        .padding(.leading, 86).padding(.trailing, 22).frame(height: 44)
        .overlay { if model.stage == .ready { AccessTopNavigation() } }
        .background(SATGlassBar())
    }
}

/// Navigation lives in the native titlebar; previews use these same controls.
struct AccessTopNavigation: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        HStack(spacing: 5) {
            nav("power", "Connection", .connection)
            nav("desktopcomputer", "Workspace", .workspace)
            nav("externaldrive", "Files", .files)
            nav("terminal", "Terminal", .ssh)
            nav("person.crop.circle", "Profile", .profile)
            nav("slider.horizontal.3", "Settings", .settings)
        }
        .padding(4)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Theme.accent.opacity(0.12), Color.white.opacity(0.035), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(LinearGradient(colors: [Color.white.opacity(0.25), Theme.accent.opacity(0.13), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .shadow(color: Color.black.opacity(0.14), radius: 10, y: 3)
    }
    private func nav(_ icon: String, _ title: String, _ section: VPNModel.Section) -> some View {
        Button { model.show(section) } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12))
                Text(title).font(Theme.font(10, .semibold)).lineLimit(1).fixedSize()
            }.padding(.horizontal, 8).frame(height: 30)
                .foregroundStyle(model.section == section ? Theme.accent : Theme.muted)
                .background(RoundedRectangle(cornerRadius: 8).fill(model.section == section ? Theme.accent.opacity(0.22) : .clear))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(SATHoverFeedback(corner: 8, lift: 1)).help(title).accessibilityLabel(title)
            .accessibilityIdentifier("access-nav-\(section)")
            .background {
                if CommandLine.arguments.contains("--test-window-lifecycle") {
                    SATToolbarHitTarget(identifier: "access-nav-\(section)").accessibilityHidden(true)
                }
            }
            .accessibilityAddTraits(model.section == section ? .isSelected : [])
    }
}

struct AccessSetup: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        HStack(spacing: 26) {
            SATShield(connected: false, working: model.busy).frame(maxWidth: .infinity).frame(height: 340)
            VStack(alignment: .leading, spacing: 22) {
                Text("Make yourself\nat home.").font(Theme.font(26, .bold)).tracking(-0.7)
                Text("Two quick steps to get your Mac connected.").font(Theme.font(12)).foregroundStyle(Theme.muted)
                setupStep("1", "Install WireGuard", model.wireGuardInstalled ? "Installed and ready" : "The tools behind your connection", done: model.wireGuardInstalled)
                if !model.wireGuardInstalled {
                    Button("Install tools") { model.installWireGuard() }.buttonStyle(AccessActionStyle(wide: true))
                }
                setupStep("2", "Register this Mac", "macOS will ask for your Mac password.", done: false)
                Button { Task { await model.setUp() } } label: {
                    HStack { if model.busy { ProgressView().controlSize(.small) }; Text(model.busy ? "Setting up…" : "Set up this Mac"); Spacer(); Image(systemName: "arrow.right") }
                }.buttonStyle(AccessActionStyle(wide: true)).disabled(model.busy || !model.wireGuardInstalled)
            }.frame(width: 280)
        }
    }
    private func setupStep(_ number: String, _ title: String, _ text: String, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Text(done ? "✓" : number).font(Theme.font(11, .bold)).foregroundStyle(done ? Theme.success : Theme.accent)
                .frame(width: 26, height: 26).background(Circle().fill(Theme.accentSoft))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(12, .bold)); Text(text).font(Theme.font(10)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AccessSSH: View {
    @EnvironmentObject var model: VPNModel
    @State private var password = ""
    @FocusState private var focused: Field?
    private enum Field: Hashable { case username, password }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Server terminal").font(Theme.font(23, .bold)).tracking(-0.6)
                    Text("Your server. One secure session away.").font(Theme.font(12)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Label(model.connected ? (model.serverReachable == true ? "Server available" : model.serverReachable == false ? "Server not responding" : "Checking server…") : "VPN required", systemImage: "circle.fill")
                    .font(Theme.font(10, .semibold)).foregroundStyle(model.connected && model.serverReachable == true ? Theme.success : Theme.muted)
            }
            HStack(alignment: .top, spacing: 26) {
                terminal.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 18) {
                    Text("Open a session").font(Theme.font(19, .bold)).tracking(-0.4)
                    Text("Sign in with your server credentials.").font(Theme.font(11)).foregroundStyle(Theme.muted)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Server").font(Theme.font(11, .semibold)).foregroundStyle(Theme.muted)
                        Picker("Server", selection: $model.sshServerID) {
                            ForEach(VPNModel.sshServers) { server in Text(server.name).tag(server.id) }
                        }.labelsHidden().pickerStyle(.menu).frame(maxWidth: .infinity, alignment: .leading)
                            .disabled(model.sshBusy || model.busy || model.pinRequest != nil)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Username").font(Theme.font(11, .semibold)).foregroundStyle(Theme.muted)
                        TextField("root", text: $model.sshUser).textFieldStyle(.plain).disableAutocorrection(true)
                            .focused($focused, equals: .username).onSubmit { focused = .password }
                            .modifier(AccessField(active: focused == .username))
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Server password").font(Theme.font(11, .semibold)).foregroundStyle(Theme.muted)
                        SecureField("Enter password", text: $password).textFieldStyle(.plain)
                            .focused($focused, equals: .password).onSubmit(open)
                            .modifier(AccessField(active: focused == .password))
                    }
                    Button(action: open) {
                        HStack(spacing: 8) { if model.sshBusy { ProgressView().controlSize(.small).tint(.white) }; Text(model.sshBusy ? "Opening…" : "Launch Terminal"); Spacer(); Image(systemName: "arrow.up.right") }
                    }.buttonStyle(AccessActionStyle(wide: true)).keyboardShortcut(.defaultAction)
                        .disabled(password.isEmpty || model.sshBusy || model.busy || !model.isSetUp)
                    if !model.isSetUp {
                        Button("Set up this Mac first") { model.show(.connection) }.buttonStyle(.plain).foregroundStyle(Theme.accent)
                    } else {
                        Text(model.connected ? "Opens a separate macOS Terminal window." : "Your Horizon Network PIN will be requested before the VPN connects.")
                            .font(Theme.font(10)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(width: 272).padding(.top, 4)
            }
            HStack(spacing: 20) {
                Label("Password used once", systemImage: "key.slash")
                Label("Server key remembered", systemImage: "checkmark.shield")
                Spacer()
                Text("SSH · \(model.sshServerAddress)").font(.system(size: 10, design: .monospaced))
            }.font(Theme.font(10)).foregroundStyle(Theme.muted).padding(.top, 4)
        }.onAppear { focused = .password }.onChange(of: model.sshServerID) { _ in password = "" }.onDisappear { password = "" }
    }
    private var terminal: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                ForEach([0xFF6B69, 0xEAC65A, 0x6FC78B], id: \.self) { c in Circle().fill(Color(hex: UInt32(c)).opacity(0.7)).frame(width: 7, height: 7) }
                Spacer(); Text("HN GROUP / SECURE SHELL").font(Theme.font(7, .bold)).tracking(1.2).foregroundStyle(.white.opacity(0.4))
            }.padding(18)
            Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "terminal").font(.system(size: 31, weight: .ultraLight)).foregroundStyle(Color(hex: 0xC2A4F9)).padding(.top, 12)
                Text("A direct line\nto your server.").font(Theme.font(25, .semibold)).tracking(-0.7).foregroundStyle(.white.opacity(0.95))
                Text("PRIVATE NETWORK · UNITED KINGDOM").font(Theme.font(7, .bold)).tracking(1.4).foregroundStyle(.white.opacity(0.35))
                HStack(spacing: 5) {
                    Text("›").foregroundStyle(Color(hex: 0x8EDAC0))
                    Text("ssh").foregroundStyle(.white.opacity(0.6))
                    Text("\(model.sshUser.isEmpty ? "root" : String(model.sshUser.prefix(24)))@\(model.sshServerAddress)").foregroundStyle(Color(hex: 0xCCB3FB)).lineLimit(1).minimumScaleFactor(0.7)
                }.font(.system(size: 11, weight: .medium, design: .monospaced)).padding(.top, 6)
                Spacer(minLength: 0)
            }.padding(.horizontal, 24).padding(.bottom, 24)
        }.frame(height: 323)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.1)))
    }
    private func open() {
        guard !password.isEmpty && !model.sshBusy && !model.busy && model.isSetUp else { return }
        let value = password; password = ""
        Task { await model.openSSH(password: value) }
    }
}

struct AccessField: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content.font(Theme.font(12)).padding(.horizontal, 13).frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(active ? Theme.accent.opacity(0.85) : Theme.border))
    }
}

struct AccessProfile: View {
    enum Panel: String, CaseIterable { case devices = "Devices", sessions = "Sign-ins", activity = "Activity" }
    @EnvironmentObject var model: VPNModel
    @State private var panel: Panel
    init(initialPanel: Panel = .devices) { _panel = State(initialValue: initialPanel) }
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 16) {
                AvatarView(image: model.avatar, name: model.user?.displayName ?? "", size: 60)
                    .overlay(Circle().strokeBorder(Theme.border))
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.user?.displayName ?? "Your account").font(Theme.font(24, .bold)).tracking(-0.6)
                    Text(model.user?.email ?? "").font(Theme.font(12)).foregroundStyle(Theme.muted).lineLimit(1).truncationMode(.middle)
                    Text(model.user?.admin == true ? "VPN administrator" : "Horizon Network staff").font(Theme.font(9, .semibold)).foregroundStyle(Theme.accent)
                }
                Spacer()
                Button { NSWorkspace.shared.open(URL(string: "https://new.auth.horizon-network.uk/account/")!) } label: { Label("HN Account", systemImage: "arrow.up.right") }
                    .buttonStyle(AccessActionStyle(primary: false))
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 22) {
                    ForEach(Panel.allCases, id: \.self) { item in
                        Button { panel = item } label: {
                            Text(item.rawValue).font(Theme.font(12, .semibold)).foregroundStyle(panel == item ? Theme.accent : Theme.muted)
                                .padding(.horizontal, 5).padding(.vertical, 16).contentShape(Rectangle()).overlay(alignment: .bottom) { Capsule().fill(panel == item ? Theme.accent : .clear).frame(height: 2) }
                        }.buttonStyle(.plain).accessibilityAddTraits(panel == item ? .isSelected : [])
                    }
                    Spacer()
                    if let profile = model.profile {
                        Text("\(profile.devices.count) / \(profile.limit) devices").font(Theme.font(10)).foregroundStyle(Theme.muted)
                    }
                }.padding(.horizontal, 22)
                Rectangle().fill(AccessDesign.line).frame(height: 1)
                VStack(alignment: .leading, spacing: 0) {
                    if let profile = model.profile {
                        switch panel {
                        case .devices:
                            if profile.devices.isEmpty { empty("No devices registered yet.") }
                            ForEach(profile.devices) { device in
                                HStack(spacing: 14) {
                                    rowIcon(device.name.range(of: "mac|book|laptop", options: [.regularExpression, .caseInsensitive]) != nil ? "laptopcomputer" : "iphone")
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(device.name).font(Theme.font(12, .bold))
                                        Text(device.address).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    Text(device.connected == true ? "Connected" : When.ago(device.lastHandshake)).font(Theme.font(10, .medium)).foregroundStyle(device.connected == true ? Theme.success : Theme.muted)
                                }.padding(.vertical, 17)
                                Rectangle().fill(AccessDesign.line).frame(height: 1)
                            }
                            Button { NSWorkspace.shared.open(API.base) } label: { Label("Manage devices on the web", systemImage: "arrow.up.right") }
                                .buttonStyle(.plain).foregroundStyle(Theme.accent).font(Theme.font(11, .semibold)).padding(.top, 20)
                        case .sessions:
                            if profile.sessions.isEmpty { empty("No active sign-ins.") }
                            ForEach(profile.sessions) { session in
                                HStack(spacing: 14) {
                                    rowIcon(session.kind == "app" ? "laptopcomputer" : "globe")
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(session.kind == "app" ? "HN Network" : "VPN website").font(Theme.font(12, .bold))
                                        Text("Last used \(When.short(session.lastUsedAt))").font(Theme.font(10)).foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    if session.current { Text("This Mac").font(Theme.font(10, .semibold)).foregroundStyle(Theme.success) }
                                    else { Button("Sign out") { Task { await model.endSignIn(session) } }.buttonStyle(AccessActionStyle(primary: false)) }
                                }.padding(.vertical, 17)
                                Rectangle().fill(AccessDesign.line).frame(height: 1)
                            }
                        case .activity:
                            if profile.activity.isEmpty { empty("No recent activity.") }
                            ForEach(Array(profile.activity.enumerated()), id: \.offset) { _, event in
                                HStack(spacing: 14) {
                                    rowIcon("clock.arrow.circlepath")
                                    Text(activityLabel(event.action)).font(Theme.font(12, .medium))
                                    Spacer()
                                    Text(When.short(event.at)).font(Theme.font(10)).foregroundStyle(Theme.muted)
                                }.padding(.vertical, 15)
                                Rectangle().fill(AccessDesign.line).frame(height: 1)
                            }
                        }
                    } else {
                        ProgressView().controlSize(.small).padding(30)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 22).frame(minHeight: 245, alignment: .topLeading)
            }.background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(AccessDesign.line))
            Text("Your name and photo are managed through your HN account.").font(Theme.font(10)).foregroundStyle(Theme.muted)
        }
    }
    private func rowIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 17)).foregroundStyle(Theme.accent).frame(width: 38, height: 38)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface2))
    }
    private func empty(_ text: String) -> some View { Text(text).font(Theme.font(12)).foregroundStyle(Theme.muted).padding(.vertical, 30) }
    private func activityLabel(_ action: String) -> String {
        ["sign-in.web": "Signed in to the VPN website", "sign-in.app": "Signed in to Secure Access", "sign-out.other": "Ended another sign-in", "device.add": "Registered a device", "device.remove": "Removed a device", "mac-app.publish": "Published an app update"][action] ?? action
    }
}

struct AccessSettings: View {
    @EnvironmentObject var model: VPNModel
    private func connectionDetail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.font(10)).foregroundStyle(Theme.muted)
            Text(value).font(Theme.font(12, .medium)).textSelection(.enabled)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Make it yours.").font(Theme.font(23, .bold)).tracking(-0.6)
                Text("A few preferences. Everything in one place.").font(Theme.font(12)).foregroundStyle(Theme.muted)
            }
            VStack(alignment: .leading, spacing: 16) {
                Text("Connection details").font(Theme.font(15, .semibold))
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 14) {
                        connectionDetail("This Mac", model.deviceName ?? "Registered device")
                        connectionDetail("Private address", model.deviceAddress ?? "—")
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 14) {
                        connectionDetail("Network access", model.connected ? (model.serverReachable == true ? "Reachable" : model.serverReachable == false ? "Unreachable" : "Checking…") : "Disconnected")
                        connectionDetail("Connection", "WireGuard · HN Group")
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(22).background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(AccessDesign.line))
            VStack(spacing: 0) {
                HStack(spacing: 15) {
                    AppMark(size: 44)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("HN Network").font(Theme.font(13, .bold))
                        Text(AppInfo.label).font(Theme.font(11)).foregroundStyle(Theme.muted)
                        updateText.font(Theme.font(10)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 14)
                    if model.update != nil {
                        Button("Install update") { Task { await model.installUpdate() } }.buttonStyle(AccessActionStyle())
                            .disabled(model.updateState == .downloading || model.updateState == .installing)
                    } else {
                        Button("Check for updates") { Task { await model.checkForUpdate() } }.buttonStyle(AccessActionStyle(primary: false))
                            .disabled(model.updateState == .checking)
                    }
                }.padding(22)
                separator
                settingsRow("power", "Launch at login", "Keep Secure Access ready in your menu bar.") {
                    Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                        .labelsHidden().toggleStyle(.switch).tint(Theme.purple)
                }
                separator
                settingsRow("menubar.rectangle", "Keep the connection running", "Closing the window hides the Dock icon. The VPN stays on.") {
                    Text("Always on").font(Theme.font(10, .semibold)).foregroundStyle(Theme.muted)
                }
                separator
                settingsRow("person.crop.circle", "Your account & devices", "Manage access to your HN network.") {
                    Button { NSWorkspace.shared.open(API.base) } label: { Image(systemName: "arrow.up.right").frame(width: 36, height: 36).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Theme.accent).help("Manage account and devices on the web")
                }
            }.background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(AccessDesign.line))
            HStack {
                Text("Signing out disconnects and unregisters this Mac.").font(Theme.font(10)).foregroundStyle(Theme.muted)
                Spacer()
                Button("Sign out") { Task { await model.signOut() } }.buttonStyle(.plain).foregroundStyle(Theme.danger).font(Theme.font(11, .semibold))
            }.padding(.horizontal, 4)
        }
    }
    private var separator: some View { Rectangle().fill(AccessDesign.line).frame(height: 1).padding(.horizontal, 22) }
    private func settingsRow<T: View>(_ icon: String, _ title: String, _ text: String, @ViewBuilder action: () -> T) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Theme.accent).frame(width: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(Theme.font(12, .semibold))
                Text(text).font(Theme.font(10)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            action()
        }.padding(.horizontal, 22).padding(.vertical, 20)
    }
    @ViewBuilder private var updateText: some View {
        switch model.updateState {
        case .checking: Text("Checking for updates…").foregroundStyle(Theme.muted)
        case .upToDate: Text("You’re up to date").foregroundStyle(Theme.success)
        case .downloading: Text("Downloading update…").foregroundStyle(Theme.accent)
        case .installing: Text("Installing — the app will reopen").foregroundStyle(Theme.accent)
        case .failed(let message): Text(message).foregroundStyle(Theme.danger)
        case .idle:
            if let release = model.update { Text("Version \(release.version) is ready").foregroundStyle(Theme.accent) }
        }
    }
}

struct AccessWelcome: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        VStack(spacing: 0) {
            if model.preview { AccessToolbar() }
            HStack(spacing: 48) {
                VStack(spacing: 26) {
                    HNWordmark(height: 30)
                    SATShield(connected: false, working: model.stage == .waiting)
                    Text("HN Network").font(Theme.font(20, .semibold)).tracking(-0.5)
                    Text("Your connection to HN Group").font(Theme.font(12)).foregroundStyle(Theme.muted)
                }.frame(maxWidth: .infinity).frame(height: 370)
                VStack(alignment: .leading, spacing: 20) {
                    Text(model.stage == .waiting ? "See you in\na moment." : "Your network,\nwithin reach.")
                        .font(Theme.font(31, .bold)).tracking(-1)
                    Text(model.stage == .waiting ? "Finish signing in with Horizon Network Auth in your browser, then return here." : "One place for your private connection and Horizon Network server access.")
                        .font(Theme.font(13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true).lineSpacing(2)
                    if model.stage == .waiting {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Waiting for your browser…").font(Theme.font(11)).foregroundStyle(Theme.muted) }
                        Button("Reopen sign-in page") { model.signIn() }.buttonStyle(AccessActionStyle(wide: true))
                        Button("Cancel") { model.cancelSignIn() }.buttonStyle(.plain).font(Theme.font(11)).foregroundStyle(Theme.muted)
                    } else {
                        VStack(alignment: .leading, spacing: 11) {
                            Label("WireGuard connection", systemImage: "lock.shield")
                            Label("Server terminal access", systemImage: "terminal")
                        }.font(Theme.font(11, .medium)).foregroundStyle(Theme.muted).padding(.vertical, 6)
                        Button { model.signIn() } label: { HStack { Text("Sign in with Horizon Network Auth"); Spacer(); Image(systemName: "arrow.up.right") } }
                            .buttonStyle(AccessActionStyle(wide: true)).keyboardShortcut(.defaultAction)
                    }
                    if let error = model.error { Text(error).font(Theme.font(11)).foregroundStyle(Theme.danger) }
                    Text(AppInfo.label).font(Theme.font(9)).foregroundStyle(Theme.muted.opacity(0.7))
                }.frame(width: 300)
            }.padding(42).frame(maxWidth: 1020).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Non-interactive geometry probes exist only in the isolated native regression process.
@MainActor
enum SATToolbarHitTargets {
    final class WeakView { weak var view: NSView?; init(_ view: NSView) { self.view = view } }
    static var views: [String: WeakView] = [:]
}
struct SATToolbarHitTarget: NSViewRepresentable {
    let identifier: String
    func makeNSView(context: Context) -> HitView {
        let view = HitView(); SATToolbarHitTargets.views[identifier] = SATToolbarHitTargets.WeakView(view); return view
    }
    func updateNSView(_ view: HitView, context: Context) { SATToolbarHitTargets.views[identifier] = SATToolbarHitTargets.WeakView(view) }
    final class HitView: NSView { override func hitTest(_ point: NSPoint) -> NSView? { nil } }
}

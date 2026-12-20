import AppKit
import Foundation
import SwiftUI

struct RemoteWorkspaceView: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 7) {
                Text("YOUR REMOTE DESKTOP").font(Theme.font(10, .bold)).foregroundStyle(Theme.accent)
                Text("Horizon Workspace").font(Theme.font(30, .bold))
                Text("Your Windows desktop, through Horizon Network.").foregroundStyle(Theme.muted)
            }
            AccessSurface {
                HStack(spacing: 18) {
                    Image(systemName: "desktopcomputer").font(.system(size: 30)).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your Windows desktop").font(Theme.font(19, .bold))
                        Text("Sign in with your Windows work account. The username and password fields start empty.")
                            .font(Theme.font(12)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button("Open Remote Desktop") { model.openWorkspace() }
                        .buttonStyle(AccessActionStyle())
                }
            }
        }
    }
}

struct NetworkFilesView: View {
    @EnvironmentObject var model: VPNModel
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 7) {
                Text("PRIVATE STORAGE").font(Theme.font(10, .bold)).foregroundStyle(Theme.accent)
                Text("Files & storage").font(Theme.font(30, .bold))
                Text(model.connected ? "Your shares are available through the private Network." : "Connect through your home network, or turn on the VPN when away.")
                    .font(Theme.font(12)).foregroundStyle(Theme.muted)
            }
            ForEach(["Vault", "Clayton"], id: \.self) { share in
                AccessSurface {
                    HStack(spacing: 18) {
                        Image(systemName: "externaldrive.connected.to.line.below").font(.system(size: 28)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(share).font(Theme.font(19, .bold))
                            Text("smb://\(model.storageHost)/\(share)").font(Theme.font(11)).foregroundStyle(Theme.muted).textSelection(.enabled)
                        }
                        Spacer()
                        Button("Open in Finder") { model.openShare(share) }.buttonStyle(AccessActionStyle())
                    }
                }
            }
            Button("Open TrueNAS") { model.openNAS() }.buttonStyle(AccessActionStyle(primary: false)).disabled(!model.connected)
        }
    }
}

extension VPNModel {
    var storageHost: String { connected ? "10.231.74.2" : "192.168.1.101" }
    func openShare(_ name: String) {
        guard ["Vault", "Clayton"].contains(name), let url = URL(string: "smb://\(storageHost)/\(name)") else { return }
        if !NSWorkspace.shared.open(url) { error = "Finder couldn’t open this share. Check your connection and try again." }
    }
    func openNAS() {
        guard connected, let url = URL(string: "https://10.231.74.2:8443") else { return }
        NSWorkspace.shared.open(url)
    }
    func openWorkspace() {
        guard let source = Bundle.main.url(forResource: "Horizon-Workspace", withExtension: "rdp") else {
            error = "The Workspace shortcut is missing from this app. Reinstall the latest update."; return
        }
        let ids = ["com.microsoft.rdc.macos", "com.microsoft.rdc.mac", "com.microsoft.windowsapp"]
        guard let application = ids.compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }).first else {
            error = "Install Microsoft Windows App for Mac to open Horizon Workspace."; return
        }
        Task {
            do {
                _ = try await NSWorkspace.shared.open([source], withApplicationAt: application, configuration: NSWorkspace.OpenConfiguration())
            } catch { self.error = "Remote Desktop couldn’t be opened. Try again." }
        }
    }
}

import SwiftUI
import AppKit

/// Counter-only samples: keys and peer identities never reach the presentation.
struct SATTraffic {
    var down: [Double] = []
    var up: [Double] = []
    private var previous: (Double, Double, TimeInterval)?
    mutating func accept(_ text: String, at now: TimeInterval) {
        let values = text.split(whereSeparator: { $0.isWhitespace }).compactMap { Double($0) }
        guard values.count == 2, values.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            previous = nil; down = []; up = []; return
        }
        defer { previous = (values[0], values[1], now) }
        guard let old = previous, now > old.2, values[0] >= old.0, values[1] >= old.1 else {
            down = []; up = []; return
        }
        down = Array((down + [(values[0] - old.0) / (now - old.2)]).suffix(60))
        up = Array((up + [(values[1] - old.1) / (now - old.2)]).suffix(60))
    }
}

struct AccessConnection: View {
    @EnvironmentObject var model: VPNModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    private var transitioning: Bool { model.connectionPhase != nil }
    var body: some View {
        Group {
            if !model.isSetUp || !model.wireGuardInstalled { AccessSetup() }
            else {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("SECURE ACCESS TERMINAL").font(Theme.font(10, .semibold)).tracking(1.5).foregroundStyle(Theme.accent)
                        Text("Your private connection").font(Theme.font(27, .bold)).tracking(-0.7)
                    }
                    HStack(alignment: .top, spacing: 18) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 14) {
                                SATShield(connected: model.connected, working: transitioning)
                                    .scaleEffect(0.60).frame(width: 88, height: 88)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(model.connectionPhase ?? (model.connected ? "Connected" : "Disconnected"))
                                        .font(Theme.font(28, .bold)).tracking(-0.8)
                                        .accessibilityIdentifier("connection-state")
                                    Text("United Kingdom · HN Group").font(Theme.font(12)).foregroundStyle(Theme.muted)
                                }
                            }
                            Text(model.connected ? "Your Mac is connected to HN Group’s private network." : "Connect securely using your six-digit PIN.")
                                .font(Theme.font(12)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: 10) {
                                Button { Task { await model.toggle() } } label: {
                                    Label(transitioning ? (model.connected ? "Disconnecting…" : "Connecting…") : (model.connected ? "Disconnect" : "Connect"), systemImage: "power")
                                        .frame(maxWidth: .infinity, minHeight: 12)
                                }.buttonStyle(AccessActionStyle(primary: !model.connected, wide: true))
                                if model.connected {
                                    Button {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString("ssh \(model.sshUser)@\(VPNModel.serverAddress)", forType: .string)
                                        copied = true
                                    } label: {
                                        Label(copied ? "Copied" : "Copy SSH", systemImage: "doc.on.doc")
                                    }.buttonStyle(AccessActionStyle(primary: false, wide: true))
                                }
                            }.disabled(model.busy || model.sshBusy || model.pinRequest != nil || transitioning)
                            ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                                .opacity(transitioning ? 1 : 0).accessibilityHidden(!transitioning).frame(height: 12)
                        }.padding(22).frame(maxWidth: .infinity, minHeight: 270, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.border))
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Connection details").font(Theme.font(15, .semibold))
                            detail("This Mac", model.deviceName ?? "Registered device")
                            detail("Private address", model.deviceAddress ?? "—")
                            detail("Network access", model.connected ? (model.serverReachable == true ? "Reachable" : model.serverReachable == false ? "Unreachable" : "Checking…") : "Disconnected")
                            detail("Connection", "WireGuard · HN Group")
                        }.padding(22).frame(maxWidth: .infinity, minHeight: 270, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.border))
                    }
                    HStack(spacing: 14) {
                        SATTrafficCard(title: "Down", icon: "arrow.down", samples: model.connected ? model.traffic.down : [])
                        SATTrafficCard(title: "Up", icon: "arrow.up", samples: model.connected ? model.traffic.up : [])
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Session", systemImage: "clock").foregroundStyle(Theme.muted).font(Theme.font(11))
                            if model.connected, let since = model.connectedSince {
                                TimelineView(.periodic(from: .now, by: 1)) { context in
                                    Text(Self.elapsed(context.date.timeIntervalSince(since))).font(Theme.font(22, .medium)).monospacedDigit()
                                }
                            } else { Text("—").font(Theme.font(22)) }
                            Spacer(minLength: 0)
                        }.padding(16).frame(maxWidth: .infinity, minHeight: 104, maxHeight: 104, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
                    }
                    Text(model.user?.email ?? "").font(Theme.font(11)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }.frame(maxWidth: 1080).frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.connected)
            }
        }.onAppear { model.startTraffic() }.onDisappear { model.stopTraffic() }
            .onChange(of: model.connected) { _ in copied = false }
    }
    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.font(10)).foregroundStyle(Theme.muted)
            Text(value).font(Theme.font(12, .medium)).textSelection(.enabled)
        }
    }
    private static func elapsed(_ time: TimeInterval) -> String {
        let seconds = max(0, Int(time))
        return seconds < 3600 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

/// Direct manipulation with a native damped spring return.
struct SATShield: View {
    var connected: Bool
    var working: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset = CGSize.zero
    @State private var hovering = false
    @State private var spinning = false
    private var colour: Color { connected && !working ? Theme.success : Theme.accent }
    var body: some View {
        ZStack {
            Circle().stroke(colour.opacity(0.13), lineWidth: 2).frame(width: 136, height: 136)
            Circle().fill(Theme.surface).frame(width: 106, height: 106)
                .overlay(Circle().stroke(colour.opacity(connected ? 0.95 : 0.45), lineWidth: 3))
            if working {
                Circle().trim(from: 0.05, to: 0.30).stroke(colour, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 136, height: 136).rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 1.4).repeatForever(autoreverses: false), value: spinning)
                    .onAppear { spinning = true }.onDisappear { spinning = false }
            }
            Image(systemName: connected && !working ? "checkmark.shield" : "shield")
                .font(.system(size: 38, weight: .light)).foregroundStyle(colour)
        }.frame(width: 146, height: 146)
            .shadow(color: colour.opacity(hovering ? 0.12 : 0.04), radius: hovering ? 25 : 12)
            .scaleEffect(hovering && !reduceMotion ? 1.035 : 1)
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(offset.width) * 0.16))
            .offset(reduceMotion ? .zero : offset)
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.6), value: hovering)
            .gesture(DragGesture(minimumDistance: 2).onChanged { value in
                guard !reduceMotion else { return }
                offset = CGSize(width: max(-48, min(48, value.translation.width * 0.45)), height: max(-40, min(40, value.translation.height * 0.45)))
            }.onEnded { _ in
                withAnimation(reduceMotion ? nil : .interpolatingSpring(stiffness: 200, damping: 11)) { offset = .zero }
            })
            .onChange(of: reduceMotion) { _ in offset = .zero }
            .accessibilityLabel(working ? "Updating connection" : connected ? "VPN connected" : "VPN disconnected")
            .help("Drag and release")
    }
}

struct SATTrafficCard: View {
    var title: String
    var icon: String
    var samples: [Double]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).foregroundStyle(Theme.muted).font(Theme.font(11))
            Text(rate).font(Theme.font(22, .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            SATTrafficLine(samples: samples)
                .stroke(Theme.success, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                .frame(height: 22).accessibilityHidden(true)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 104, maxHeight: 104, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
    }
    private var rate: String {
        guard let value = samples.last else { return "—" }
        return value >= 1048576 ? String(format: "%.1f MB/s", value / 1048576) : value >= 1024 ? String(format: "%.1f KB/s", value / 1024) : String(format: "%.0f B/s", value)
    }
}

/// A vector path also works when the host has no Metal device (remote Macs and CI).
struct SATTrafficLine: Shape {
    var samples: [Double]
    func path(in rect: CGRect) -> Path {
        var line = Path()
        guard samples.count > 1 else { return line }
        let maximum = max(1024, samples.max() ?? 0)
        for (index, sample) in samples.enumerated() {
            let point = CGPoint(x: rect.minX + rect.width * Double(index) / Double(samples.count - 1), y: rect.minY + rect.height * (1 - sample / maximum))
            if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
        }
        return line
    }
}

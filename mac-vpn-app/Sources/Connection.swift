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
                VStack(spacing: 14) {
                    SATShield(connected: model.connected, working: transitioning)
                        .frame(height: transitioning ? 124 : 138)
                    VStack(spacing: 10) {
                        Text(model.connectionPhase ?? (model.connected ? "Protected" : "Not protected"))
                            .font(Theme.font(transitioning ? 31 : 36, .bold)).tracking(-1.5)
                            .foregroundStyle(model.connected || transitioning ? Theme.text : Theme.muted)
                            .accessibilityIdentifier("connection-state")
                        if transitioning {
                            ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                                .frame(maxWidth: 340).padding(.vertical, 15)
                            Text(model.connectionPhase?.hasPrefix("Checking") == true ? "Confirming the VPN interface state" : model.connected ? "Closing your secure connection" : "Starting your secure connection")
                                .font(Theme.font(12)).foregroundStyle(Theme.muted)
                        } else {
                            Label("United Kingdom · HN Group", systemImage: "server.rack")
                                .font(Theme.font(12, .medium)).padding(.horizontal, 18).padding(.vertical, 8)
                                .background(Capsule().fill(Theme.surface)).overlay(Capsule().stroke(Theme.border))
                        }
                    }
                    if !transitioning {
                        HStack(spacing: 12) {
                            Button { Task { await model.toggle() } } label: {
                                Label(model.connected ? "Disconnect" : "Connect", systemImage: "power").frame(maxWidth: .infinity, minHeight: 12)
                            }.buttonStyle(AccessActionStyle(primary: !model.connected, wide: true))
                                .disabled(model.busy || model.sshBusy || model.pinRequest != nil)
                            Button {
                                if model.connected {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString("ssh \(model.sshUser)@\(VPNModel.serverAddress)", forType: .string)
                                    copied = true
                                } else { model.requestConnect() }
                            } label: {
                                Label(model.connected ? (copied ? "Copied" : "Copy SSH") : "Quick connect", systemImage: model.connected ? "doc.on.doc" : "bolt")
                                    .frame(maxWidth: .infinity, minHeight: 12)
                            }.buttonStyle(AccessActionStyle(primary: false, wide: true))
                                .disabled(model.busy || model.sshBusy || model.pinRequest != nil)
                        }.frame(maxWidth: 530)
                        if model.connected {
                            HStack(spacing: 12) {
                                SATTrafficCard(title: "Down", icon: "arrow.down", samples: model.traffic.down)
                                SATTrafficCard(title: "Up", icon: "arrow.up", samples: model.traffic.up)
                                VStack(alignment: .leading, spacing: 12) {
                                    Label("Connected", systemImage: "clock").foregroundStyle(Theme.muted)
                                    if let since = model.connectedSince {
                                        TimelineView(.periodic(from: .now, by: 1)) { context in
                                            Text(Self.elapsed(context.date.timeIntervalSince(since))).font(Theme.font(23, .medium)).monospacedDigit()
                                        }
                                    } else { Text("—").font(Theme.font(23)) }
                                    Spacer(minLength: 0)
                                    Text("WireGuard").foregroundStyle(Theme.muted).font(Theme.font(10))
                                }.font(Theme.font(11)).padding(16).frame(maxWidth: .infinity, minHeight: 104, maxHeight: 104, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
                            }.frame(maxWidth: 530).transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                        VStack(spacing: 7) {
                            Text(model.connected ? "Your Mac is connected to HN Group’s private network." : "Your private network, one connection away.")
                            Text("Signed in as \(model.user?.displayName ?? "HN Group staff")").foregroundStyle(Theme.muted)
                        }.font(Theme.font(11)).multilineTextAlignment(.center).padding(.top, 7)
                    }
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.73), value: transitioning)
                    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.73), value: model.connected)
            }
        }.onAppear { model.startTraffic() }.onDisappear { model.stopTraffic() }
            .onChange(of: model.connected) { _ in copied = false }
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
            Canvas { context, size in
                guard samples.count > 1 else { return }
                let maximum = max(1024, samples.max() ?? 0)
                var path = Path()
                for (index, sample) in samples.enumerated() {
                    let point = CGPoint(x: size.width * Double(index) / Double(max(1, samples.count - 1)), y: size.height * (1 - sample / maximum))
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                context.stroke(path, with: .color(Theme.success), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }.frame(height: 22).accessibilityHidden(true)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 104, maxHeight: 104, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
    }
    private var rate: String {
        guard let value = samples.last else { return "—" }
        return value >= 1048576 ? String(format: "%.1f MB/s", value / 1048576) : value >= 1024 ? String(format: "%.1f KB/s", value / 1024) : String(format: "%.0f B/s", value)
    }
}

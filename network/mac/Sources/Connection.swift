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
            else if transitioning {
                SATConnectionTransition(phase: model.connectionPhase ?? "Connecting")
            } else {
                VStack(spacing: 16) {
                    SATShield(connected: model.connected, working: transitioning)
                        .scaleEffect(0.72).frame(width: 112, height: 112)
                    Text(model.connectionPhase ?? (model.connected ? "Connected" : "Disconnected"))
                        .font(Theme.font(30, .bold)).tracking(-0.8)
                        .accessibilityIdentifier("connection-state")
                    Text("United Kingdom · Horizon Network").font(Theme.font(12)).foregroundStyle(Theme.muted)
                    Text(model.connected ? "Your Mac is connected to HN Group’s private network." : "Connect securely using your six-digit PIN.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button { Task { await model.toggle() } } label: {
                            Label(transitioning ? (model.connected ? "Disconnecting…" : "Connecting…") : (model.connected ? "Disconnect" : "Connect"), systemImage: "power")
                                .frame(maxWidth: .infinity, minHeight: 12)
                        }.buttonStyle(AccessActionStyle(primary: !model.connected, wide: true))
                        Group {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("ssh \(model.sshUser)@\(model.sshServerAddress)", forType: .string)
                                copied = true
                            } label: { Label(copied ? "Copied" : "Copy SSH", systemImage: "doc.on.doc") }
                                .buttonStyle(AccessActionStyle(primary: false, wide: true))
                        }
                    }.frame(maxWidth: 400).disabled(model.busy || model.sshBusy || model.pinRequest != nil || transitioning)
                    ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                        .opacity(transitioning ? 1 : 0).accessibilityHidden(!transitioning).frame(maxWidth: 300).frame(height: 8)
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
            .modifier(SATHoverFeedback(corner: 18, lift: 1))
                    }
                    Text(model.user?.email ?? "").font(Theme.font(11)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                }.frame(maxWidth: 680).padding(.vertical, 12).frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.connected)
            }
        }.onAppear { model.startTraffic() }.onDisappear { model.stopTraffic() }
            .onChange(of: model.connected) { _ in copied = false }
    }
    private static func elapsed(_ time: TimeInterval) -> String {
        let seconds = max(0, Int(time))
        return seconds < 3600 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

/// Operation stages come from the helper/status lifecycle, never a simulated countdown.
struct SATConnectionTransition: View {
    let phase: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowing = false
    private var leaving: Bool { phase.lowercased().contains("disconn") }
    private var checking: Bool { phase.hasPrefix("Checking") }
    private var tint: Color { Theme.accent }
    private var progress: Double { checking ? 0.92 : 0.24 }
    private var step: String {
        if leaving { return checking ? "Confirming nothing is left up" : "Closing your secure connection" }
        return checking ? "Checking your secure connection" : "Opening your secure connection"
    }
    var body: some View {
        VStack(spacing: 28) {
            SATShield(connected: false, working: true)
                .scaleEffect(0.72).frame(width: 112, height: 112)
            Text(leaving ? "Disconnecting" : "Connecting")
                .font(Theme.font(36, .bold)).tracking(-0.8)
                .accessibilityIdentifier("connection-state")
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.12))
                    Capsule().fill(LinearGradient(colors: [Theme.purple, Theme.teal], startPoint: .leading, endPoint: .trailing)).frame(width: max(6, geometry.size.width * progress))
                    Circle().fill(Theme.teal).frame(width: 10, height: 10)
                        .shadow(color: Theme.teal.opacity(glowing ? 0.65 : 0.2), radius: glowing ? 10 : 4)
                        .offset(x: max(0, geometry.size.width * progress - 5))
                }
                .animation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.85), value: checking)
            }.frame(height: 4).padding(.vertical, 10).accessibilityHidden(true)
            HStack(spacing: 10) {
                Circle().fill(checking ? Theme.teal : tint).frame(width: 7, height: 7)
                Text(step).font(Theme.font(15, .medium)).foregroundStyle(Theme.muted)
            }.accessibilityElement(children: .combine)
        }.frame(maxWidth: 480).padding(.horizontal, 24).frame(height: 390)
            .frame(maxWidth: .infinity)
            .background(RadialGradient(colors: [tint.opacity(0.055), .clear], center: .center, startRadius: 10, endRadius: 330))
            .onAppear { glowing = !reduceMotion }
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: glowing)
            .onChange(of: reduceMotion) { value in glowing = !value }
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
                Circle().stroke(colour.opacity(0.2), lineWidth: 2).frame(width: 136, height: 136)
                    .scaleEffect(spinning && !reduceMotion ? 1.2 : 0.92).opacity(spinning && !reduceMotion ? 0.05 : 0.35)
                    .animation(reduceMotion ? nil : .easeOut(duration: 1.5).repeatForever(autoreverses: false), value: spinning)
                Circle().trim(from: 0.55, to: 0.74).stroke(colour.opacity(0.45), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 118, height: 118).rotationEffect(.degrees(spinning && !reduceMotion ? -360 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 2.1).repeatForever(autoreverses: false), value: spinning)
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
            .modifier(SATHoverFeedback(corner: 18, lift: 1))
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

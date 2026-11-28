import AppKit
import Foundation
import Darwin
import SwiftUI

/// Real AppKit windows, isolated from the automatic SwiftUI launch window. No VPN/network actions.
@MainActor
enum WindowLifecycleChecks {
    static func run() async {
        let presence = MainWindowPresence()
        // Production uses the process-lifetime singleton. Retain the fixture controller just as long
        // as its notification checks, including after its last reopen call under optimisation.
        defer { withExtendedLifetime(presence) {} }
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 600, height: 400),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        presence.register(window)
        presence.reopen()
        await settle { window.isVisible && NSApp.activationPolicy() == .regular }
        check(window.isVisible && NSApp.activationPolicy() == .regular, "Opening restores the window and Dock icon")
        window.performClose(nil)
        await settle { !window.isVisible && NSApp.activationPolicy() == .accessory }
        check(!window.isVisible && NSApp.activationPolicy() == .accessory, "Red close hides the Dock icon")
        await menuClicks()
        check(NSApp.activationPolicy() == .accessory, "Menu-bar use keeps the Dock icon hidden")
        presence.reopen()
        await settle { window.isVisible && NSApp.activationPolicy() == .regular }
        check(window.isVisible && NSApp.activationPolicy() == .regular, "Reopen restores the Dock icon")
        window.performClose(nil)
        await settle { NSApp.activationPolicy() == .accessory }
        check(NSApp.activationPolicy() == .accessory, "Repeated close keeps menu-only mode")
        await connectionState()
        await navigationClicks()
        await pinEntry(automatic: false)
        await pinEntry(automatic: true)
        print("All window lifecycle and manual PIN checks passed")
    }
    private static func click(_ view: NSView, at point: NSPoint) {
        guard let window = view.window else { check(false, "Click target has a window"); return }
        let local = NSPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y)
        let location = view.convert(local, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) else { check(false, "Mouse event can be created"); return }
            window.sendEvent(event)
        }
    }
    private static func hasSecureField(_ view: NSView) -> Bool {
        view is NSSecureTextField || view.subviews.contains { hasSecureField($0) }
    }
    private static func menuClicks() async {
        let model = VPNModel.shared
        model.stage = .ready; model.isSetUp = true
        let menu = MenuBarController.shared
        defer { menu.close() }
        func anchorReady() -> Bool {
            guard let button = menu.statusItem.button, let barWindow = button.window, let screen = barWindow.screen else { return false }
            let anchor = barWindow.convertToScreen(button.convert(button.bounds, to: nil))
            return anchor.midY > screen.frame.maxY - NSStatusBar.system.thickness - 8
        }
        await settle { anchorReady() }
        check(anchorReady(), "Menu bar item is positioned before opening its popover")
        menu.show()
        await settle { menu.popover.isShown }
        check(menu.popover.isShown, "Native menu popover opens")
        try? await Task.sleep(nanoseconds: 220_000_000)
        guard let host = menu.popover.contentViewController?.view, let window = host.window else { check(false, "Native popover hosts the controls"); return }
        check(!window.isMovable, "Popover cannot be dragged out of place")
        if let screen = window.screen {
            let body = window.convertToScreen(host.convert(host.bounds, to: nil))
            print("Native menu geometry: window=\(window.frame) body=\(body) screen=\(screen.frame)")
            check(screen.frame.insetBy(dx: -2, dy: -2).contains(body), "Native menu controls stay on screen")
        }
        click(host, at: NSPoint(x: 280, y: 156))
        await settle { model.pinRequest != nil }
        check(model.pinRequest != nil && !model.connected, "Connect works across the button and only opens PIN confirmation")
        try? await Task.sleep(nanoseconds: 220_000_000)
        click(host, at: NSPoint(x: 35, y: 272))
        await settle { model.pinRequest == nil }
        check(model.pinRequest == nil && !model.connected, "Cancel works across the whole button")
        try? await Task.sleep(nanoseconds: 220_000_000)
        click(host, at: NSPoint(x: 180, y: 214))
        await settle { hasSecureField(host) }
        check(hasSecureField(host), "The whole server terminal card opens its form")
        if let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) {
            NSApp.postEvent(escape, atStart: true)
        } else { check(false, "Escape key event can be created") }
        await settle { !menu.popover.isShown && menu.popover.contentViewController == nil }
        check(!menu.popover.isShown && menu.popover.contentViewController == nil, "Escape closes the menu from a secure form and releases its draft")
    }
    private static func connectionState() async {
        var traffic = SATTraffic()
        traffic.accept("100 200", at: 0)
        check(traffic.down.isEmpty, "First traffic reading establishes a baseline")
        traffic.accept("4196 1224", at: 2)
        check(traffic.down == [2048] && traffic.up == [512], "Traffic uses counter deltas and elapsed seconds")
        for i in 1...100 { traffic.accept("\(4196 + i * 2000) \(1224 + i * 1000)", at: Double(2 + i * 2)) }
        check(traffic.down.count == 60 && traffic.up.count == 60, "Traffic histories are bounded")
        traffic.accept("1 2", at: 204)
        check(traffic.down.isEmpty && traffic.up.isEmpty, "Counter resets clear previous rates")
        traffic.accept("unavailable", at: 206)
        check(traffic.down.isEmpty && traffic.up.isEmpty, "Missing counters never produce invented traffic")
        let model = VPNModel(preview: true)
        model.stage = .ready; model.isSetUp = true; model.connected = true; model.connectedSince = Date()
        await model.disconnect()
        check(!model.connected && model.connectionPhase == nil && !model.busy, "Fixture disconnect settles without invoking a real helper")
        model.requestConnect()
        check(model.pinRequest != nil && !model.connected, "Quick connect still requires the PIN")
        model.cancelPin()
    }
    private static func navigationClicks() async {
        let model = VPNModel(preview: true)
        model.stage = .ready; model.isSetUp = true
        let window = NSWindow(contentRect: NSRect(x: 40, y: 100, width: 880, height: 620), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SignedInView().frame(width: 880, height: 620).environmentObject(model).background(MainWindowRegistration()))
        window.contentView = host
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(nanoseconds: 200_000_000)
        click(host, at: NSPoint(x: 37, y: 67))
        try? await Task.sleep(nanoseconds: 500_000_000)
        click(host, at: NSPoint(x: 140, y: 210))
        await settle { model.section == .ssh }
        check(model.section == .ssh, "Navigation responds to clicks away from its icon and text")
        click(host, at: NSPoint(x: 37, y: 67))
        try? await Task.sleep(nanoseconds: 500_000_000)
        click(host, at: NSPoint(x: 140, y: 161))
        await settle { model.section == .connection }
        check(model.section == .connection, "Navigation returns to Connection after reopening the drawer")
        let image = AnimatedImage.FillView(frame: NSRect(x: 0, y: 0, width: 44, height: 44))
        check(image.hitTest(NSPoint(x: 22, y: 22)) == nil, "Avatar artwork passes clicks to the account button")
        window.close()
    }
    private static func pinEntry(automatic: Bool) async {
        let model = VPNModel(preview: true)
        model.stage = .ready; model.isSetUp = true
        model.requestConnect()
        check(model.pinRequest != nil && !model.connected, "Requesting connection only opens confirmation")
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 360, height: 260), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: PinConfirmation(compact: automatic).environmentObject(model).padding(16))
        window.contentView = host
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(nanoseconds: 200_000_000)
        func secureField(_ view: NSView) -> NSSecureTextField? {
            if let field = view as? NSSecureTextField { return field }
            for child in view.subviews { if let field = secureField(child) { return field } }
            return nil
        }
        guard let field = secureField(host) else { check(false, "PIN input is available to keyboard users"); return }
        window.makeFirstResponder(field)
        guard let editor = field.currentEditor() as? NSTextView else { check(false, "PIN input receives keyboard focus"); return }
        editor.insertText("12345", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(nanoseconds: 100_000_000)
        check(model.pinRequest != nil && !model.connected && !model.pinBusy, "An incomplete PIN never starts verification")
        editor.insertText("6", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(nanoseconds: 200_000_000)
        if automatic {
            await settle { model.connected && model.pinRequest == nil }
            check(model.connected && model.pinRequest == nil, "Menu PIN connects after the sixth digit without Return or another click")
        } else {
            check(model.pinRequest != nil && !model.connected && !model.busy && !model.pinBusy, "Main-window PIN still waits for confirmation")
            model.cancelPin()
            check(model.pinRequest == nil && !model.connected, "Cancel leaves the VPN off")
        }
        window.close()
        withExtendedLifetime(model) {}
    }
    private static func settle(_ condition: () -> Bool) async {
        for _ in 0..<60 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }
    private static func check(_ condition: Bool, _ message: String) {
        if !condition {
            if let view = NSApp.keyWindow?.contentView,
               let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("mac-vpn-app/screenshots")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("native-check-failure.png"))
            }
            FileHandle.standardError.write(Data("Window lifecycle FAILED: \(message)\n".utf8))
            Darwin.exit(1)
        }
        print("Window lifecycle passed: \(message)")
        fflush(stdout)
    }
}

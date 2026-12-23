#if DEBUG
import AppKit
import CoreAudio
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The Headphones page: the player styles, the headphone classifier, the
/// Bluetooth battery reader, the stored choices, the island moment and a real
/// Dashboard window driven by clicks on the page's own controls.
extension SelfTest {
    @MainActor
    static func checkHeadphones() {
        expect(
            "headphones: two player styles",
            HeadphonePlayerStyle.allCases.map(\.title) == ["360°", "Icon"],
            "\(HeadphonePlayerStyle.allCases.map(\.title))"
        )
        expect(
            "headphones: every style says what it does",
            HeadphonePlayerStyle.allCases.allSatisfy { !$0.detail.isEmpty }
        )

        let bluetooth = UInt32(kAudioDeviceTransportTypeBluetooth)
        let builtIn = UInt32(kAudioDeviceTransportTypeBuiltIn)
        expect(
            "headphones: AirPods are headphones",
            HeadphonesClassifier.isHeadphones(name: "AirPods Pro", transport: bluetooth)
        )
        expect(
            "headphones: wired headphones are headphones",
            HeadphonesClassifier.isHeadphones(name: "External Headphones", transport: builtIn)
        )
        expect(
            "headphones: built-in speakers are not headphones",
            !HeadphonesClassifier.isHeadphones(name: "MacBook Pro Speakers", transport: builtIn)
        )
        expect(
            "headphones: a Bluetooth speaker is not headphones",
            !HeadphonesClassifier.isHeadphones(name: "Living Room Speaker", transport: bluetooth)
        )

        // The Bluetooth fixture has a connected pair and an old pair that is
        // not connected: only the connected pair counts.
        let fixture = """
        {"SPBluetoothDataType":[{"device_connected":[{"My Pods":{"device_vendorID":"0x004C","device_minorType":"Headphones","device_productID":"0x2014","device_batteryLevelLeft":"85%","device_batteryLevelRight":"70%","device_batteryLevelCase":"100%"}}],"device_not_connected":[{"Old Pods":{"device_vendorID":"0x004C","device_minorType":"Headphones","device_productID":"0x200F"}}]}]}
        """
        let parsed = HeadphonesBluetooth.parse(Data(fixture.utf8))
        expect(
            "headphones: the connected device is found",
            parsed?.name == "My Pods",
            parsed?.name ?? "nil"
        )
        expect(
            "headphones: the battery is the lower earbud, not the case",
            parsed?.battery == 70,
            "\(String(describing: parsed?.battery))"
        )
        expect(
            "headphones: the model comes from the product ID",
            parsed?.model == "AirPods Pro",
            parsed?.model ?? "nil"
        )

        let nbsp = "\u{00A0}"
        let renamedFixture = """
        {"SPBluetoothDataType":[{"device_connected":[{"AirPods (renamed)":{"device_vendorID":"0x004C","device_minorType":"Headphones","device_productID":"0x2036","device_batteryLevelLeft":"100\(nbsp)%","device_batteryLevelRight":"97\(nbsp)%","device_batteryLevelCase":"82\(nbsp)%"}}]}]}
        """
        let renamed = HeadphonesBluetooth.parse(Data(renamedFixture.utf8))
        expect(
            "headphones: renamed headphones are still found",
            renamed?.name == "AirPods (renamed)",
            renamed?.name ?? "nil"
        )
        expect(
            "headphones: a battery with a no-break space is read",
            renamed?.battery == 97,
            "\(String(describing: renamed?.battery))"
        )
        expect(
            "headphones: the model comes from the product ID even when renamed",
            renamed?.model == "AirPods Pro",
            renamed?.model ?? "nil"
        )
        expect(
            "headphones: a percent alone is read",
            HeadphonesBluetooth.percent("97 %") == 97
                && HeadphonesBluetooth.percent("100%") == 100
                && HeadphonesBluetooth.percent("—") == nil
        )

        let settings = AppSettings.shared
        let previousMoment = settings.headphonesMoment
        let previousStyle = settings.headphonePlayerStyle
        defer {
            settings.headphonesMoment = previousMoment
            settings.headphonePlayerStyle = previousStyle
        }
        settings.headphonesMoment = false
        expect(
            "headphones: Show in the Island stores its choice",
            UserDefaults.standard.object(forKey: "np.headphonesMoment") as? Bool == false
        )
        settings.headphonePlayerStyle = .icon
        expect(
            "headphones: the player style is stored",
            UserDefaults.standard.string(forKey: "np.headphonePlayerStyle") == "icon"
                && settings.headphonePlayerStyle == .icon,
            UserDefaults.standard.string(forKey: "np.headphonePlayerStyle") ?? "nil"
        )

        // A connection announces once. The same pair again or a battery
        // update keeps the same moment, and a disconnect clears the device.
        let monitor = HeadphonesMonitor()
        let pods = HeadphonesDevice(name: "AirPods Pro", battery: 70, wireless: true)
        monitor.simulate(pods)
        expect(
            "headphones: connecting announces a moment",
            monitor.device == pods && monitor.connectionEvent?.device == pods
        )
        let firstID = monitor.connectionEvent?.id
        monitor.simulate(pods)
        expect(
            "headphones: the same device does not announce twice",
            monitor.connectionEvent?.id == firstID
        )
        monitor.simulate(nil)
        expect(
            "headphones: disconnecting clears the device",
            monitor.device == nil && monitor.connectionEvent == nil
        )
        monitor.simulate(HeadphonesDevice(name: "WH-1000XM5", battery: 40, wireless: true))
        let secondID = monitor.connectionEvent?.id
        expect(
            "headphones: connecting again announces a new moment",
            monitor.connectionEvent?.device.name == "WH-1000XM5" && secondID != firstID
        )
        monitor.simulate(HeadphonesDevice(name: "WH-1000XM5", battery: 80, wireless: true))
        expect(
            "headphones: a battery update does not make a second moment",
            monitor.connectionEvent?.id == secondID
                && monitor.connectionEvent?.device.battery == 80,
            "\(String(describing: monitor.connectionEvent))"
        )

        // The moment fills the island under the notch, and hover hands the
        // island back to the usual peek row.
        let state = IslandState()
        state.mode = .moment
        state.hover(true, demo: false)
        expect("headphones: hovering the moment goes back to the peek", state.mode == .peek)

        guard let screen = ScreenChoice.preferred() else {
            fail("headphones: no screens")
            return
        }
        let previousMomentSetting = settings.headphonesMoment
        let previousStyleSetting = settings.headphonePlayerStyle
        defer {
            settings.headphonesMoment = previousMomentSetting
            settings.headphonePlayerStyle = previousStyleSetting
        }
        settings.headphonesMoment = true
        let islandMonitor = HeadphonesMonitor()
        let controller = IslandController(
            player: NowPlayingService(),
            settings: settings,
            lyrics: LyricsService(),
            headphones: islandMonitor
        )
        controller.show()
        defer { controller.hide() }

        islandMonitor.simulate(pods)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        expect(
            "headphones: connecting shows the island moment",
            controller.mode == .moment && controller.momentDevice == pods,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice))"
        )
        let expectedFrame = IslandMetrics(
            screen: screen,
            shape: settings.islandShape,
            cover: settings.coverSize
        ).frame(for: .moment)
        expect(
            "headphones: the moment frame fits the name and battery",
            controller.frame == expectedFrame && expectedFrame.height >= 52,
            "at \(controller.frame), expected \(expectedFrame)"
        )

        // A battery arriving keeps the same moment and updates it in place.
        let shownID = islandMonitor.connectionEvent?.id
        islandMonitor.simulate(HeadphonesDevice(name: "AirPods Pro", battery: nil, wireless: true))
        islandMonitor.simulate(pods)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        expect(
            "headphones: a battery update keeps the island moment",
            controller.mode == .moment && controller.momentDevice?.battery == 70
                && islandMonitor.connectionEvent?.id == shownID,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice)), id \(String(describing: islandMonitor.connectionEvent?.id))"
        )

        // Disconnecting early ends the moment instead of leaving stale art.
        islandMonitor.simulate(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "headphones: disconnecting ends the island moment",
            controller.mode == .collapsed && controller.momentDevice == nil,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice))"
        )

        // The moment ends by itself after its short display.
        islandMonitor.simulate(pods)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "headphones: connecting again shows the moment",
            controller.mode == .moment,
            "mode \(controller.mode)"
        )
        RunLoop.main.run(
            until: Date().addingTimeInterval(IslandController.momentDuration + 0.4)
        )
        expect(
            "headphones: the island moment ends by itself",
            controller.mode == .collapsed && controller.momentDevice == nil,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice))"
        )

        // An open player already owns the island, so no moment covers it.
        islandMonitor.simulate(nil)
        controller.open(.nowPlaying)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        islandMonitor.simulate(pods)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        expect(
            "headphones: an open player skips the moment",
            controller.mode == .open && controller.momentDevice == nil,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice))"
        )

        // With the switch off the island stays collapsed on a connection.
        islandMonitor.simulate(nil)
        controller.close()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        settings.headphonesMoment = false
        islandMonitor.simulate(pods)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "headphones: Show in the Island off keeps the island closed",
            controller.mode == .collapsed && controller.momentDevice == nil,
            "mode \(controller.mode), device \(String(describing: controller.momentDevice))"
        )
    }

    @MainActor
    static func checkHeadphonesPageUI() {
        let settings = AppSettings.shared
        let previousMoment = settings.headphonesMoment
        let previousStyle = settings.headphonePlayerStyle
        defer {
            settings.headphonesMoment = previousMoment
            settings.headphonePlayerStyle = previousStyle
            settings.dashboardVisible = false
        }
        settings.headphonesMoment = true
        settings.headphonePlayerStyle = .turning
        settings.dashboardVisible = false
        CheckFrames.regions = [:]
        let previousPolicy = NSApp.activationPolicy()
        defer {
            if NSApp.activationPolicy() != previousPolicy {
                NSApp.setActivationPolicy(previousPolicy)
            }
        }

        setenv("NP_DASHBOARD_PANE", Pane.headphones.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let monitor = HeadphonesMonitor()
        let controller = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings),
            headphones: monitor
        )
        guard let window = controller.window else {
            fail("headphones page: the dashboard window is missing")
            return
        }
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        defer {
            settings.dashboardVisible = false
            window.orderOut(nil)
        }
        settle(0.8)
        settings.dashboardVisible = false
        settle(0.2)

        let visible = window.convertToScreen(window.contentLayoutRect)
        guard let pane = CheckFrames.regions["headphones-pane"] else {
            fail("headphones page: the page never reported its frame")
            return
        }
        expect(
            "headphones page: the whole page sits above the fold",
            visible.contains(pane),
            "pane \(pane), visible \(visible)"
        )
        for name in [
            "headphone-moment-toggle",
            "headphone-player-turning",
            "headphone-player-icon",
            "headphone-status"
        ] {
            let frame = CheckFrames.regions[name]
            expect(
                "headphones page: \(name) sits inside the page and the window",
                frame.map { pane.contains($0) && visible.contains($0) } ?? false,
                "frame \(String(describing: frame)), pane \(pane), visible \(visible)"
            )
        }

        func clickRegion(_ name: String, until done: () -> Bool) {
            guard let frame = CheckFrames.regions[name] else {
                fail("headphones page: the \(name) control is missing")
                return
            }
            click(at: centre(frame), in: window)
            settle(0.4)
            if !done() {
                activate(window)
                let fresh = CheckFrames.regions[name] ?? frame
                click(at: centre(fresh), in: window)
                settle(0.4)
            }
        }

        clickRegion("headphone-player-icon") {
            settings.headphonePlayerStyle == .icon
        }
        expect(
            "headphones page: clicking Icon selects the plain icon",
            settings.headphonePlayerStyle == .icon,
            settings.headphonePlayerStyle.rawValue
        )
        clickRegion("headphone-player-turning") {
            settings.headphonePlayerStyle == .turning
        }
        expect(
            "headphones page: clicking 360° selects the turning model",
            settings.headphonePlayerStyle == .turning,
            settings.headphonePlayerStyle.rawValue
        )

        clickRegion("headphone-moment-toggle") {
            settings.headphonesMoment == false
        }
        expect(
            "headphones page: clicking the switch turns Show in the Island off",
            settings.headphonesMoment == false
        )
        clickRegion("headphone-moment-toggle") {
            settings.headphonesMoment == true
        }
        expect(
            "headphones page: clicking the switch turns Show in the Island on",
            settings.headphonesMoment == true
        )

        // The status row follows the live monitor and stays above the fold.
        monitor.simulate(HeadphonesDevice(name: "AirPods Pro", battery: 70, wireless: true))
        settle(0.3)
        let status = CheckFrames.regions["headphone-status"]
        expect(
            "headphones page: the connected status stays above the fold",
            status.map { visible.contains($0) } ?? false,
            String(describing: status)
        )
    }

    // MARK: - The window helpers

    @MainActor
    private static func activate(_ window: NSWindow) {
        if NSApp.activationPolicy() == .prohibited {
            NSApp.setActivationPolicy(.accessory)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.3)
    }

    private static func centre(_ frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    @MainActor
    private static func click(at screenPoint: CGPoint, in window: NSWindow) {
        let point = window.convertPoint(fromScreen: NSPoint(x: screenPoint.x, y: screenPoint.y))
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            )
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return }
        // AppKit switches track the mouse in a nested loop and need the
        // release waiting in the queue; SwiftUI buttons take the pair one
        // after the other.
        var hit = window.contentView?.superview?.hitTest(point)
        var onControl = false
        while let view = hit {
            if view is NSControl {
                onControl = true
                break
            }
            hit = view.superview
        }
        if onControl {
            NSApp.postEvent(up, atStart: false)
            NSApp.sendEvent(down)
        } else {
            NSApp.sendEvent(down)
            NSApp.sendEvent(up)
        }
    }

    @MainActor
    private static func settle(_ seconds: Double) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.current.run(
                mode: .default,
                before: min(deadline, Date().addingTimeInterval(0.05))
            )
            Thread.sleep(forTimeInterval: 0.002)
        }
    }
}
#endif

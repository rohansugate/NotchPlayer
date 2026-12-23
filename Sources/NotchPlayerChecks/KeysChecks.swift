#if DEBUG
import AppKit
import Carbon
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The Keys page: the shortcut model, the key capture, the stored map and a
/// real Dashboard window driven by clicks on the page's own buttons.
extension SelfTest {
    @MainActor
    static func checkKeyShortcuts() {
        expect(
            "keys: eight shortcut actions",
            KeyAction.allCases.map(\.title)
                == [
                    "Play or Pause", "Next Track", "Previous Track",
                    "Earlier Lyrics", "Later Lyrics", "Lyrics on the Desktop",
                    "Show or Hide Notch", "Open Dashboard"
                ],
            "\(KeyAction.allCases.map(\.title))"
        )
        expect(
            "keys: every action says what it does",
            KeyAction.allCases.allSatisfy { !$0.detail.isEmpty }
        )

        let defaults = KeyAction.defaultShortcuts
        expect(
            "keys: every action has a default shortcut",
            KeyAction.allCases.allSatisfy { defaults[$0] != nil }
        )
        expect(
            "keys: no two defaults share one combo",
            Set(defaults.values.map { "\($0.keyCode)|\($0.modifiers)" }).count == defaults.count
        )
        expect(
            "keys: every default holds Command, Option or Control",
            defaults.values.allSatisfy(\.isAllowed)
        )
        expect(
            "keys: a default reads with its modifiers and key",
            defaults[.playPause]?.display == "⌥⌘P"
                && defaults[.nextTrack]?.display == "⌥⌘→"
                && defaults[.previousTrack]?.display == "⌥⌘←"
                && defaults[.earlierLyrics]?.display == "⌥⌘["
                && defaults[.laterLyrics]?.display == "⌥⌘]"
                && defaults[.toggleDesktopLyrics]?.display == "⌥⌘L"
                && defaults[.toggleNotch]?.display == "⌥⌘N"
                && defaults[.showDashboard]?.display == "⌥⌘,",
            defaults.map { "\($0.key.title)=\($0.value.display)" }.sorted().joined(separator: ", ")
        )
        expect(
            "keys: the play default maps to Carbon's Command and Option flags",
            defaults[.playPause]?.carbonModifiers == UInt32(cmdKey | optionKey),
            "\(defaults[.playPause]?.carbonModifiers ?? 0)"
        )

        // The recorder's key capture: Escape cancels, Delete clears, and a
        // plain or Shift-only key is refused rather than taken from typing.
        func capture(
            _ code: UInt16,
            _ flags: NSEvent.ModifierFlags,
            _ characters: String? = nil
        ) -> ShortcutCapture {
            KeyShortcut.capture(keyCode: UInt32(code), flags: flags, characters: characters)
        }
        expect(
            "keys: a bare key asks for a modifier",
            capture(35, [], "p") == .needsModifier
        )
        expect(
            "keys: a Shift-only key asks for a modifier",
            capture(35, [.shift], "P") == .needsModifier
        )
        if case .set(let shortcut) = capture(35, [.command, .option], "p") {
            expect(
                "keys: a modifier combo makes a shortcut",
                shortcut.display == "⌥⌘P" && shortcut.isAllowed,
                shortcut.display
            )
        } else {
            fail("keys: a modifier combo did not record")
        }
        if case .set(let arrow) = capture(124, [.command, .option], "\u{F703}") {
            expect(
                "keys: arrow keys read as their arrow symbol",
                arrow.key == "→" && arrow.display == "⌥⌘→",
                arrow.display
            )
        } else {
            fail("keys: an arrow combo did not record")
        }
        if case .set(let shifted) = capture(35, [.command, .shift], "p") {
            expect(
                "keys: Shift joins the combo and shows before Command",
                shifted.display == "⇧⌘P",
                shifted.display
            )
        } else {
            fail("keys: a Shift combo did not record")
        }
        expect("keys: Escape cancels recording", capture(53, []) == .cancel)
        expect("keys: Delete clears the shortcut", capture(51, []) == .clear)
        expect(
            "keys: Command-Escape can still be recorded",
            {
                if case .set = capture(53, [.command]) { return true }
                return false
            }()
        )

        let settings = AppSettings.shared
        let previous = settings.keyShortcuts
        defer { restoreKeyShortcuts(previous, settings: settings) }

        settings.resetKeyShortcuts()
        expect(
            "keys: Restore Defaults writes the default shortcuts back",
            settings.keyShortcuts == KeyAction.defaultShortcuts
        )

        let custom = KeyShortcut(keyCode: 40, modifiers: [.command, .option], key: "K")
        settings.setShortcut(custom, for: .playPause)
        expect(
            "keys: setting a shortcut stores it",
            settings.shortcut(for: .playPause) == custom
                && settings.shortcut(for: .playPause)?.display == "⌥⌘K",
            settings.shortcut(for: .playPause)?.display ?? "nil"
        )
        let stored = UserDefaults.standard.data(forKey: "np.keyShortcuts")
            .flatMap { try? JSONDecoder().decode([String: KeyShortcut].self, from: $0) }
        expect(
            "keys: a chosen shortcut is written to disk",
            stored?["playPause"] == custom,
            stored.map { "\($0.keys.sorted())" } ?? "no data"
        )

        // One combo runs one action: giving Next Track the same combo takes it
        // away from Play or Pause.
        settings.setShortcut(custom, for: .nextTrack)
        expect(
            "keys: a combo moves from the other row to the new one",
            settings.shortcut(for: .nextTrack) == custom
                && settings.shortcut(for: .playPause) == nil,
            "playPause \(settings.shortcut(for: .playPause)?.display ?? "nil"), next \(settings.shortcut(for: .nextTrack)?.display ?? "nil")"
        )

        let bare = KeyShortcut(keyCode: 1, modifiers: [], key: "S")
        settings.setShortcut(bare, for: .toggleNotch)
        expect(
            "keys: a bare key is refused",
            settings.shortcut(for: .toggleNotch) == KeyAction.defaultShortcuts[.toggleNotch],
            settings.shortcut(for: .toggleNotch)?.display ?? "nil"
        )

        settings.setShortcut(nil, for: .nextTrack)
        expect(
            "keys: clearing removes the shortcut",
            settings.shortcut(for: .nextTrack) == nil
        )

        settings.resetKeyShortcuts()
        expect(
            "keys: Restore Defaults brings every action back",
            settings.keyShortcuts == KeyAction.defaultShortcuts
        )
    }

    @MainActor
    static func checkKeysPageUI() {
        let settings = AppSettings.shared
        let previous = settings.keyShortcuts
        defer {
            restoreKeyShortcuts(previous, settings: settings)
            settings.dashboardVisible = false
        }
        settings.resetKeyShortcuts()
        settings.dashboardVisible = false
        CheckFrames.regions = [:]
        let previousPolicy = NSApp.activationPolicy()
        defer {
            if NSApp.activationPolicy() != previousPolicy {
                NSApp.setActivationPolicy(previousPolicy)
            }
        }

        setenv("NP_DASHBOARD_PANE", Pane.keys.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let controller = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings)
        )
        guard let window = controller.window else {
            fail("keys page: the dashboard window is missing")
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
        guard let pane = CheckFrames.regions["keys-pane"] else {
            fail("keys page: the page never reported its frame")
            return
        }
        expect(
            "keys page: the whole page sits above the fold",
            visible.contains(pane),
            "pane \(pane), visible \(visible)"
        )
        // The shortcut and clear buttons report their live frame through the
        // registry, so a check still finds them after the recording hint
        // shifts the rows. CheckFrames is the fallback for other controls.
        func frameFor(_ name: String) -> CGRect? {
            ShortcutControlRegistry.shared.screenFrame(for: name, in: window)
                ?? CheckFrames.regions[name]
        }

        for action in KeyAction.allCases {
            guard let shortcut = frameFor("key-shortcut-\(action.rawValue)") else {
                fail("keys page: the \(action.title) shortcut button never reported its frame")
                continue
            }
            expect(
                "keys page: \(action.title) sits inside the page and the window",
                pane.contains(shortcut) && visible.contains(shortcut),
                "button \(shortcut), pane \(pane), visible \(visible)"
            )
            expect(
                "keys page: \(action.title) has a clear button above the fold",
                frameFor("key-clear-\(action.rawValue)").map {
                    pane.contains($0) && visible.contains($0)
                } ?? false,
                "clear \(String(describing: frameFor("key-clear-\(action.rawValue)")))"
            )
        }

        func recordingFrame(_ action: KeyAction) -> CGRect? {
            CheckFrames.regions["key-recording-\(action.rawValue)"]
        }

        func clickRegion(_ name: String, until done: () -> Bool) {
            guard let frame = frameFor(name) else {
                fail("keys page: the \(name) control is missing")
                return
            }
            click(at: centre(frame), in: window)
            settle(0.4)
            if !done() {
                activate(window)
                let fresh = frameFor(name) ?? frame
                click(at: centre(fresh), in: window)
                settle(0.4)
            }
        }

        // Clicking a shortcut puts its row into recording mode, which shows
        // the "Press the new keys now." hint.
        clickRegion("key-shortcut-playPause") {
            recordingFrame(.playPause) != nil
        }
        expect(
            "keys page: clicking a shortcut starts recording",
            recordingFrame(.playPause) != nil
        )
        // Clicking the same shortcut again cancels recording: the hint goes
        // away and the next key press changes nothing.
        clickRegion("key-shortcut-playPause") {
            recordingFrame(.playPause) == nil
        }
        sendKey(40, characters: "k", flags: [.command, .option], in: window)
        expect(
            "keys page: clicking the shortcut again cancels recording",
            recordingFrame(.playPause) == nil
                && settings.shortcut(for: .playPause) == KeyAction.defaultShortcuts[.playPause],
            "playPause \(settings.shortcut(for: .playPause)?.display ?? "nil")"
        )

        // The row's clear button removes only that action's shortcut.
        clickRegion("key-clear-nextTrack") {
            settings.shortcut(for: .nextTrack) == nil
        }
        expect(
            "keys page: clicking clear removes that shortcut",
            settings.shortcut(for: .nextTrack) == nil
                && settings.shortcut(for: .playPause) == KeyAction.defaultShortcuts[.playPause],
            "next \(settings.shortcut(for: .nextTrack)?.display ?? "nil")"
        )

        // Restore Defaults becomes live once something differs and brings the
        // whole map back with one click.
        clickRegion("key-restore-defaults") {
            settings.keyShortcuts == KeyAction.defaultShortcuts
        }
        expect(
            "keys page: Restore Defaults brings every shortcut back",
            settings.keyShortcuts == KeyAction.defaultShortcuts
        )

        // Starting a second row must stop the first row's listener: the hint
        // moves to the new row, and one key press changes only that row.
        clickRegion("key-shortcut-playPause") {
            recordingFrame(.playPause) != nil
        }
        clickRegion("key-shortcut-nextTrack") {
            recordingFrame(.nextTrack) != nil
        }
        expect(
            "keys page: starting a second row stops the first row's recording",
            recordingFrame(.playPause) == nil && recordingFrame(.nextTrack) != nil,
            "playPause hint \(String(describing: recordingFrame(.playPause))), next hint \(String(describing: recordingFrame(.nextTrack)))"
        )
        let combo = KeyShortcut(keyCode: 40, modifiers: [.command, .option], key: "K")
        sendKey(40, characters: "k", flags: [.command, .option], in: window)
        expect(
            "keys page: one key press changes only the waiting row",
            settings.shortcut(for: .nextTrack) == combo
                && settings.shortcut(for: .playPause) == KeyAction.defaultShortcuts[.playPause],
            "playPause \(settings.shortcut(for: .playPause)?.display ?? "nil"), next \(settings.shortcut(for: .nextTrack)?.display ?? "nil")"
        )

        // A click elsewhere in the Dashboard stops recording, so the next key
        // press changes nothing.
        settings.resetKeyShortcuts()
        settle(0.2)
        clickRegion("key-shortcut-playPause") {
            recordingFrame(.playPause) != nil
        }
        // Click a blank part of the detail pane below the page, not a control.
        click(at: CGPoint(x: visible.maxX - 24, y: visible.minY + 24), in: window)
        settle(0.3)
        expect(
            "keys page: clicking elsewhere in the Dashboard stops recording",
            recordingFrame(.playPause) == nil
        )
        sendKey(40, characters: "k", flags: [.command, .option], in: window)
        expect(
            "keys page: a key press after the outside click changes nothing",
            settings.shortcut(for: .playPause) == KeyAction.defaultShortcuts[.playPause]
                && settings.shortcut(for: .nextTrack) == KeyAction.defaultShortcuts[.nextTrack],
            "playPause \(settings.shortcut(for: .playPause)?.display ?? "nil"), next \(settings.shortcut(for: .nextTrack)?.display ?? "nil")"
        )
    }

    /// Puts a saved shortcut map back without leaving any shortcut behind.
    @MainActor
    private static func restoreKeyShortcuts(
        _ shortcuts: [KeyAction: KeyShortcut],
        settings: AppSettings
    ) {
        for action in KeyAction.allCases {
            settings.setShortcut(nil, for: action)
        }
        for action in KeyAction.allCases {
            settings.setShortcut(shortcuts[action], for: action)
        }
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
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            ) else { continue }
            // Go through NSApp so the app's local event monitors see the click,
            // as they do when a person clicks the window.
            NSApp.sendEvent(event)
        }
    }

    /// Sends one real key press through the app so local key monitors see it.
    @MainActor
    private static func sendKey(
        _ keyCode: UInt16,
        characters: String,
        flags: NSEvent.ModifierFlags,
        in window: NSWindow
    ) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ) else { return }
        NSApp.sendEvent(event)
        settle(0.2)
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

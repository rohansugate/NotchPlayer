import AppKit

/// The user's desktops (Spaces): how many each display has, which one is
/// showing, and moving one of our own windows onto a chosen one. Apple has no
/// public API; SkyLight answers (the symbols AltTab, yabai and Hammerspoon use),
/// with no SIP change and no permission.
enum Spaces {
    /// One display's desktops, in Mission Control order, left to right.
    struct Desktops {
        let ids: [UInt64]
        /// 1-based index of the desktop showing, or nil while a full-screen
        /// app is up (that is not one of the counted desktops).
        let current: Int?

        var count: Int { ids.count }

        /// The Space showing now on this display, or nil in a full-screen app.
        var showingSpace: UInt64? {
            guard let current else { return nil }
            return ids[current - 1]
        }
    }

    /// A display and its desktops. The notched display comes first: that is
    /// where the island and the lyric stage live.
    struct Display {
        /// SkyLight's UUID for the display, the one NSScreen also reports.
        let id: String
        /// The screen's own name, so two displays can be told apart.
        let name: String
        /// The screen itself, so the stage can fill the right display.
        let screen: NSScreen?
        let desktops: Desktops
    }

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopyActiveMenuBarDisplayIdentifier = @convention(c) (Int32) -> Unmanaged<CFString>?
    private typealias CopySpacesForWindows = @convention(c) (Int32, UInt32, CFArray) -> Unmanaged<CFArray>?
    private typealias MoveWindowsToManagedSpace = @convention(c) (Int32, CFArray, UInt64) -> Void

    private static let skyLight = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
        RTLD_LAZY
    )

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        skyLight.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: T.self) }
    }

    private static var connection: Int32? {
        symbol("SLSMainConnectionID", as: MainConnectionID.self)?()
    }

    /// Every display's desktops, or nil when SkyLight does not answer.
    static func displays() -> [Display]? {
        guard
            let connection,
            let copyDisplaySpaces = symbol("SLSCopyManagedDisplaySpaces", as: CopyManagedDisplaySpaces.self),
            let raw = copyDisplaySpaces(connection)?.takeRetainedValue() as? [[String: Any]]
        else { return nil }

        let screens = NSScreen.screens
        var displays: [Display] = []
        for entry in raw {
            guard let spaces = entry["Spaces"] as? [[String: Any]] else { continue }
            // Type 0 is a desktop; full-screen app Spaces are not counted.
            let ids = spaces.compactMap { space -> UInt64? in
                guard (space["type"] as? NSNumber)?.intValue == 0 else { return nil }
                return (space["id64"] as? NSNumber)?.uint64Value
            }
            guard !ids.isEmpty else { continue }

            let identifier = entry["Display Identifier"] as? String ?? ""
            let current = (entry["Current Space"] as? [String: Any])?["id64"] as? NSNumber
            let index = ids.firstIndex(of: current?.uint64Value ?? 0)
            let screen = screens.first { self.identifier(of: $0) == identifier }
            displays.append(
                Display(
                    id: identifier,
                    name: screen?.localizedName ?? "Display",
                    screen: screen,
                    desktops: Desktops(ids: ids, current: index.map { $0 + 1 })
                )
            )
        }
        guard !displays.isEmpty else { return nil }

        // The notched display's desktops come first: that is where the stage is.
        let preferred = ScreenChoice.preferred().flatMap(identifier(of:))
        return displays.sorted { first, second in
            (first.id == preferred) && !(second.id == preferred)
        }
    }

    /// The desktop whose Space id is `space`: its display and 1-based number.
    static func desktop(of space: UInt64) -> (display: Display, number: Int)? {
        for display in displays() ?? [] {
            if let index = display.desktops.ids.firstIndex(of: space) {
                return (display, index + 1)
            }
        }
        return nil
    }

    /// The UUID of the display whose menu bar is active: the display the user
    /// is working on, which can be another screen than the island's. Nil when
    /// SkyLight does not answer.
    static func activeDisplayID() -> String? {
        guard
            let connection,
            let copyID = symbol(
                "SLSCopyActiveMenuBarDisplayIdentifier",
                as: CopyActiveMenuBarDisplayIdentifier.self
            ),
            let identifier = copyID(connection)?.takeRetainedValue()
        else { return nil }
        return identifier as String
    }

    /// The Space showing on the display `activeID` in `displays`: the desktop
    /// Follow moves to. Nil when the display is not listed or is in a
    /// full-screen app, where no counted desktop is showing.
    static func showingSpace(activeID: String?, displays: [Display]) -> UInt64? {
        guard let activeID, let display = displays.first(where: { $0.id == activeID }) else {
            return nil
        }
        return display.desktops.showingSpace
    }

    /// The Space showing on the active display, on any screen. Falls back to
    /// the first display with a showing desktop when SkyLight does not name
    /// the active one. Nil in a full-screen app on the active display.
    static func currentSpace() -> UInt64? {
        let all = displays() ?? []
        if let active = activeDisplayID(), all.contains(where: { $0.id == active }) {
            return showingSpace(activeID: active, displays: all)
        }
        return all.lazy.compactMap(\.desktops.showingSpace).first
    }

    /// The desktops `window` is on, as Space ids; empty for a hidden window.
    static func spaces(of window: Int) -> [UInt64] {
        guard
            window > 0,
            let connection,
            let copySpaces = symbol("SLSCopySpacesForWindows", as: CopySpacesForWindows.self)
        else { return [] }
        let ids = [NSNumber(value: UInt32(window))]
        let spaces = copySpaces(connection, 0x7, ids as CFArray)?.takeRetainedValue() as? [NSNumber] ?? []
        return spaces.map(\.uint64Value).sorted()
    }

    /// Puts `window` on the desktop `space`, and leaves it there. The window
    /// has to be managed first: one that joins every Space (`.canJoinAllSpaces`)
    /// is ignored, which is why the caller sets its behaviour and then moves.
    static func move(window: Int, to space: UInt64) {
        guard
            window > 0,
            let connection,
            let move = symbol("SLSMoveWindowsToManagedSpace", as: MoveWindowsToManagedSpace.self)
        else { return }
        move(connection, [NSNumber(value: UInt32(window))] as CFArray, space)
    }

    /// The UUID SkyLight files a display under, from the screen itself.
    private static func identifier(of screen: NSScreen) -> String? {
        guard
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
            let uuid = CGDisplayCreateUUIDFromDisplayID(CGDirectDisplayID(truncating: number))
        else { return nil }
        return CFUUIDCreateString(nil, uuid.takeRetainedValue()) as String
    }
}

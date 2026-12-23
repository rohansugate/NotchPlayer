import AppKit
import Carbon
import Combine

/// One thing a global keyboard shortcut can do. The order is the order the
/// Keys page lists them in, and each action owns at most one combo.
enum KeyAction: String, CaseIterable, Identifiable, Hashable {
    case playPause
    case nextTrack
    case previousTrack
    case earlierLyrics
    case laterLyrics
    case toggleDesktopLyrics
    case toggleNotch
    case showDashboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .playPause: return "Play or Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .earlierLyrics: return "Earlier Lyrics"
        case .laterLyrics: return "Later Lyrics"
        case .toggleDesktopLyrics: return "Lyrics on the Desktop"
        case .toggleNotch: return "Show or Hide Notch"
        case .showDashboard: return "Open Dashboard"
        }
    }

    var detail: String {
        switch self {
        case .playPause: return "Start or stop the current song."
        case .nextTrack: return "Skip to the next song."
        case .previousTrack: return "Go back to the previous song."
        case .earlierLyrics: return "Move the lyric words 0.1 seconds earlier."
        case .laterLyrics: return "Move the lyric words 0.1 seconds later."
        case .toggleDesktopLyrics: return "Turn the desktop lyrics on or off."
        case .toggleNotch: return "Open or close the player card at the notch."
        case .showDashboard: return "Bring the Dashboard window to the front."
        }
    }

    /// The shortcuts a fresh install starts with. Every one holds Option and
    /// Command, so it does not take a plain key or a common system shortcut.
    static let defaultShortcuts: [KeyAction: KeyShortcut] = [
        .playPause: KeyShortcut(keyCode: 35, modifiers: [.option, .command], key: "P"),
        .nextTrack: KeyShortcut(keyCode: 124, modifiers: [.option, .command], key: "→"),
        .previousTrack: KeyShortcut(keyCode: 123, modifiers: [.option, .command], key: "←"),
        .earlierLyrics: KeyShortcut(keyCode: 33, modifiers: [.option, .command], key: "["),
        .laterLyrics: KeyShortcut(keyCode: 30, modifiers: [.option, .command], key: "]"),
        .toggleDesktopLyrics: KeyShortcut(keyCode: 37, modifiers: [.option, .command], key: "L"),
        .toggleNotch: KeyShortcut(keyCode: 45, modifiers: [.option, .command], key: "N"),
        .showDashboard: KeyShortcut(keyCode: 43, modifiers: [.option, .command], key: ",")
    ]
}

/// One key plus its modifiers. The key is stored as its virtual key code so
/// Carbon can register it, and the label is kept for the Keys page.
struct KeyShortcut: Codable, Equatable {
    let keyCode: UInt32
    /// The device-independent `NSEvent.ModifierFlags` raw value.
    let modifiers: UInt
    /// What the recorder saw on the key, such as "P", "→" or "Space".
    let key: String

    init(keyCode: UInt32, modifiers: NSEvent.ModifierFlags, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.deviceIndependentFlagsMask).rawValue
        self.key = key
    }

    var modifierFlags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiers).intersection(.deviceIndependentFlagsMask)
    }

    /// A global shortcut has to hold Command, Option or Control. A bare key or
    /// Shift alone would take ordinary typing away from every app.
    var isAllowed: Bool {
        !modifierFlags.intersection([.command, .option, .control]).isEmpty
    }

    /// The Carbon modifier mask `RegisterEventHotKey` expects.
    var carbonModifiers: UInt32 {
        let flags = modifierFlags
        var result: UInt32 = 0
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    /// The way the shortcut reads on screen: ⌃⌥⇧⌘ in Apple's order, then the key.
    var display: String {
        var out = ""
        let flags = modifierFlags
        if flags.contains(.control) { out += "⌃" }
        if flags.contains(.option) { out += "⌥" }
        if flags.contains(.shift) { out += "⇧" }
        if flags.contains(.command) { out += "⌘" }
        return out + key
    }

    func sameCombination(as other: KeyShortcut) -> Bool {
        keyCode == other.keyCode && modifierFlags == other.modifierFlags
    }
}

/// What one key press means while the recorder is waiting.
enum ShortcutCapture: Equatable {
    case set(KeyShortcut)
    case clear
    case cancel
    case needsModifier
}

extension KeyShortcut {
    /// Reads one key press from the recorder. Escape cancels, Delete clears,
    /// and every other key needs Command, Option or Control.
    static func capture(
        keyCode: UInt32,
        flags: NSEvent.ModifierFlags,
        characters: String?
    ) -> ShortcutCapture {
        let mods = flags.intersection([.command, .option, .control, .shift])
        if keyCode == 53 && mods.isEmpty { return .cancel }
        if (keyCode == 51 || keyCode == 117) && mods.isEmpty { return .clear }
        guard !mods.intersection([.command, .option, .control]).isEmpty else {
            return .needsModifier
        }
        return .set(
            KeyShortcut(
                keyCode: keyCode,
                modifiers: mods,
                key: keyLabel(keyCode: keyCode, characters: characters)
            )
        )
    }

    /// The label for one key code, with the special keys named.
    static func keyLabel(keyCode: UInt32, characters: String?) -> String {
        switch keyCode {
        case 36: return "↩"
        case 48: return "⇥"
        case 49: return "Space"
        case 51: return "⌫"
        case 53: return "Esc"
        case 117: return "⌦"
        case 115: return "↖"
        case 116: return "⇞"
        case 119: return "↘"
        case 121: return "⇟"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default:
            if let characters, !characters.isEmpty {
                return characters.uppercased()
            }
            return "Key \(keyCode)"
        }
    }
}

/// Registers the listener's shortcuts with Carbon, so they work while another
/// app is in front and need no Accessibility permission. The settings own the
/// map; this controller only mirrors it into the system and reports any combo
/// macOS refuses.
@MainActor
final class KeyShortcutController: ObservableObject {
    /// The four-character code that marks this app's hot keys.
    static let signature: OSType = 0x4E504B53 // 'NPKS'

    /// Actions whose combo `RegisterEventHotKey` refused, for example because
    /// another app already holds it.
    @Published private(set) var unavailable: Set<KeyAction> = []

    private let settings: AppSettings
    private let handler: (KeyAction) -> Void
    private var hotKeys: [EventHotKeyRef] = []
    private var actionByID: [UInt32: KeyAction] = [:]
    private var eventHandler: EventHandlerRef?
    private var cancellables: Set<AnyCancellable> = []

    init(settings: AppSettings, handler: @escaping (KeyAction) -> Void) {
        self.settings = settings
        self.handler = handler
    }

    /// Starts listening and follows every change the Keys page makes. Safe to
    /// call more than once.
    func start() {
        guard eventHandler == nil else { return }
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            keyShortcutHandler,
            1,
            &type,
            pointer,
            &eventHandler
        )
        rebuild(settings.keyShortcuts)
        settings.$keyShortcuts
            .sink { [weak self] shortcuts in
                // `@Published` emits in willSet, so use the value it hands over.
                self?.rebuild(shortcuts)
            }
            .store(in: &cancellables)
    }

    func stop() {
        unregisterAll()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
        cancellables.removeAll()
        unavailable = []
    }

    fileprivate func fire(id: UInt32) {
        guard let action = actionByID[id] else { return }
        handler(action)
    }

    private func rebuild(_ shortcuts: [KeyAction: KeyShortcut]) {
        unregisterAll()
        guard eventHandler != nil else { return }
        var refused: Set<KeyAction> = []
        for (index, action) in KeyAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action], shortcut.isAllowed else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode,
                shortcut.carbonModifiers,
                EventHotKeyID(signature: Self.signature, id: id),
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeys.append(ref)
                actionByID[id] = action
            } else {
                refused.insert(action)
            }
        }
        unavailable = refused
    }

    private func unregisterAll() {
        for ref in hotKeys {
            UnregisterEventHotKey(ref)
        }
        hotKeys.removeAll()
        actionByID.removeAll()
    }
}

/// The Carbon callback. It carries the pressed hot key's id back to the main
/// actor, where the controller runs the action.
private let keyShortcutHandler: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }
    let controller = Unmanaged<KeyShortcutController>
        .fromOpaque(userData)
        .takeUnretainedValue()
    let id = hotKeyID.id
    Task { @MainActor in controller.fire(id: id) }
    return noErr
}

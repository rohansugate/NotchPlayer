import AppKit
import Combine
import SwiftUI

/// The Keys page: one row for each global shortcut. Click a shortcut, press
/// the keys you want, and the app listens for them from any app. Escape
/// cancels, Delete clears, and a combo that another row uses moves here.
struct KeysPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var shortcuts: KeyShortcutController
    @StateObject private var recorder: ShortcutRecorder

    init(settings: AppSettings, shortcuts: KeyShortcutController) {
        self.settings = settings
        self.shortcuts = shortcuts
        _recorder = StateObject(wrappedValue: ShortcutRecorder())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                PaneTitle(title: "Keys", subtitle: "Control Notch Player from any app")
                Text("Click a shortcut, then press the keys you want. Hold ⌘, ⌥ or ⌃ with the key. Press Delete to clear a shortcut, or Esc to cancel.")
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(KeyAction.allCases.enumerated()), id: \.element) { index, action in
                        if index > 0 {
                            Divider()
                                .padding(.vertical, 2)
                        }
                        KeyShortcutRow(
                            action: action,
                            settings: settings,
                            shortcuts: shortcuts,
                            recorder: recorder
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Shortcuts")
            }

            HStack(spacing: 10) {
                Button("Restore Defaults") {
                    recorder.stop()
                    settings.resetKeyShortcuts()
                }
                .disabled(settings.keyShortcuts == KeyAction.defaultShortcuts)
                .modifier(CheckFrameProbe(name: "key-restore-defaults"))

                Spacer(minLength: 8)

                Text("One shortcut runs one action. Setting a shortcut that another row uses moves it here.")
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(CheckFrameProbe(name: "keys-pane"))
        .onDisappear { recorder.stop() }
    }
}

/// One action, what it does, and its shortcut button. The shared recorder
/// listens to key presses only for the row that is waiting for its new combo.
private struct KeyShortcutRow: View {
    let action: KeyAction
    @ObservedObject var settings: AppSettings
    @ObservedObject var shortcuts: KeyShortcutController
    @ObservedObject var recorder: ShortcutRecorder

    private var shortcut: KeyShortcut? { settings.shortcut(for: action) }
    private var isUnavailable: Bool { shortcuts.unavailable.contains(action) }
    private var recording: Bool { recorder.isRecording(action) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title)
                        .font(AppTypography.interface(13, weight: .semibold))
                    Text(action.detail)
                        .font(AppTypography.interface(11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 10)

                Button {
                    recorder.toggle(action, settings: settings)
                } label: {
                    Text(recording ? "Press keys…" : shortcut?.display ?? "Not set")
                }
                .foregroundStyle(recording ? Color.accentColor : (shortcut == nil ? Color.secondary : Color.primary))
                .accessibilityLabel("Shortcut for \(action.title)")
                .accessibilityValue(recording ? "Recording" : shortcut?.display ?? "Not set")
                .modifier(ShortcutControlFrame(id: "key-shortcut-\(action.rawValue)"))

                Button {
                    recorder.stop()
                    settings.setShortcut(nil, for: action)
                } label: {
                    Image(systemName: "xmark")
                }
                .disabled(shortcut == nil)
                .help("Clear the shortcut")
                .accessibilityLabel("Clear \(action.title) shortcut")
                .modifier(ShortcutControlFrame(id: "key-clear-\(action.rawValue)", enabled: shortcut != nil))
            }

            if recording {
                Text(recorder.hint ?? "Press the new keys now.")
                    .font(AppTypography.interface(10))
                    .foregroundStyle(Color.accentColor)
                    .modifier(CheckFrameProbe(name: "key-recording-\(action.rawValue)"))
            } else if isUnavailable {
                Text("macOS did not allow this shortcut. Choose another.")
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 5)
    }
}

/// Owns the one active shortcut recorder for the Keys page. Only one row can
/// wait for keys at a time. A click anywhere in the Dashboard, except on a
/// shortcut or clear button, stops the wait.
@MainActor
final class ShortcutRecorder: ObservableObject {
    @Published private(set) var recording: KeyAction?
    @Published private(set) var hint: String?

    private var settings: AppSettings?
    private var keyMonitor: Any?
    private var clickMonitor: Any?

    func isRecording(_ action: KeyAction) -> Bool {
        recording == action
    }

    func toggle(_ action: KeyAction, settings: AppSettings) {
        if recording == action {
            stop()
        } else {
            start(action, settings: settings)
        }
    }

    func start(_ action: KeyAction, settings: AppSettings) {
        stop()
        self.settings = settings
        recording = action
        hint = nil
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            MainActor.assumeIsolated {
                self.handle(event)
            }
            return nil
        }
        clickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            MainActor.assumeIsolated {
                self.handleClick(event)
            }
            return event
        }
    }

    func stop() {
        recording = nil
        hint = nil
        settings = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }
        keyMonitor = nil
        clickMonitor = nil
    }

    /// Returns nil to swallow the key so it never reaches the app behind the
    /// Dashboard while the recorder is waiting.
    private func handle(_ event: NSEvent) {
        guard let action = recording, let settings else { return }
        let capture = KeyShortcut.capture(
            keyCode: UInt32(event.keyCode),
            flags: event.modifierFlags,
            characters: event.charactersIgnoringModifiers
        )
        switch capture {
        case .cancel:
            stop()
        case .clear:
            stop()
            settings.setShortcut(nil, for: action)
        case .needsModifier:
            hint = "Hold ⌘, ⌥ or ⌃ with the key."
            NSSound.beep()
        case .set(let shortcut):
            stop()
            settings.setShortcut(shortcut, for: action)
        }
    }

    private func handleClick(_ event: NSEvent) {
        guard recording != nil else { return }
        guard let window = event.window else {
            stop()
            return
        }
        if ShortcutControlRegistry.shared.hasControl(atWindowPoint: event.locationInWindow, in: window) {
            return
        }
        stop()
    }
}

/// The shortcut and clear buttons that are on screen. The recorder uses it to
/// tell their clicks, which the buttons handle themselves, from a click
/// somewhere else in the Dashboard.
@MainActor
final class ShortcutControlRegistry {
    static let shared = ShortcutControlRegistry()

    private struct WeakView {
        weak var view: NSView?
    }

    private var views: [String: WeakView] = [:]

    func track(_ id: String, view: NSView) {
        views[id] = WeakView(view: view)
    }

    func untrack(_ id: String, view: NSView) {
        if views[id]?.view === view {
            views.removeValue(forKey: id)
        }
    }

    func hasControl(atWindowPoint point: NSPoint, in window: NSWindow) -> Bool {
        let screenPoint = window.convertPoint(toScreen: point)
        for entry in views.values {
            guard let view = entry.view, view.window === window else { continue }
            let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
            if frame.contains(screenPoint) { return true }
        }
        return false
    }

    /// The live screen frame of one tracked control, or nil when it is off
    /// screen or gone.
    func screenFrame(for id: String, in window: NSWindow) -> CGRect? {
        guard let view = views[id]?.view, view.window === window else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

/// A transparent view behind a shortcut or clear button that registers the
/// live view, so its frame is right after scrolling, resizing or a window move.
private struct ShortcutControlReporter: NSViewRepresentable {
    let id: String

    func makeNSView(context: Context) -> ReporterView {
        ReporterView(id: id)
    }

    func updateNSView(_ view: ReporterView, context: Context) {
        if view.window != nil {
            ShortcutControlRegistry.shared.track(id, view: view)
        }
    }

    final class ReporterView: NSView {
        let id: String

        init(id: String) {
            self.id = id
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// The reporter sits behind a button: it must never swallow the press.
        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                ShortcutControlRegistry.shared.track(id, view: self)
            } else {
                ShortcutControlRegistry.shared.untrack(id, view: self)
            }
        }
    }
}

private struct ShortcutControlFrame: ViewModifier {
    let id: String
    var enabled: Bool = true

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.background(ShortcutControlReporter(id: id))
        } else {
            content
        }
    }
}

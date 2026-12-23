import AppKit
import SwiftUI

#if DEBUG
/// Where the Dashboard's controls actually landed on screen, recorded for the
/// packaged check. SwiftUI publishes element frames only to a trusted
/// accessibility client, so the check reads the frames the views themselves
/// laid out at and clicks there with a real event. Debug builds only: a
/// shipping build has no registry and no reporter.
@MainActor
enum CheckFrames {
    static var regions: [String: CGRect] = [:]
}

/// A transparent view behind a control that records its frame in screen
/// points whenever SwiftUI lays it out. It never takes a click itself.
struct CheckFrameReporter: NSViewRepresentable {
    let name: String

    func makeNSView(context: Context) -> ReporterView {
        ReporterView(name: name)
    }

    func updateNSView(_ view: ReporterView, context: Context) {
        view.report()
    }

    final class ReporterView: NSView {
        let name: String

        init(name: String) {
            self.name = name
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// The reporter sits behind a button: it must never swallow the press.
        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func layout() {
            super.layout()
            report()
        }

        private var reported: CGRect?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                // Forget the frame when the control leaves the window, so a
                // missing hint leaves no stale frame behind.
                if let reported, CheckFrames.regions[name] == reported {
                    CheckFrames.regions.removeValue(forKey: name)
                }
                reported = nil
            } else {
                report()
            }
        }

        func report() {
            guard let window, bounds.width > 0, bounds.height > 0 else { return }
            let frame = window.convertToScreen(convert(bounds, to: nil))
            reported = frame
            CheckFrames.regions[name] = frame
        }
    }
}
#endif

/// Applies a frame reporter in debug builds and nothing in release, so the
/// views that carry it need no conditional code of their own.
struct CheckFrameProbe: ViewModifier {
    let name: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DEBUG
        content.background(CheckFrameReporter(name: name))
        #else
        content
        #endif
    }
}

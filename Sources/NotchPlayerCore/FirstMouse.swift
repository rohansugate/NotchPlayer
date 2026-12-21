import AppKit
import SwiftUI

/// Buttons on a non-activating panel only receive the click that brings the
/// window forward when their view opts into first-mouse delivery.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

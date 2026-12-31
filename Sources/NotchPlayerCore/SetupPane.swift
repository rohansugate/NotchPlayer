import AppKit
import SwiftUI

/// The Setup page: the two kinds of permission Notch Player asks macOS for,
/// the current state of each, and a way to the right System Settings pane.
/// The states come from the running controllers; opening this page never
/// starts an audio tap and never asks for access by itself.
struct SetupPane: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var settings: AppSettings
    @ObservedObject var sound: SoundEqualizer
    @ObservedObject var beatGlow: BeatGlowController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                PaneTitle(
                    title: "Setup",
                    subtitle: "What Notch Player is allowed to do"
                )
                Text("A rebuild with the same certificate keeps access; a new certificate asks once.")
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    PermissionRow(
                        name: "Music",
                        readout: musicAccess,
                        settingsURL: .automation
                    )
                    Divider()
                    PermissionRow(
                        name: "Spotify",
                        readout: spotifyAccess,
                        settingsURL: .automation
                    )
                    Divider()
                    PermissionRow(
                        name: "Amazon Music",
                        readout: amazonAccess,
                        settingsURL: nil
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Control access")
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    PermissionRow(
                        name: "Beat Glow",
                        readout: beatGlowAccess,
                        settingsURL: .systemAudio,
                        retry: retryIfNeeded(beatGlowAccess.state) { beatGlow.retry() }
                    )
                    Divider()
                    PermissionRow(
                        name: "Equalizer",
                        readout: equalizerAccess,
                        settingsURL: .systemAudio,
                        retry: retryIfNeeded(equalizerAccess.state) { sound.retry() }
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "System audio")
            }

        }
    }

    /// Control access is the Automation permission. A successful read (even
    /// with nothing playing) proves it; the denied markers and a read that
    /// never answered are the two ways macOS says it is not settled.
    private var musicAccess: AccessReadout {
        controlAccess(player.control(for: .music), name: "Music")
    }

    private var spotifyAccess: AccessReadout {
        controlAccess(player.control(for: .spotify), name: "Spotify")
    }

    /// Amazon Music has no AppleScript dictionary, so there is no Automation
    /// permission to grant. Notch Player reads it through macOS Now Playing.
    private var amazonAccess: AccessReadout {
        switch player.control(for: .amazon) {
        case .notRunning:
            return AccessReadout(.notOpen, "Open Amazon Music to check its access.")
        case .notChecked:
            return AccessReadout(.notChecked, "Notch Player has not read Amazon Music yet.")
        case .waiting:
            return AccessReadout(.waiting, "macOS has not answered yet.")
        case .allowed, .needsPermission:
            return AccessReadout(.allowed, "Notch Player can see what Amazon Music plays through macOS Now Playing. It needs no permission.")
        }
    }

    private func controlAccess(_ access: ControlAccess, name: String) -> AccessReadout {
        switch access {
        case .allowed:
            return AccessReadout(.allowed, "Notch Player can see what \(name) plays, and press play, pause or skip.")
        case .needsPermission:
            return AccessReadout(.needsPermission, "Open System Settings, then allow Notch Player to control \(name).")
        case .waiting:
            return AccessReadout(.waiting, "macOS has not answered yet. If a permission prompt is open, answer it.")
        case .notChecked:
            return AccessReadout(.notChecked, "Notch Player has not read \(name) yet.")
        case .notRunning:
            return AccessReadout(.notOpen, "Open \(name) to check its control access.")
        }
    }

    /// System audio is one macOS permission shared by Beat Glow and the
    /// equalizer, but each feature proves it separately: only the feature that
    /// is on and has heard a player can report the answer.
    private var beatGlowAccess: AccessReadout {
        guard settings.beatGlowEnabled else {
            return AccessReadout(.notChecked, "Beat Glow is off. Switch it on to test its audio access.")
        }
        switch beatGlow.status {
        case .off:
            return AccessReadout(.notChecked, "Switch Beat Glow on to test its audio access.")
        case .starting:
            return AccessReadout(.checking, "The audio check is starting.")
        case .waiting:
            return AccessReadout(.notChecked, "Waiting for a song. Start Music, Spotify or Amazon Music to test.")
        case .running(let apps):
            return AccessReadout(.allowed, "Listening to \(apps) to follow the beat. Audio is read in memory, never recorded.")
        case .noAudioPermission:
            return AccessReadout(.needsPermission, "Open System Settings, then allow Notch Player under Screen & System Audio Recording.")
        case .failed(let message):
            return AccessReadout(.failed, message)
        }
    }

    private var equalizerAccess: AccessReadout {
        guard settings.equalizerEnabled else {
            return AccessReadout(.notChecked, "The equalizer is off. Switch it on to test its audio access.")
        }
        switch sound.status {
        case .off:
            return AccessReadout(.notChecked, "Switch the equalizer on to test its audio access.")
        case .starting:
            return AccessReadout(.checking, "The audio check is starting.")
        case .waiting:
            return AccessReadout(.notChecked, "Waiting for a song. Start Music, Spotify or Amazon Music to test.")
        case .running(let apps):
            return AccessReadout(.allowed, "Listening to \(apps) to shape the sound. Audio is filtered in memory, never recorded.")
        case .noAudioPermission:
            return AccessReadout(.needsPermission, "Open System Settings, then allow Notch Player under Screen & System Audio Recording.")
        case .failed(let message):
            return AccessReadout(.failed, message)
        }
    }

    /// A denied or failed tap does not retry on its own, so the page offers
    /// the same fresh check the feature pages do. The other states need no
    /// action: allowed is settled, and not-checked is waiting for a player.
    private func retryIfNeeded(_ state: SetupState, action: @escaping () -> Void) -> (() -> Void)? {
        switch state {
        case .needsPermission, .failed:
            return action
        default:
            return nil
        }
    }
}

/// The System Settings pane each row opens. Control access lives under
/// Automation; audio capture lives under Screen & System Audio Recording.
private enum PrivacyPaneLink: String {
    case automation = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
    case systemAudio = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
}

/// One row's short state and the sentence that explains it.
private struct AccessReadout {
    let state: SetupState
    let detail: String

    init(_ state: SetupState, _ detail: String) {
        self.state = state
        self.detail = detail
    }
}

/// One permission, the state macOS last reported, and the buttons that open
/// the pane where the user can change it or ask for a fresh check.
private struct PermissionRow: View {
    let name: String
    let readout: AccessReadout
    let settingsURL: PrivacyPaneLink?
    var retry: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: readout.state.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(readout.state.tint)
                .frame(width: 16, height: 16)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(name)
                        .font(AppTypography.interface(13, weight: .semibold))
                    Text(readout.state.title)
                        .font(AppTypography.interface(10, weight: .medium))
                        .foregroundStyle(readout.state.tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(readout.state.tint.opacity(0.12)))
                }
                Text(readout.detail)
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            VStack(alignment: .trailing, spacing: 8) {
                if let settingsURL, let url = URL(string: settingsURL.rawValue) {
                    Button("Open System Settings…") {
                        NSWorkspace.shared.open(url)
                    }
                    .accessibilityLabel("Open System Settings for \(name)")
                }

                if let retry {
                    Button("Check Again", action: retry)
                        .accessibilityLabel("Check \(name) access again")
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// The state one row can show. It says whether the user has to do something,
/// not why a tap failed: the feature pages keep the full error.
private enum SetupState {
    case allowed
    case needsPermission
    case waiting
    case checking
    case notChecked
    case notOpen
    case failed

    var title: String {
        switch self {
        case .allowed: return "Allowed"
        case .needsPermission: return "Needs permission"
        case .waiting: return "Waiting for macOS"
        case .checking: return "Checking"
        case .notChecked: return "Not checked yet"
        case .notOpen: return "App not open"
        case .failed: return "Not working"
        }
    }

    var symbol: String {
        switch self {
        case .allowed: return "checkmark.circle.fill"
        case .needsPermission, .waiting: return "exclamationmark.circle.fill"
        case .checking: return "arrow.triangle.2.circlepath"
        case .notChecked, .notOpen: return "circle.dashed"
        case .failed: return "xmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .allowed: return .green
        case .needsPermission, .waiting: return .orange
        case .checking, .notChecked, .notOpen: return .secondary
        case .failed: return .red
        }
    }
}

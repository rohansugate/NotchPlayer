import Combine
import CoreAudio
import Foundation
import SwiftUI

/// How headphones show in the open player: a small model that turns round, or
/// a plain headphones icon. The island moment always turns.
enum HeadphonePlayerStyle: String, CaseIterable, Identifiable {
    case turning, icon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .turning: return "360°"
        case .icon: return "Icon"
        }
    }

    var detail: String {
        switch self {
        case .turning: return "The model turns"
        case .icon: return "A plain headphones icon"
        }
    }
}

/// One set of headphones, named as the Mac's sound output names it.
struct HeadphonesDevice: Equatable {
    let name: String
    var battery: Int?
    /// False for wired headphones, which have no battery to show.
    var wireless: Bool = true

    /// The line under the name in the island moment and on the page.
    var statusText: String {
        if let battery { return "Battery \(battery)%" }
        return wireless ? "Battery level unknown" : "Connected"
    }
}

/// One connection, announced once when headphones appear on the sound output.
/// A later battery reading keeps the same id, so the island does not restart
/// the moment just because the battery arrived.
struct HeadphonesConnectionEvent: Equatable, Identifiable {
    let id: UUID
    var device: HeadphonesDevice

    init(id: UUID = UUID(), device: HeadphonesDevice) {
        self.id = id
        self.device = device
    }
}

/// Tells headphones from speakers. The Mac's sound output only gives a name
/// and a transport, so this reads both.
enum HeadphonesClassifier {
    private static let headphoneWords = [
        "headphone", "airpod", "earpod", "earphone", "beats", "bud", "headset",
        "wh-", "wf-", "quietcomfort", "momentum", "freebuds", "jabra", "elite",
        "soundcore", "skullcandy", "crusher", "sennheiser", "bose", "sony"
    ]
    private static let speakerWords = [
        "speaker", "homepod", "soundbar", "sound bar", "boombox", "partybox",
        "tv", "display", "monitor", "charge", "flip"
    ]

    static func isHeadphones(name: String, transport: UInt32) -> Bool {
        let lower = name.lowercased()
        if speakerWords.contains(where: { lower.contains($0) }) { return false }
        if headphoneWords.contains(where: { lower.contains($0) }) { return true }
        // Most other Bluetooth outputs are a pair of headphones. Known
        // speakers were filtered out above.
        return transport == kAudioDeviceTransportTypeBluetooth
    }
}

/// A connected headphone found in `system_profiler`'s Bluetooth list.
struct BluetoothHeadphones: Equatable {
    let name: String
    let model: String
    let battery: Int?
}

/// Reads the Bluetooth battery list that macOS keeps. AirPods report each
/// earbud and the case; the lower earbud is the one that runs out first, so
/// that is the number the island shows. The case is never used as the battery.
enum HeadphonesBluetooth {
    private static let models: [String: String] = [
        "0x2002": "AirPods (1st generation)",
        "0x200f": "AirPods (2nd generation)",
        "0x200e": "AirPods Pro",
        "0x2013": "AirPods (3rd generation)",
        "0x2014": "AirPods Pro",
        "0x2036": "AirPods Pro",
        "0x200d": "AirPods Max",
        "0x201b": "AirPods (4th generation)",
        "0x201c": "AirPods (4th generation)"
    ]

    static func modelName(productID: String?) -> String? {
        guard let productID else { return nil }
        return models[productID.lowercased()]
    }

    /// Parses `system_profiler SPBluetoothDataType -json`. A renamed pair of
    /// AirPods is still found by its vendor and kind, not by its name.
    static func parse(_ data: Data, preferName: String? = nil) -> BluetoothHeadphones? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else {
            return nil
        }
        var found: [BluetoothHeadphones] = []
        for section in sections {
            guard let connected = section["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, raw) in entry {
                    guard let info = raw as? [String: Any], isHeadphones(info) else { continue }
                    let model = modelName(productID: string(info["device_productID"])) ?? name
                    found.append(
                        BluetoothHeadphones(
                            name: name,
                            model: model,
                            battery: batteryPercent(in: info)
                        )
                    )
                }
            }
        }
        guard !found.isEmpty else { return nil }
        if let preferName {
            let wanted = preferName.lowercased()
            if let match = found.first(where: {
                $0.name.lowercased() == wanted
                    || $0.model.lowercased() == wanted
                    || wanted.contains($0.name.lowercased())
            }) {
                return match
            }
        }
        return found[0]
    }

    /// Runs `system_profiler` off the main thread and returns the battery for
    /// the connected headphones. Returns nil when no battery is reported.
    static func readBattery(preferName: String? = nil) -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parse(data, preferName: preferName)?.battery
    }

    private static func isHeadphones(_ info: [String: Any]) -> Bool {
        let minor = string(info["device_minorType"])?.lowercased() ?? ""
        if ["headphones", "headset", "earbuds"].contains(minor) { return true }
        let vendor = string(info["device_vendorID"])?.lowercased() ?? ""
        if vendor.hasPrefix("0x004c"),
           modelName(productID: string(info["device_productID"])) != nil {
            return true
        }
        return false
    }

    private static func batteryPercent(in info: [String: Any]) -> Int? {
        let left = percent(info["device_batteryLevelLeft"])
        let right = percent(info["device_batteryLevelRight"])
        if let left, let right { return min(left, right) }
        if let left { return left }
        if let right { return right }
        if let main = percent(info["device_batteryLevelMain"]) { return main }
        return percent(info["device_batteryLevel"])
    }

    /// Reads a percentage written as "85%", "97 %" or with a no-break space.
    static func percent(_ raw: Any?) -> Int? {
        guard let raw else { return nil }
        let text = (raw as? String) ?? "\(raw)"
        let digits = text.filter { $0.isNumber }
        guard !digits.isEmpty, let value = Int(digits) else { return nil }
        return min(max(value, 0), 100)
    }

    private static func string(_ raw: Any?) -> String? {
        if let text = raw as? String { return text }
        return nil
    }
}

/// The headphones icon shared by the Headphones page, the island moment and
/// the open player. In 360° mode it turns round the vertical axis.
struct HeadphonesArt: View {
    let turning: Bool
    var size: CGFloat = 24
    var tint: Color = .primary

    var body: some View {
        Group {
            if turning {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    let cycle = context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 3.6)
                    let angle = cycle / 3.6 * 360
                    glyph
                        .rotation3DEffect(
                            .degrees(angle),
                            axis: (x: 0, y: 1, z: 0),
                            perspective: 0.6
                        )
                }
            } else {
                glyph
            }
        }
        .frame(width: size, height: size)
    }

    private var glyph: some View {
        Image(systemName: "headphones")
            .font(.system(size: size * 0.72, weight: .medium))
            .foregroundStyle(tint)
            .accessibilityLabel("Headphones")
    }
}

/// Watches the Mac's default sound output for headphones. It reads the output
/// name and transport with CoreAudio, and the battery from the Bluetooth list
/// only when wireless headphones connect. Everything stays on this Mac.
@MainActor
final class HeadphonesMonitor: ObservableObject {
    @Published private(set) var device: HeadphonesDevice?
    /// The latest connection, nil before the first one or after a disconnect.
    @Published private(set) var connectionEvent: HeadphonesConnectionEvent?

    private var started = false
    private var listener: AudioObjectPropertyListenerBlock?
    private var batteryLookup: String?

    func start() {
        guard !started else { return }
        started = true
        installListener()
        // A pair already connected at launch stays quiet: only a new
        // connection shows the island moment.
        refresh(announce: false)
    }

    func stop() {
        guard started else { return }
        started = false
        if let listener {
            var address = EqualizerAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectRemovePropertyListenerBlock(
                EqualizerAudio.system,
                &address,
                DispatchQueue.main,
                listener
            )
        }
        listener = nil
    }

    /// Reads the current output again. A new pair of headphones announces a
    /// connection event; a change to speakers clears the device.
    private func refresh(announce: Bool = true) {
        guard let output = Self.currentOutput(),
              HeadphonesClassifier.isHeadphones(name: output.name, transport: output.transport) else {
            apply(nil, announce: announce)
            return
        }
        let next = HeadphonesDevice(
            name: output.name,
            battery: nil,
            wireless: output.transport == kAudioDeviceTransportTypeBluetooth
        )
        apply(next, announce: announce)
    }

    #if DEBUG
    /// Drives the same path the CoreAudio listener uses, without real
    /// headphones, so the checks can test connection and battery changes.
    func simulate(_ next: HeadphonesDevice?, announce: Bool = true) {
        apply(next, announce: announce)
    }
    #endif

    private func apply(_ next: HeadphonesDevice?, announce: Bool) {
        guard let next else {
            device = nil
            connectionEvent = nil
            batteryLookup = nil
            return
        }
        if let current = device, current.name == next.name {
            var updated = current
            if let battery = next.battery { updated.battery = battery }
            updated.wireless = next.wireless
            if updated != current { device = updated }
            if var event = connectionEvent, event.device != updated {
                event.device = updated
                connectionEvent = event
            }
            return
        }

        device = next
        connectionEvent = announce ? HeadphonesConnectionEvent(device: next) : nil
        if started, next.wireless, next.battery == nil {
            loadBattery(for: next.name)
        }
    }

    private func setBattery(_ battery: Int?, for name: String) {
        guard let battery, var current = device, current.name == name else { return }
        current.battery = battery
        device = current
        if var event = connectionEvent, event.device.name == name {
            event.device = current
            connectionEvent = event
        }
    }

    private func loadBattery(for name: String) {
        guard batteryLookup != name else { return }
        batteryLookup = name
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let battery = HeadphonesBluetooth.readBattery(preferName: name)
            DispatchQueue.main.async {
                guard let self else { return }
                if self.batteryLookup == name { self.batteryLookup = nil }
                self.setBattery(battery, for: name)
            }
        }
    }

    private func installListener() {
        var address = EqualizerAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.refresh()
            }
        }
        let status = AudioObjectAddPropertyListenerBlock(
            EqualizerAudio.system,
            &address,
            DispatchQueue.main,
            block
        )
        guard status == noErr else { return }
        listener = block
    }

    /// The default output's name and transport, or nil when there is none.
    private static func currentOutput() -> (name: String, transport: UInt32)? {
        guard let device = try? EqualizerAudio.defaultOutputDevice() else { return nil }
        var nameAddress = EqualizerAudio.address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let nameStatus = AudioObjectGetPropertyData(
            device,
            &nameAddress,
            0,
            nil,
            &nameSize,
            &name
        )
        guard nameStatus == noErr, let name else { return nil }
        let deviceName = name.takeRetainedValue() as String

        var transportAddress = EqualizerAudio.address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var transportSize = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(
            device,
            &transportAddress,
            0,
            nil,
            &transportSize,
            &transport
        )
        return (deviceName, transport)
    }
}

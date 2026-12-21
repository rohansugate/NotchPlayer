import CoreAudio
import Foundation

/// Errors and HAL property helpers used by `SoundEqualizer`. Kept beside the
/// controller so the process-tap setup can be read without the DSP.
enum EqualizerAudioError: LocalizedError {
    case noOutputDevice
    case noOutputUID
    case unavailable
    case aggregateNotReady
    case tap(OSStatus)
    case aggregate(OSStatus)
    case ioProc(OSStatus)
    case deviceStart(OSStatus)
    case unsupportedFormat(String)

    var errorDescription: String? {
        switch self {
        case .noOutputDevice:
            return "No audio output device is available."
        case .noOutputUID:
            return "The current output device has no identifier."
        case .unavailable:
            return "This version of macOS cannot tap another app's audio. macOS 14.2 or newer is needed."
        case .aggregateNotReady:
            return "The output device did not become ready for the equalizer."
        case .tap(let status):
            return "macOS would not create the audio tap (error \(status))."
        case .aggregate(let status):
            return "macOS would not create the equalizer output (error \(status))."
        case .ioProc(let status):
            return "macOS would not connect the equalizer (error \(status))."
        case .deviceStart(let status):
            return "The equalizer could not start (error \(status))."
        case .unsupportedFormat(let detail):
            return "This output is not a supported stereo format (\(detail))."
        }
    }
}

enum EqualizerAudio {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func defaultOutputDevice() throws -> AudioDeviceID {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(system, &address, 0, nil, &size, &device)
        guard status == noErr, device != AudioDeviceID(kAudioObjectUnknown) else {
            throw EqualizerAudioError.noOutputDevice
        }
        return device
    }

    static func deviceUID(_ device: AudioDeviceID) throws -> String {
        var address = address(kAudioDevicePropertyDeviceUID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        guard status == noErr, let value else {
            throw EqualizerAudioError.noOutputUID
        }
        return value.takeRetainedValue() as String
    }

    static func processObject(for pid: pid_t) -> AudioObjectID? {
        var address = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var process = AudioObjectID(kAudioObjectUnknown)
        var pidValue = pid
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            system,
            &address,
            UInt32(MemoryLayout<pid_t>.size),
            &pidValue,
            &size,
            &process
        )
        guard status == noErr, process != AudioObjectID(kAudioObjectUnknown) else {
            return nil
        }
        return process
    }

    @available(macOS 14.2, *)
    static func tapFormat(_ tap: AudioObjectID) throws -> AudioStreamBasicDescription {
        var address = address(kAudioTapPropertyFormat)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format)
        guard status == noErr else {
            throw EqualizerAudioError.unsupportedFormat("the tap format could not be read")
        }
        return format
    }

    /// Creating an aggregate returns before it is ready; starting an IOProc
    /// against it too early yields a silent stream without an error. The
    /// controller polls this without blocking the main thread.
    static func isAlive(_ device: AudioDeviceID) -> Bool {
        guard device != AudioObjectID(kAudioObjectUnknown) else { return false }
        var address = address(kAudioDevicePropertyDeviceIsAlive)
        var alive: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &alive)
        return status == noErr && alive != 0
    }

    static func inputStreamCount(_ device: AudioDeviceID) -> Int {
        var address = address(
            kAudioDevicePropertyStreams,
            scope: kAudioObjectPropertyScopeInput
        )
        var size: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size)
        guard status == noErr else { return 0 }
        return Int(size) / MemoryLayout<AudioStreamID>.size
    }

    /// Switches off every input stream ahead of the tap for this IOProc, so a
    /// duplex interface's microphones are not pulled (or lit) just because the
    /// equalizer is on. The callback still sees their buffers, which is why the
    /// renderer also offsets to the trailing tap buffers.
    static func enableOnlyTapInputStreams(
        device: AudioDeviceID,
        ioProc: AudioDeviceIOProcID,
        firstTapStream: Int
    ) {
        let count = inputStreamCount(device)
        guard count > 0 else { return }
        let usageSize = MemoryLayout<AudioHardwareIOProcStreamUsage>.size
            + max(0, count - 1) * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: usageSize,
            alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment
        )
        defer { raw.deallocate() }
        let usage = raw.bindMemory(to: AudioHardwareIOProcStreamUsage.self, capacity: 1)
        usage.pointee.mIOProc = unsafeBitCast(ioProc, to: UnsafeMutableRawPointer.self)
        usage.pointee.mNumberStreams = UInt32(count)
        let offset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn) ?? 0
        let flags = (raw + offset).bindMemory(to: UInt32.self, capacity: count)
        for index in 0..<count {
            flags[index] = index >= firstTapStream ? 1 : 0
        }
        var address = address(
            kAudioDevicePropertyIOProcStreamUsage,
            scope: kAudioObjectPropertyScopeInput
        )
        _ = AudioObjectSetPropertyData(
            device,
            &address,
            0,
            nil,
            UInt32(usageSize),
            raw
        )
    }

    static func outputFormat(_ device: AudioDeviceID) throws -> AudioStreamBasicDescription {
        var address = address(
            kAudioDevicePropertyStreamFormat,
            scope: kAudioObjectPropertyScopeOutput
        )
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &format)
        guard status == noErr else {
            throw EqualizerAudioError.unsupportedFormat("the output format could not be read")
        }
        return format
    }

    static func isStereoFloat(_ format: AudioStreamBasicDescription) -> Bool {
        format.mFormatID == kAudioFormatLinearPCM
            && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
            && format.mBitsPerChannel == 32
            && format.mChannelsPerFrame == 2
    }

    static func isInterleaved(_ format: AudioStreamBasicDescription) -> Bool {
        format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
    }
}

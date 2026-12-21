import Foundation
import os

/// What one frame of the glow is driven by: the smoothed loudness and the
/// flare a beat puts on top of it.
struct BeatFrame: Equatable {
    /// The light's strength, 0 to 1. Silence keeps a low, steady glow.
    let level: Double
    /// A short flare after a beat or a style change, 0 to 1.
    let beat: Double
}

/// The pictures drawn at 45 to 60 frames a second, kept apart from the audio
/// tap: the callback writes the loudest peak of each buffer, the views read a
/// time-based envelope. Nothing here touches AppKit or Core Audio objects.
///
/// A frame belongs to a 60 Hz bucket, not to one view's render time. Every
/// display showing Beat Glow reads the same bucket's frame, so a flash lands
/// on all of them and their light cannot drift apart.
final class BeatSignal: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var pendingPeak: Float = 0
    private var pendingBass: Float = 0
    private var signalSeen = false

    private var energy: Double = 0
    private var low: Double = 0
    private var previousLow: Double = 0
    private var flare: Double = 0
    private var flash: Double = 0
    private var lastHit: TimeInterval = -1
    private var lastTime: TimeInterval = -1
    private var lastBucket = Int.min
    private var frame = BeatFrame(level: BeatGlowLook.resting, beat: 0)

    /// Called on the audio thread. A failed lock drops the sample rather than
    /// making the real-time callback wait for the next display frame.
    func ingest(peak: Float, bass: Float) {
        if os_unfair_lock_trylock(&lock) {
            pendingPeak = max(pendingPeak, peak)
            pendingBass = max(pendingBass, bass)
            if peak > 0.0005 { signalSeen = true }
            os_unfair_lock_unlock(&lock)
        }
    }

    /// Whether the tap delivered any sound since the last call. The listener's
    /// monitor uses this to tell a quiet track from a denied permission.
    func consumeSignal() -> Bool {
        os_unfair_lock_lock(&lock)
        let seen = signalSeen
        signalSeen = false
        os_unfair_lock_unlock(&lock)
        return seen
    }

    /// A style change freezes the screen for a moment: the picker says the
    /// light flashes, and this makes that true even in a silent room.
    func triggerFlash() {
        os_unfair_lock_lock(&lock)
        flash = 1
        os_unfair_lock_unlock(&lock)
    }

    /// One display frame's worth of light. The bucket guard comes before the
    /// pending values are read: a second view in the same bucket must get the
    /// frame the first one made, not consume the next beat and discard it.
    func sample(at time: TimeInterval) -> BeatFrame {
        let bucket = Int(floor(time * 60))
        guard bucket != lastBucket else { return frame }

        os_unfair_lock_lock(&lock)
        let peak = pendingPeak
        let bass = pendingBass
        let flashAtRead = flash
        pendingPeak = 0
        pendingBass = 0
        flash = 0
        os_unfair_lock_unlock(&lock)

        lastBucket = bucket
        // The envelope is time-based, so a dropped frame does not change how
        // far a beat has faded. A long gap is capped rather than jumping.
        let step = lastTime < 0 ? 1.0 / 60.0 : min(max(time - lastTime, 0), 0.1)
        lastTime = time

        let target = min(1, pow(max(Double(peak), 0), 0.6) * 1.2)
        let rise = 1 - exp(-step / 0.03)
        let fall = 1 - exp(-step / 0.26)
        energy += (target - energy) * (target > energy ? rise : fall)

        // Bass is what a kick lands on. A rise over the running low level is
        // one beat; the refractory gap stops one kick flaring twice.
        let bassTarget = min(1, Double(bass) * 3.4)
        let lowRise = 1 - exp(-step / 0.018)
        let lowFall = 1 - exp(-step / 0.15)
        let rising = bassTarget > 0.20 && bassTarget > previousLow + 0.07
            && time - lastHit > 0.14
        previousLow = low
        low += (bassTarget - low) * (bassTarget > low ? lowRise : lowFall)
        if rising {
            flare = 1
            lastHit = time
        } else {
            flare *= exp(-step / 0.19)
        }

        flash = max(flashAtRead, flash) * exp(-step / 0.30)
        let beat = max(flare, flash)
        frame = BeatFrame(
            level: min(1, BeatGlowLook.resting + (1 - BeatGlowLook.resting) * max(energy, beat) + flash * 0.12),
            beat: beat
        )
        return frame
    }
}

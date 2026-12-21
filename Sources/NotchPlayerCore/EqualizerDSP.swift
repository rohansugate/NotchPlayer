import CoreAudio
import Foundation
import os

/// The five peaking biquads and the real-time render path. It owns no HAL
/// objects, so it can be measured without touching system audio.
final class EqualizerDSP {
    struct Coefficients: Equatable {
        var b0: Float = 1
        var b1: Float = 0
        var b2: Float = 0
        var a1: Float = 0
        var a2: Float = 0
    }

    private struct Biquad {
        var z1: Float = 0
        var z2: Float = 0
    }

    /// One lock for the coefficient handoff. `trylock` is used from the audio
    /// callback so a main-thread update can never block the render thread.
    private var signalLock = os_unfair_lock_s()
    private var coefficientLock = os_unfair_lock_s()
    private var renderLock = os_unfair_lock_s()
    private var signalSeen = false
    private var renderCalls: UInt64 = 0
    private var coefficients = Array(
        repeating: Coefficients(),
        count: EqualizerBand.allCases.count
    )
    private var preamp: Float = 1
    private var filters = Array(
        repeating: Biquad(),
        count: EqualizerBand.allCases.count * 2
    )
    private let inputInterleaved: Bool
    private let outputInterleaved: Bool
    /// A duplex output device contributes its own input streams ahead of the
    /// tap. The tap's buffers are the trailing ones.
    private let inputBufferOffset: Int

    init(
        sampleRate: Double,
        inputInterleaved: Bool,
        outputInterleaved: Bool,
        inputBufferOffset: Int
    ) {
        self.sampleRate = sampleRate
        self.inputInterleaved = inputInterleaved
        self.outputInterleaved = outputInterleaved
        self.inputBufferOffset = inputBufferOffset
    }

    let sampleRate: Double

    func update(gains: [Double], preampDB: Double) {
        let next = EqualizerBand.allCases.map { band in
            let gain = gains.indices.contains(band.rawValue) ? gains[band.rawValue] : 0
            return Self.coefficients(
                frequency: band.frequency,
                gainDB: gain,
                sampleRate: sampleRate
            )
        }
        let linear = Float(pow(10, preampDB / 20))
        os_unfair_lock_lock(&coefficientLock)
        coefficients = next
        preamp = linear
        os_unfair_lock_unlock(&coefficientLock)
    }

    /// A peaking biquad: the five gains stay independent enough to be useful
    /// without a crossover network. Q is deliberately gentle so neighbouring
    /// bands overlap rather than leave holes in the spectrum.
    static func coefficients(frequency: Double, gainDB: Double, sampleRate: Double) -> Coefficients {
        guard sampleRate > 0, frequency > 0, frequency < sampleRate / 2, gainDB.isFinite else {
            return Coefficients()
        }
        let q = 1.0
        let a = pow(10, gainDB / 40)
        let omega = 2 * Double.pi * frequency / sampleRate
        let alpha = sin(omega) / (2 * q)
        let cosine = cos(omega)
        let a0 = 1 + alpha / a
        return Coefficients(
            b0: Float((1 + alpha * a) / a0),
            b1: Float((-2 * cosine) / a0),
            b2: Float((1 - alpha * a) / a0),
            a1: Float((-2 * cosine) / a0),
            a2: Float((1 - alpha / a) / a0)
        )
    }

    /// The permission probe: read the tap's frames, silence the aggregate's
    /// output, and report whether real samples arrived. The tap is unmuted in
    /// this phase, so the player's own audio keeps playing even if macOS never
    /// grants capture consent.
    func renderProbe(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>) {
        noteRenderCall()
        let inputList = UnsafeMutableAudioBufferListPointer(
            UnsafeMutablePointer(mutating: input)
        )
        silence(output)
        let inputCount = inputInterleaved ? 1 : 2
        let inputStart = max(0, inputBufferOffset)
        guard inputStart + inputCount <= inputList.count else { return }
        if scanPeak(inputList, inputStart: inputStart) > 0.00001 {
            markSignal()
        }
    }

    private func scanPeak(_ inputList: UnsafeMutableAudioBufferListPointer, inputStart: Int) -> Float {
        let frames: Int
        if inputInterleaved {
            frames = Int(inputList[inputStart].mDataByteSize) / 8
        } else {
            frames = Int(inputList[inputStart].mDataByteSize) / 4
        }
        guard frames > 0 else { return 0 }
        var peak: Float = 0
        if inputInterleaved {
            guard let raw = inputList[inputStart].mData else { return 0 }
            let samples = raw.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                peak = max(peak, max(abs(samples[frame * 2]), abs(samples[frame * 2 + 1])))
            }
        } else {
            guard let rawL = inputList[inputStart].mData,
                  let rawR = inputList[inputStart + 1].mData else { return 0 }
            let left = rawL.assumingMemoryBound(to: Float.self)
            let right = rawR.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                peak = max(peak, max(abs(left[frame]), abs(right[frame])))
            }
        }
        return peak
    }

    private func silence(_ output: UnsafeMutablePointer<AudioBufferList>) {
        let outputList = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputList {
            guard let data = buffer.mData else { continue }
            memset(data, 0, Int(buffer.mDataByteSize))
        }
    }

    func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>) {
        noteRenderCall()
        let inputList = UnsafeMutableAudioBufferListPointer(
            UnsafeMutablePointer(mutating: input)
        )
        let outputList = UnsafeMutableAudioBufferListPointer(output)
        let inputCount = inputInterleaved ? 1 : 2
        let outputCount = outputInterleaved ? 1 : 2
        let inputStart = max(0, inputBufferOffset)
        guard inputStart + inputCount <= inputList.count,
              outputList.count >= outputCount else { return }

        let inputFrameBytes = 4 * (inputInterleaved ? 2 : 1)
        let outputFrameBytes = 4 * (outputInterleaved ? 2 : 1)
        let inputFrames = Int(inputList[inputStart].mDataByteSize) / inputFrameBytes
        let outputFrames = Int(outputList[0].mDataByteSize) / outputFrameBytes
        let frames = min(inputFrames, outputFrames)
        guard frames > 0 else { return }

        os_unfair_lock_lock(&coefficientLock)
        let current = coefficients
        let gain = preamp
        os_unfair_lock_unlock(&coefficientLock)

        var peak: Float = 0
        switch (inputInterleaved, outputInterleaved) {
        case (false, false):
            guard let rawInL = inputList[inputStart].mData,
                  let rawInR = inputList[inputStart + 1].mData,
                  let rawOutL = outputList[0].mData,
                  let rawOutR = outputList[1].mData else { return }
            let inL = rawInL.assumingMemoryBound(to: Float.self)
            let inR = rawInR.assumingMemoryBound(to: Float.self)
            let outL = rawOutL.assumingMemoryBound(to: Float.self)
            let outR = rawOutR.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                let left = inL[frame]
                let right = inR[frame]
                peak = max(peak, max(abs(left), abs(right)))
                outL[frame] = process(left, channel: 0, coefficients: current, preamp: gain)
                outR[frame] = process(right, channel: 1, coefficients: current, preamp: gain)
            }

        case (true, true):
            guard let rawIn = inputList[inputStart].mData, let rawOut = outputList[0].mData else { return }
            let inputSamples = rawIn.assumingMemoryBound(to: Float.self)
            let outputSamples = rawOut.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                let left = inputSamples[frame * 2]
                let right = inputSamples[frame * 2 + 1]
                peak = max(peak, max(abs(left), abs(right)))
                outputSamples[frame * 2] = process(left, channel: 0, coefficients: current, preamp: gain)
                outputSamples[frame * 2 + 1] = process(right, channel: 1, coefficients: current, preamp: gain)
            }

        case (false, true):
            guard let rawInL = inputList[inputStart].mData,
                  let rawInR = inputList[inputStart + 1].mData,
                  let rawOut = outputList[0].mData else { return }
            let inL = rawInL.assumingMemoryBound(to: Float.self)
            let inR = rawInR.assumingMemoryBound(to: Float.self)
            let out = rawOut.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                let left = inL[frame]
                let right = inR[frame]
                peak = max(peak, max(abs(left), abs(right)))
                out[frame * 2] = process(left, channel: 0, coefficients: current, preamp: gain)
                out[frame * 2 + 1] = process(right, channel: 1, coefficients: current, preamp: gain)
            }

        case (true, false):
            guard let rawIn = inputList[inputStart].mData,
                  let rawOutL = outputList[0].mData,
                  let rawOutR = outputList[1].mData else { return }
            let inputSamples = rawIn.assumingMemoryBound(to: Float.self)
            let outL = rawOutL.assumingMemoryBound(to: Float.self)
            let outR = rawOutR.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                let left = inputSamples[frame * 2]
                let right = inputSamples[frame * 2 + 1]
                peak = max(peak, max(abs(left), abs(right)))
                outL[frame] = process(left, channel: 0, coefficients: current, preamp: gain)
                outR[frame] = process(right, channel: 1, coefficients: current, preamp: gain)
            }
        }

        if peak > 0.00001 {
            markSignal()
        }
    }

    private func process(
        _ sample: Float,
        channel: Int,
        coefficients: [Coefficients],
        preamp: Float
    ) -> Float {
        var value = sample * preamp
        for band in 0..<min(coefficients.count, EqualizerBand.allCases.count) {
            let coefficient = coefficients[band]
            let index = channel * EqualizerBand.allCases.count + band
            let output = coefficient.b0 * value + filters[index].z1
            filters[index].z1 = coefficient.b1 * value - coefficient.a1 * output + filters[index].z2
            filters[index].z2 = coefficient.b2 * value - coefficient.a2 * output
            value = output
        }
        if value > 1 { return 1 }
        if value < -1 { return -1 }
        return value
    }

    private func markSignal() {
        if os_unfair_lock_trylock(&signalLock) {
            signalSeen = true
            os_unfair_lock_unlock(&signalLock)
        }
    }

    func consumeSignal() -> Bool {
        os_unfair_lock_lock(&signalLock)
        let seen = signalSeen
        signalSeen = false
        os_unfair_lock_unlock(&signalLock)
        return seen
    }

    private func noteRenderCall() {
        os_unfair_lock_lock(&renderLock)
        renderCalls &+= 1
        os_unfair_lock_unlock(&renderLock)
    }

    /// The callback's heartbeat. A silent passage still calls the IOProc; a
    /// dead device does not, which is what the running monitor watches.
    func renderCount() -> UInt64 {
        os_unfair_lock_lock(&renderLock)
        let count = renderCalls
        os_unfair_lock_unlock(&renderLock)
        return count
    }
}

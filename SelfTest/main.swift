// SoundTempleSelfTest — runnable engine self-test.
// Runs without Xcode (just CommandLineTools). Prints PASS/FAIL per check.
// Exits 0 on all-pass, 1 on any failure.
//
// Usage: swift run SoundTempleSelfTest

import Foundation
import Accelerate
import SoundTempleCore

var failures: [String] = []

func check(_ name: String, _ condition: Bool, _ message: @autoclosure () -> String = "") {
    if condition {
        print("  \u{2705} \(name)")
    } else {
        let msg = message()
        print("  \u{274C} \(name)" + (msg.isEmpty ? "" : "\n     \(msg)"))
        failures.append(name)
    }
}

print("\nSoundTemple — engine self-test\n")

// MARK: - Test 1: BandSplitter routes sines to the correct zone

print("BandSplitter — sine routing:")
do {
    let sr: Float = 48_000
    let frames = 4096

    let cases: [(Float, Int, String)] = [
        (40,    4, "Feet"),
        (140,   3, "Root"),
        (400,   2, "Belly"),
        (1500,  1, "Heart"),
        (6000,  0, "Head"),
    ]

    for (freq, expectedZone, zoneName) in cases {
        let splitter = BandSplitter(sampleRate: sr, maxFrames: frames)
        var sine = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            sine[i] = sin(2 * .pi * freq * Float(i) / sr)
        }

        let outPtrs: [UnsafeMutablePointer<Float>] = (0..<5).map { _ in
            UnsafeMutablePointer<Float>.allocate(capacity: frames)
        }
        defer { for p in outPtrs { p.deallocate() } }

        sine.withUnsafeBufferPointer { input in
            outPtrs.withUnsafeBufferPointer { outBuf in
                let base = UnsafeMutablePointer(mutating: outBuf.baseAddress!)
                splitter.process(input: input.baseAddress!,
                                 outputs: base,
                                 frameCount: frames)
            }
        }

        let analysisStart = 512
        let analysisLen = frames - analysisStart
        var rmsByZone = [Float](repeating: 0, count: 5)
        for z in 0..<5 {
            var rms: Float = 0
            vDSP_rmsqv(outPtrs[z] + analysisStart, 1, &rms, vDSP_Length(analysisLen))
            rmsByZone[z] = rms
        }

        let loudest = rmsByZone.indices.max(by: { rmsByZone[$0] < rmsByZone[$1] })!
        check("\(Int(freq)) Hz → \(zoneName)",
              loudest == expectedZone,
              "got zone \(loudest); RMS by zone: \(rmsByZone.map { String(format: "%.4f", $0) })")
    }
}

// MARK: - Test 2: Energy is preserved across the 5 bands
// (Cascaded LR4 doesn't sum to identity in the time domain — phase shifts
// accumulate. But the *total energy* in the bands should stay close to
// the input's energy. This is the meaningful test for haptic routing.)

print("\nBandSplitter — energy preservation across bands:")
do {
    let sr: Float = 48_000
    let frames = 4096
    let splitter = BandSplitter(sampleRate: sr, maxFrames: frames)

    var input = [Float](repeating: 0, count: frames)
    for i in 0..<frames { input[i] = Float.random(in: -0.5...0.5) }

    let outPtrs: [UnsafeMutablePointer<Float>] = (0..<5).map { _ in
        UnsafeMutablePointer<Float>.allocate(capacity: frames)
    }
    defer { for p in outPtrs { p.deallocate() } }

    input.withUnsafeBufferPointer { ip in
        outPtrs.withUnsafeBufferPointer { outBuf in
            let base = UnsafeMutablePointer(mutating: outBuf.baseAddress!)
            splitter.process(input: ip.baseAddress!,
                             outputs: base,
                             frameCount: frames)
        }
    }

    let analysisStart = 512
    let analysisLen = frames - analysisStart
    var inputRMS: Float = 0
    input.withUnsafeBufferPointer { ip in
        vDSP_rmsqv(ip.baseAddress! + analysisStart, 1, &inputRMS, vDSP_Length(analysisLen))
    }

    // Sum-of-squares across bands = total band energy.
    var totalBandPowerSquared: Float = 0
    for z in 0..<5 {
        var rms: Float = 0
        vDSP_rmsqv(outPtrs[z] + analysisStart, 1, &rms, vDSP_Length(analysisLen))
        totalBandPowerSquared += rms * rms
    }
    let totalBandRMS = sqrt(totalBandPowerSquared)
    let ratio = abs(totalBandRMS - inputRMS) / max(inputRMS, 1e-9)
    check("total band energy ≈ input energy (within 30%)",
          ratio < 0.3,
          "ratio = \(String(format: "%.3f", ratio)) (input RMS=\(inputRMS), total band RMS=\(totalBandRMS))")
}

// MARK: - Test 3: CommandQueue SPSC behavior

print("\nCommandQueue — SPSC behavior:")
do {
    let q = CommandQueue(capacity: 8)
    _ = q.enqueue(.setMasterGain(0.5))
    _ = q.enqueue(.setZoneMute(zone: 2, muted: true))
    _ = q.enqueue(.panicStop)

    var received: [Command] = []
    q.drain { received.append($0) }

    check("queue receives 3 commands in order",
          received.count == 3 &&
          received[0] == .setMasterGain(0.5) &&
          received[1] == .setZoneMute(zone: 2, muted: true) &&
          received[2] == .panicStop,
          "got: \(received)")
}

// MARK: - Test 4: CaptureRingBuffer wraps correctly

print("\nCaptureRingBuffer — write/read round-trip:")
do {
    let ring = CaptureRingBuffer(capacity: 8, channelCount: 2)
    let input: [Float] = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8] // 4 stereo frames
    let n = input.withUnsafeBufferPointer { ring.write(samples: $0.baseAddress!, frameCount: 4) }
    check("wrote 4 frames", n == 4)

    var out = [Float](repeating: 0, count: 8)
    let r = out.withUnsafeMutableBufferPointer { ring.read(into: $0.baseAddress!, frameCount: 4) }
    check("read 4 frames", r == 4)
    check("samples round-trip", out == input, "expected \(input), got \(out)")
}

// MARK: - Summary

print("\n" + (failures.isEmpty ? "All checks passed." : "\(failures.count) check(s) failed: \(failures)"))
exit(failures.isEmpty ? 0 : 1)

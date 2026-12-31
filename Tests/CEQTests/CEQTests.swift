import CEQ
import XCTest

final class CEQTests: XCTestCase {
    private let flat = [300, 547, 996, 1815, 3307, 6026, 10_979, 20_000].map { EQBand(frequency: $0, gain: 0, q: 1.2) }

    /// Runs a sine through the EQ and returns its steady-state gain in dB.
    private func measure(_ bands: [EQBand], at frequency: Double, preamp: Float = 0, sampleRate: Double = 48_000) -> Float {
        let eq = EQCreate()
        defer { EQDestroy(eq) }
        for (i, b) in bands.enumerated() { EQSetBand(eq, Int32(i), b) }
        EQSetPreamp(eq, preamp)
        EQPrepare(eq, sampleRate, 0, 1)
        var samples = [Float](repeating: 0, count: 96_000 * 2)
        for i in 0..<96_000 {
            let v = Float(0.1 * sin(2 * .pi * frequency * Double(i) / sampleRate))
            samples[i * 2] = v
            samples[i * 2 + 1] = v
        }
        samples.withUnsafeMutableBufferPointer { p in
            for start in stride(from: 0, to: 96_000, by: 512) {
                let n = min(512, 96_000 - start)
                EQProcess(eq, p.baseAddress! + start * 2, p.baseAddress! + start * 2 + 1, 2, Int32(n))
            }
        }
        let tail = stride(from: 48_000 * 2, to: samples.count, by: 2).map { Double(samples[$0]) }
        let rms = (tail.reduce(0) { $0 + $1 * $1 } / Double(tail.count)).squareRoot()
        return Float(20 * log10(rms / (0.1 / 2.0.squareRoot())))
    }

    func testFlatIsTransparent() {
        for f in [40.0, 440, 5_000, 18_000] {
            XCTAssertEqual(measure(flat, at: f), 0, accuracy: 0.01)
        }
    }

    func testAudioMatchesDrawnCurve() {
        var bands = flat
        for (i, setting) in [(6, 0.5), (5, 1), (-3, 4), (0, 1), (-8, 8), (4, 0.7), (3, 2), (6, 1)].enumerated() {
            bands[i].gain = Float(setting.0)
            bands[i].q = Float(setting.1)
        }
        for rate in [44_100.0, 48_000, 96_000] {
            for f in [100.0, 300, 996, 3_307, 8_000, 16_000, 20_000] {
                XCTAssertEqual(measure(bands, at: f, sampleRate: rate), EQResponse(bands, rate, f), accuracy: 0.05)
            }
        }
    }

    func testEveryBandReachesItsGain() {
        for rate in [44_100.0, 48_000] {
            for i in flat.indices {
                var bands = flat
                bands[i].gain = 12
                XCTAssertEqual(measure(bands, at: Double(bands[i].frequency), sampleRate: rate), 12, accuracy: 0.05)
            }
        }
    }

    func testHigherQIsNarrower() {
        var wide = flat, narrow = flat
        wide[2] = EQBand(frequency: 1_000, gain: 12, q: 0.5)
        narrow[2] = EQBand(frequency: 1_000, gain: 12, q: 8)
        XCTAssertGreaterThan(measure(wide, at: 1_500), measure(narrow, at: 1_500) + 5)
    }

    func testLiveChangeSettlesOnTarget() {
        let eq = EQCreate()
        defer { EQDestroy(eq) }
        for (i, b) in flat.enumerated() { EQSetBand(eq, Int32(i), b) }
        EQPrepare(eq, 48_000, 0, 1)
        EQSetBand(eq, 0, EQBand(frequency: 2_000, gain: 6, q: 2))
        var peak: Float = 0
        for block in 0..<200 {
            var buffer = (0..<1024).map { Float(0.1 * sin(2 * .pi * 2_000 * Double(block * 512 + $0 / 2) / 48_000)) }
            buffer.withUnsafeMutableBufferPointer { EQProcess(eq, $0.baseAddress!, $0.baseAddress! + 1, 2, 512) }
            if block > 150 { peak = max(peak, buffer.map(abs).max()!) }
        }
        XCTAssertEqual(20 * log10(peak / 0.1), 6, accuracy: 0.1)
    }

    func testPanTurnsDownOnlyTheOppositeSide() {
        for (pan, left, right) in [(0, 1, 1), (-1, 1, 0), (1, 0, 1), (-0.5, 1, 0.5), (0.25, 0.75, 1)] as [(Float, Float, Float)] {
            let eq = EQCreate()
            defer { EQDestroy(eq) }
            EQSetPan(eq, pan)
            EQPrepare(eq, 48_000, 0, 1)
            var peaks: [Float] = [0, 0]
            for block in 0..<200 {
                var buffer = (0..<1024).map { Float(0.1 * sin(2 * .pi * 1_000 * Double(block * 512 + $0 / 2) / 48_000)) }
                buffer.withUnsafeMutableBufferPointer { EQProcess(eq, $0.baseAddress!, $0.baseAddress! + 1, 2, 512) }
                guard block > 150 else { continue }
                for (i, v) in buffer.enumerated() { peaks[i % 2] = max(peaks[i % 2], abs(v)) }
            }
            XCTAssertEqual(peaks[0], 0.1 * left, accuracy: 0.0005)
            XCTAssertEqual(peaks[1], 0.1 * right, accuracy: 0.0005)
        }
    }

    func testPreamp() {
        XCTAssertEqual(measure(flat, at: 1_000, preamp: -6), -6, accuracy: 0.05)
    }
}

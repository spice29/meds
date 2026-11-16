import Foundation
import AVFoundation
import AudioToolbox

// نغمات التذكير تتولّد داخل التطبيق (عالية ومضغوطة عشان تسمعها بوضوح)

enum NotifSound: String, CaseIterable, Codable, Identifiable {
    case system, chime, bell, alert, dingdong, siren, phone, pulse, gentle
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "صوت النظام"
        case .chime: return "رنّة عالية"
        case .bell: return "جرس"
        case .alert: return "منبه"
        case .dingdong: return "دنق دونق"
        case .siren: return "صفارة"
        case .phone: return "رنين هاتف"
        case .pulse: return "نبضات"
        case .gentle: return "هادئة"
        }
    }

    var fileName: String? {
        self == .system ? nil : "jorati_v2_\(rawValue).wav"
    }
}

enum Wave { case sine, square, triangle, saw }

struct Tone {
    var freq: Double
    var endFreq: Double? = nil
    var start: Double
    var dur: Double
    var amp: Double = 1
    var wave: Wave = .sine
    var sustained: Bool = false
    var harm2: Double = 0.3
}

enum SoundLibrary {
    static let rate = 44100.0

    static func spec(for s: NotifSound) -> (tones: [Tone], gain: Double) {
        var t: [Tone] = []
        switch s {
        case .system:
            break
        case .chime:
            for r in 0..<3 {
                let base = Double(r) * 1.15
                for (i, f) in [1047.0, 1319.0, 1568.0, 2093.0].enumerated() {
                    t.append(Tone(freq: f, start: base + Double(i) * 0.14, dur: 0.9))
                }
            }
        case .bell:
            for r in 0..<3 {
                let b = Double(r) * 1.6
                t.append(Tone(freq: 880, start: b, dur: 1.5, harm2: 0.4))
                t.append(Tone(freq: 2430, start: b, dur: 1.0, amp: 0.35, harm2: 0))
            }
        case .alert:
            for g in 0..<3 {
                for k in 0..<4 {
                    t.append(Tone(freq: 1000, start: Double(g) * 1.6 + Double(k) * 0.25,
                                  dur: 0.15, wave: .square, sustained: true, harm2: 0))
                }
            }
        case .dingdong:
            for r in 0..<3 {
                let b = Double(r) * 1.5
                t.append(Tone(freq: 988, start: b, dur: 0.9))
                t.append(Tone(freq: 784, start: b + 0.5, dur: 1.0))
            }
        case .siren:
            for k in 0..<4 {
                let b = Double(k) * 0.9
                t.append(Tone(freq: 600, endFreq: 1200, start: b, dur: 0.45,
                              wave: .saw, sustained: true, harm2: 0))
                t.append(Tone(freq: 1200, endFreq: 600, start: b + 0.45, dur: 0.45,
                              wave: .saw, sustained: true, harm2: 0))
            }
        case .phone:
            for r in 0..<3 {
                for k in 0..<12 {
                    t.append(Tone(freq: k % 2 == 0 ? 440 : 480,
                                  start: Double(r) * 1.4 + Double(k) * 0.05, dur: 0.06,
                                  wave: .square, sustained: true, harm2: 0))
                }
            }
        case .pulse:
            for k in 0..<8 {
                t.append(Tone(freq: 220, start: Double(k) * 0.35, dur: 0.28,
                              wave: .triangle, harm2: 0.5))
            }
        case .gentle:
            for r in 0..<2 {
                let b = Double(r) * 1.6
                t.append(Tone(freq: 523, start: b, dur: 1.4))
                t.append(Tone(freq: 659, start: b + 0.3, dur: 1.4))
            }
        }
        return (t, s == .gentle ? 0.6 : 1.0)
    }

    private static func osc(_ w: Wave, _ phase: Double) -> Double {
        switch w {
        case .sine:
            return sin(phase)
        case .square:
            return sin(phase) >= 0 ? 0.7 : -0.7
        case .triangle:
            let x = (phase / (2 * Double.pi)).truncatingRemainder(dividingBy: 1)
            return 1 - 4 * abs(x - 0.5)
        case .saw:
            let x = (phase / (2 * Double.pi)).truncatingRemainder(dividingBy: 1)
            return (2 * x - 1) * 0.7
        }
    }

    static func wavData(for sound: NotifSound) -> Data {
        let (list, gain) = spec(for: sound)
        let total = (list.map { $0.start + $0.dur }.max() ?? 0.5) + 0.1
        let n = Int(total * rate)
        var buf = [Double](repeating: 0, count: n)

        for t in list {
            let s0 = Int(t.start * rate)
            let len = Int(t.dur * rate)
            var phase = 0.0
            for i in 0..<len {
                let idx = s0 + i
                if idx >= n { break }
                let time = Double(i) / rate
                let frac = time / t.dur
                var f = t.freq
                if let e = t.endFreq { f = t.freq + (e - t.freq) * frac }
                phase += 2.0 * Double.pi * f / rate

                let env: Double
                if t.sustained {
                    env = min(1.0, time / 0.005) * min(1.0, (t.dur - time) / 0.01)
                } else {
                    env = min(1.0, time / 0.005) * exp(-3.0 * frac)
                }

                var v = osc(t.wave, phase)
                if t.harm2 > 0 {
                    v += t.harm2 * sin(2 * phase) * exp(-5 * frac)
                }
                buf[idx] += v * env * t.amp
            }
        }

        // رفع الصوت: نطبّع لأعلى مستوى ثم نضغطه بشكل ناعم عشان يصير أقوى وأوضح
        let peak = max(buf.map { abs($0) }.max() ?? 1, 0.0001)
        let drive = 2.0
        let norm = tanh(drive)
        let samples: [Float] = buf.map { Float(tanh(drive * ($0 / peak)) / norm * 0.98 * gain) }
        return encodeWAV(samples)
    }

    private static func encodeWAV(_ samples: [Float]) -> Data {
        var data = Data()
        let byteRate = Int(rate) * 2
        let dataSize = samples.count * 2

        func u32(_ v: Int) {
            var x = UInt32(v).littleEndian
            data.append(Data(bytes: &x, count: 4))
        }
        func u16(_ v: Int) {
            var x = UInt16(v).littleEndian
            data.append(Data(bytes: &x, count: 2))
        }

        data.append("RIFF".data(using: .ascii)!)
        u32(36 + dataSize)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        u32(16); u16(1); u16(1); u32(Int(rate)); u32(byteRate); u16(2); u16(16)
        data.append("data".data(using: .ascii)!)
        u32(dataSize)
        for s in samples {
            let c = max(-1.0, min(1.0, s))
            var x = Int16(c * 32767).littleEndian
            data.append(Data(bytes: &x, count: 2))
        }
        return data
    }

    private static var soundsDir: URL? {
        guard let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return nil
        }
        return lib.appendingPathComponent("Sounds", isDirectory: true)
    }

    /// ينشئ ملفات النغمات في Library/Sounds (المكان اللي يقرأ منه نظام الإشعارات)
    static func installAll() {
        guard let dir = soundsDir else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for s in NotifSound.allCases {
            guard let name = s.fileName else { continue }
            let url = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: url.path) {
                try? wavData(for: s).write(to: url)
            }
        }
    }

    static func url(for s: NotifSound) -> URL? {
        guard let name = s.fileName, let dir = soundsDir else { return nil }
        return dir.appendingPathComponent(name)
    }
}

@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()
    private var player: AVAudioPlayer?

    func preview(_ s: NotifSound) {
        guard let url = SoundLibrary.url(for: s) else {
            AudioServicesPlaySystemSound(1007)
            return
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 1.0
        player?.play()
    }
}

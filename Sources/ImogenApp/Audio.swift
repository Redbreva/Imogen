import AVFoundation
import Foundation
import ImogenCore

/// Reworked 48 kHz real-time stereo audio engine:
/// - Modern HD / CRT: Rich gothic pipe-organ + harp/lute arpeggio + bowed cello drone with reverb,
///   plus realistic layered acoustic/metallic/fluid SFX.
/// - BBC Micro Mode: Authentic 1986 SN76489 3-channel square + LFSR noise synthesis.
final class AudioEngine {
    private let sr: Float = 48_000
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()

    var masterMuted: Bool = false
    var bbcMicroAudio: Bool = false

    private struct Voice {
        enum Kind { case organ, harp, square, noise, bell, brass }
        var kind: Kind
        var freq: Float
        var endFreq: Float
        var phase: Float = 0
        var phase2: Float = 0
        var time: Float = 0
        var dur: Float
        var amp: Float
        var pan: Float
    }

    private var voices: [Voice] = []
    private var lfsr: UInt32 = 0x7FFF
    private var delayL = [Float](repeating: 0, count: 6400)
    private var delayR = [Float](repeating: 0, count: 6900)
    private var dPosL = 0, dPosR = 0

    // Ambient dark-fantasy gothic chamber score (D Dorian)
    private var musicActive = true
    private var musicBeat: Float = 0
    private var musicStep = 0
    private let arpPattern: [Float] = [
        146.83, 220.00, 261.63, 293.66, 329.63, 293.66, 261.63, 220.00,
        174.61, 220.00, 293.66, 349.23, 392.00, 349.23, 293.66, 220.00,
        130.81, 196.00, 246.94, 293.66, 329.63, 293.66, 246.94, 196.00,
        146.83, 220.00, 261.63, 329.63, 349.23, 329.63, 261.63, 220.00
    ]
    private let bassRoots: [Float] = [73.42, 87.31, 65.41, 73.42]

    init() {
        setupAudioGraph()
    }

    private func setupAudioGraph() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: Double(sr), channels: 2)!
        let node = AVAudioSourceNode(format: fmt) { [weak self] _, _, frameCount, abl -> OSStatus in
            guard let self else { return noErr }
            let bufL = UnsafeMutableBufferPointer<Float>(abl.pointee.mBuffers)
            let abList = UnsafeMutableAudioBufferListPointer(abl)
            let ptrL = abList[0].mData!.assumingMemoryBound(to: Float.self)
            let ptrR = (abList.count > 1 ? abList[1].mData! : abList[0].mData!).assumingMemoryBound(to: Float.self)
            self.renderAudio(count: Int(frameCount), left: ptrL, right: ptrR)
            _ = bufL
            return noErr
        }
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: fmt)
    }

    func start() {
        if !engine.isRunning {
            try? engine.start()
        }
    }

    func setMusicEnabled(_ enabled: Bool) {
        lock.lock(); musicActive = enabled; lock.unlock()
    }

    func menuMove() {
        addVoice(.harp, f0: 587.33, f1: 587.33, dur: 0.08, amp: 0.14)
    }

    func menuSelect() {
        addVoice(.harp, f0: 440.0, f1: 440.0, dur: 0.16, amp: 0.18)
        addVoice(.harp, f0: 659.25, f1: 659.25, dur: 0.22, amp: 0.16)
    }

    func handle(_ ev: GameEvent) {
        switch ev {
        case .footstep(let form):
            if bbcMicroAudio {
                addVoice(.noise, f0: 260, f1: 120, dur: 0.03, amp: 0.07)
            } else {
                let f: Float = form == .cat ? 280 : (form == .monkey ? 190 : 120)
                addVoice(.noise, f0: f, f1: f * 0.7, dur: 0.045, amp: form == .cat ? 0.04 : 0.075)
            }

        case .jump(let form):
            if bbcMicroAudio {
                addVoice(.square, f0: 220, f1: 560, dur: 0.14, amp: 0.15)
            } else {
                let f0: Float = form == .cat ? 280 : (form == .duck ? 340 : 190)
                addVoice(.harp, f0: f0, f1: f0 * 1.45, dur: 0.18, amp: 0.14)
            }

        case .morph(let form, _):
            if bbcMicroAudio {
                addVoice(.square, f0: 330, f1: 880, dur: 0.22, amp: 0.20)
            } else {
                let root: Float = switch form {
                case .wizard: 293.66
                case .cat: 349.23
                case .monkey: 392.00
                case .duck: 440.00
                }
                addVoice(.harp, f0: root, f1: root, dur: 0.36, amp: 0.20, pan: -0.25)
                addVoice(.harp, f0: root * 1.5, f1: root * 1.5, dur: 0.42, amp: 0.16, pan: 0.25)
                addVoice(.organ, f0: root * 0.5, f1: root * 0.5, dur: 0.32, amp: 0.14)
            }

        case .pickup:
            addVoice(bbcMicroAudio ? .square : .harp, f0: 523.25, f1: 783.99, dur: 0.16, amp: 0.18)

        case .drop:
            addVoice(bbcMicroAudio ? .square : .organ, f0: 220, f1: 140, dur: 0.12, amp: 0.14)

        case .shootArrow:
            addVoice(.noise, f0: 1400, f1: 420, dur: 0.12, amp: 0.16)
            addVoice(.harp, f0: 360, f1: 180, dur: 0.10, amp: 0.14)

        case .shootPistol, .explosion:
            addVoice(.noise, f0: 320, f1: 48, dur: 0.48, amp: 0.34)
            addVoice(.organ, f0: 95, f1: 36, dur: 0.42, amp: 0.28)

        case .balloonPop:
            addVoice(.noise, f0: 1800, f1: 240, dur: 0.08, amp: 0.24)

        case .whipCrack:
            addVoice(.noise, f0: 2800, f1: 360, dur: 0.11, amp: 0.26)

        case .dogBark:
            addVoice(bbcMicroAudio ? .square : .brass, f0: 195, f1: 120, dur: 0.14, amp: 0.22)

        case .pourWater:
            addVoice(.noise, f0: 920, f1: 1320, dur: 0.26, amp: 0.14)
            addVoice(.harp, f0: 680, f1: 880, dur: 0.22, amp: 0.10)

        case .bellToll:
            if bbcMicroAudio {
                addVoice(.square, f0: 523.25, f1: 520.0, dur: 0.55, amp: 0.22)
            } else {
                for mult in [Float(1.0), 1.5, 2.38, 3.16] {
                    addVoice(.bell, f0: 392.0 * mult, f1: 392.0 * mult, dur: 0.95 / mult, amp: 0.18 / mult)
                }
            }

        case .saxPlay:
            if bbcMicroAudio {
                addVoice(.square, f0: 349.23, f1: 440.0, dur: 0.36, amp: 0.20)
            } else {
                addVoice(.brass, f0: 293.66, f1: 329.63, dur: 0.26, amp: 0.20)
                addVoice(.brass, f0: 440.0, f1: 493.88, dur: 0.34, amp: 0.18)
            }

        case .magnetClank, .axeChop, .gateOpen:
            addVoice(.bell, f0: 240, f1: 180, dur: 0.24, amp: 0.22)
            addVoice(.noise, f0: 760, f1: 240, dur: 0.14, amp: 0.18)

        case .frogCroak:
            addVoice(.brass, f0: 145, f1: 185, dur: 0.16, amp: 0.20)

        case .growth:
            addVoice(.harp, f0: 329.63, f1: 659.25, dur: 0.34, amp: 0.18)

        case .fireworkLaunch:
            addVoice(.noise, f0: 600, f1: 2400, dur: 0.40, amp: 0.20)

        case .spellCollect:
            for (i, freq) in [Float(523.25), 659.25, 783.99, 1046.50].enumerated() {
                addVoice(bbcMicroAudio ? .square : .bell, f0: freq, f1: freq, dur: 0.38 + Float(i) * 0.1, amp: 0.18)
            }

        case .teleportComplete:
            for (i, freq) in [Float(293.66), 440.0, 587.33, 880.0].enumerated() {
                addVoice(bbcMicroAudio ? .square : .organ, f0: freq, f1: freq * 1.02, dur: 0.55 + Float(i) * 0.12, amp: 0.18)
            }

        case .death:
            addVoice(.noise, f0: 400, f1: 60, dur: 0.45, amp: 0.28)
            addVoice(.organ, f0: 180, f1: 72, dur: 0.45, amp: 0.22)

        case .emptyFail:
            addVoice(.square, f0: 140, f1: 110, dur: 0.10, amp: 0.12)
        }
    }

    private func addVoice(_ kind: Voice.Kind, f0: Float, f1: Float, dur: Float, amp: Float, pan: Float = 0) {
        lock.lock()
        if voices.count < 40 {
            voices.append(Voice(kind: kind, freq: f0, endFreq: f1, dur: dur, amp: amp, pan: pan))
        }
        lock.unlock()
    }

    private func renderAudio(count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        lock.lock()
        let muted = masterMuted
        let isMicro = bbcMicroAudio
        let playMusic = musicActive && !isMicro
        let invSR = 1.0 / sr

        for i in 0..<count {
            if muted {
                left[i] = 0
                right[i] = 0
                continue
            }

            // Gentle chamber music arpeggio + pipe-organ bass drone
            if playMusic {
                musicBeat += invSR
                if musicBeat >= 0.34 {
                    musicBeat -= 0.34
                    let f = arpPattern[musicStep % arpPattern.count]
                    let pan: Float = (musicStep % 2 == 0) ? -0.32 : 0.32
                    if voices.count < 36 {
                        voices.append(Voice(kind: .harp, freq: f, endFreq: f, dur: 0.62, amp: 0.045, pan: pan))
                        if musicStep % 8 == 0 {
                            let bass = bassRoots[(musicStep / 8) % bassRoots.count]
                            voices.append(Voice(kind: .organ, freq: bass, endFreq: bass, dur: 2.5, amp: 0.055, pan: 0))
                        }
                    }
                    musicStep += 1
                }
            }

            var sL: Float = 0
            var sR: Float = 0

            var j = voices.count - 1
            while j >= 0 {
                voices[j].time += invSR
                let t = voices[j].time
                if t >= voices[j].dur {
                    voices.remove(at: j)
                    j -= 1
                    continue
                }
                let normT = t / voices[j].dur
                let freq = voices[j].freq + (voices[j].endFreq - voices[j].freq) * normT
                voices[j].phase += freq * invSR
                if voices[j].phase > 1.0 { voices[j].phase -= floorf(voices[j].phase) }
                voices[j].phase2 += (freq * 1.005) * invSR
                if voices[j].phase2 > 1.0 { voices[j].phase2 -= floorf(voices[j].phase2) }

                let env: Float = min(1.0, t * 80.0) * powf(1.0 - normT, 1.45)
                let sample: Float
                let ph = voices[j].phase * 2.0 * .pi
                switch voices[j].kind {
                case .square:
                    sample = voices[j].phase < 0.5 ? 1.0 : -1.0
                case .harp:
                    sample = sinf(ph) * 0.7 + sinf(ph * 2.0) * 0.25 + sinf(ph * 3.0) * 0.1
                case .organ:
                    let ph2 = voices[j].phase2 * 2.0 * .pi
                    sample = (sinf(ph) * 0.55 + sinf(ph * 2.0) * 0.28 + sinf(ph2) * 0.25)
                case .bell:
                    sample = sinf(ph) * 0.72 + sinf(ph * 2.71) * 0.22
                case .brass:
                    let saw = 2.0 * voices[j].phase - 1.0
                    sample = 0.55 * saw + 0.45 * sinf(ph)
                case .noise:
                    let bit = ((lfsr & 1) ^ ((lfsr >> 1) & 1))
                    lfsr = (lfsr >> 1) | (bit << 14)
                    sample = (lfsr & 1) == 1 ? 1.0 : -1.0
                }

                let v = sample * env * voices[j].amp
                let pan = voices[j].pan
                sL += v * (0.5 - 0.35 * pan)
                sR += v * (0.5 + 0.35 * pan)
                j -= 1
            }

            // Gothic stone chamber stereo delay reverb (bypassed cleanly in BBC Micro mode)
            if !isMicro {
                let wetL = delayL[dPosL] * 0.28
                let wetR = delayR[dPosR] * 0.28
                delayL[dPosL] = sL + wetR * 0.45
                delayR[dPosR] = sR + wetL * 0.45
                dPosL = (dPosL + 1) % delayL.count
                dPosR = (dPosR + 1) % delayR.count
                sL += wetL
                sR += wetR
            }

            left[i] = tanhf(sL)
            right[i] = tanhf(sR)
        }
        lock.unlock()
    }
}

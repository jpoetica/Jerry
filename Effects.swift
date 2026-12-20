import Foundation

// Mono effects rack. State persists across audio blocks, including delay tails.
final class Effects {
    let rate: Double
    private var history: [Float]
    private var cursor = 0
    private var bass: Float = 0
    private var treble: Float = 0
    private var phase: Float = 0
    private var carrier: Float = 0
    private var weights = SIMD8<Float>.zero
    private let ramp: Float
    private var previousInput:Float=0
    private var post=SIMD4<Float>.zero
    private var dark:Float=0
    private var roomTone:Float=0
    private var room=[Float]()
    private var write=0
    var expressive=false
    private var energy:Float=0
    private var expressiveGain:Float=1
    var controls=SIMD4<Float>.zero
    static let presets = ["clean","studio","warm","chorus","radio","echo","cosmos","neon"]
    static let labels = ["נקי","אולפן","חם","מקהלה","רדיו","הד","חלל","נֵאוֹן"]

    init(rate: Double) {
        self.rate = rate
        ramp = Float(1 - exp(-1 / (0.009 * rate)))
        room=Array(repeating:0,count:Int(rate*0.17))
        history = Array(repeating: 0, count: Int(rate * 0.45))
    }

    func apply(_ samples: UnsafeMutablePointer<Float>, count: Int, effect: String, mix: Double) {
        // Gentle expansion follows the natural performance. Smooth across
        // blocks to preserve breaths and cap even emphatic peaks locally.
        if expressive {
            let a=Float(1-exp(-1/(rate*0.024)))
            for i in 0..<count {
                let x=samples[i]
                energy+=a*(x*x-energy)
                let t=min(1,max(0,(sqrt(energy)-0.018)/0.115))
                let goal:Float=0.68+0.65*t*t*(3-2*t)
                expressiveGain+=a*(goal-expressiveGain)
                let y=x*expressiveGain
                samples[i]=abs(y)<0.75 ? y:(y<0 ? -1:1)*(0.75+0.23*tanh((abs(y)-0.75)/0.23))
            }
        }
        // Crossfade the wet contributions only. Dry speech starts on the first sample.
        let index = Effects.presets.firstIndex(of:effect) ?? 0
        var target = SIMD8<Float>.zero
        if index != 0 { target[index] = Float(min(1,max(0,mix))) }
        if target == .zero && weights == .zero && controls == .zero && post == .zero {return}
        let high = Float(1 - exp(-2 * Double.pi * 3200 / rate))
        let low = Float(1 - exp(-2 * Double.pi * 245 / rate))
        let phaseStep = Float(2 * Double.pi * 0.73 / rate)
        let carrierStep = Float(2 * Double.pi * 63 / rate)
        let echoDelay = Int(rate * 0.245)
        let lateDelay = Int(rate * 0.087)
        let earlyDelay = Int(rate * 0.047)
        let sampleRate = Float(rate)
        for i in 0..<count {
            weights += (target - weights) * ramp
            let dry = samples[i]
            bass += low * (dry - bass)
            treble += high * (dry - treble)
            var wet = dry
            if weights[1] > 0.0001 {
                let studio = tanh(1.45 * (dry + bass * 0.42 + (dry - treble) * 0.18)) * 0.88
                wet += (studio - dry) * weights[1]
            }
            if weights[2] > 0.0001 {
                let warm = tanh(0.88 * dry + 0.79 * bass + 0.12 * treble)
                wet += (warm - dry) * weights[2]
            }
            if weights[3] > 0.0001 {
                // Two detuned voices. Interpolating the taps avoids stepping noise.
                let left = tap(sampleRate * (0.016 + 0.0027 * sin(phase)))
                let right = tap(sampleRate * (0.025 + 0.0035 * cos(phase)))
                wet += (0.26 * (left + right) - 0.24 * dry) * weights[3]
                phase += phaseStep
                if phase >= 2 * .pi {phase -= 2 * .pi}
            }
            if weights[4] > 0.0001 {
                wet += (tanh(3.1 * (treble - bass)) * 0.72 - dry) * weights[4]
            }
            let echo = history[(cursor + history.count - echoDelay) % history.count]
            let early = history[(cursor + history.count - earlyDelay) % history.count]
            let late = history[(cursor + history.count - lateDelay) % history.count]
            let tail = 0.60 * echo * weights[5] + (0.52 * late + 0.35 * early) * weights[6]
            wet += tail - dry * 0.12 * (weights[5] + weights[6])
            history[cursor] = dry + tail * 0.63
            cursor = (cursor + 1) % history.count
            if weights[7] > 0.0001 {
                // Ring-modulate the voiced band while preserving consonants.
                wet += treble * (0.84 * sin(carrier) - 0.32) * weights[7]
                carrier += carrierStep
                if carrier >= 2 * .pi {carrier -= 2 * .pi}
            }
            post+=(controls-post)*ramp
            if post.x>0.0001 {
                // Four intermediate samples per nonlinear drive stage.
                let gain=1+post.x*12
                var sum:Float=0
                for k in 1...4 {
                    let x=previousInput+(wet-previousInput)*Float(k)*0.25
                    sum+=tanh(x*gain)
                }
                previousInput=wet
                wet+=(sum*0.25/sqrt(gain)-wet)*min(1,post.x*2)
            } else {previousInput=wet}
            dark+=(wet-dark)*high
            wet+=(wet-dark)*post.y*0.8
            if post.z>0.0001 {
                let space=0.45+post.w*0.55
                let shortest=room[(write+room.count-Int(rate*0.029))%room.count]
                let middle=room[(write+room.count-Int(rate*0.053))%room.count]
                let longest=room[(write+room.count-Int(rate*0.113))%room.count]
                let reflection=0.42*shortest+0.33*middle+0.25*longest
                roomTone+=(reflection-roomTone)*0.48
                room[write]=wet+roomTone*space*0.86
                write=(write+1)%room.count
                wet+=post.z*(roomTone*0.78-wet*0.14)
            }
            samples[i] = max(-1, min(1, wet))
        }
        if post.z<0.0001 && controls.z==0 && write != 0 {
            room.withUnsafeMutableBufferPointer{$0.update(repeating:0)}
            write=0
            roomTone=0
        }
        if controls == .zero && abs(post.x)+abs(post.y)+abs(post.z)+abs(post.w)<0.0001 {post = .zero}
        if target == .zero && weights != .zero && weights.max() < 0.0001 {
            weights = .zero
            history.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
            bass = 0
            treble = 0
        }
    }

    private func tap(_ delay: Float) -> Float {
        let whole = Int(delay)
        let first = (cursor + history.count - whole) % history.count
        let second = first == 0 ? history.count - 1 : first - 1
        return history[first] + (history[second] - history[first]) * (delay - Float(whole))
    }

    func localClip(_ audio: Data, effect: String, mix: Double) -> Data {
        // neural.py emits mono 16-bit PCM with a standard 44-byte WAVE header.
        guard (expressive || controls != .zero || (mix > 0 && effect != "clean")), audio.count > 44, audio.prefix(4) == Data("RIFF".utf8) else {return audio}
        var data = audio
        data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            var pcm = bytes.bindMemory(to: Int16.self).dropFirst(22)
            var samples = pcm.map {Float($0) / 32768}
            let count = samples.count
            apply(&samples, count:count, effect:effect, mix:mix)
            for i in 0..<count {pcm[pcm.startIndex+i] = Int16(samples[i] * 32767)}
        }
        return data
    }
}

import Foundation

// Language-independent acoustic cues, not a phoneme recognizer. Analyze pre-FX
// frames without lookahead so realtime speech never waits for ASR or text.
struct Articulation {
    var opening=0.0, spread=0.0, accent=0.0
    var rounding=0.0, closure=0.0, teeth=0.0, tongue=0.0
    private var envelope=0.0
    private var activity=0.0
    private static func unit(_ x:Double)->Double { min(1,max(0,x)) }

    mutating func analyze(_ samples:UnsafeBufferPointer<Float>,rate:Double){
        guard !samples.isEmpty,rate>0 else{return}
        // Cascaded lowpasses separate voicing, vowel body, front vowels and hiss.
        let c=SIMD4<Double>(320,1050,1950,3700)
        let k=SIMD4<Double>(repeating:1)-SIMD4(exp(-6.283*c.x/rate),exp(-6.283*c.y/rate),exp(-6.283*c.z/rate),exp(-6.283*c.w/rate))
        var a=SIMD4<Double>.zero,b=a,bands=a
        var power=0.0,delta=0.0,prev=0.0
        for sample in samples {
            let x=Double(sample)
            power+=x*x
            delta+=(x-prev)*(x-prev)
            prev=x
            a+=(SIMD4<Double>(repeating:x)-a)*k
            b+=(a-b)*k
            let band=SIMD4(b.x,b.y-b.x,b.z-b.y,b.w-b.z)
            bands+=band*band
        }
        let dt=Double(samples.count)/rate
        let rms=sqrt(power/Double(samples.count))
        let gain=Self.unit((20*log10(rms+1e-7)+54)/35)
        let freq=sqrt(delta/max(1e-9,power))*rate/6.283
        let sum=max(1e-9,bands.sum())
        let low=bands.x/sum, body=bands.y/sum, middle=bands.z/sum, front=bands.w/sum
        let hiss=Self.unit((freq-1700)/1800)
        let closed=Self.unit((low-0.46)*3.4)*Self.unit((610-freq)/250)
        let round=Self.unit((low+body-0.64)*3.6)*(1-closed)*Self.unit((1050-freq)/600)
        let bright=Self.unit((front-0.12)*3.8)
        let dental=Self.unit((middle-0.06)*5)*(1-hiss)
        let attack=1-exp(-dt/0.013)
        let target=pow(gain,1.25)*(0.48+0.52*Self.unit(body*2))*(1-0.82*hiss)*(1-0.94*closed)
        opening+=(target-opening)*attack
        spread+=((0.48*bright+0.27*hiss-0.39*round)*gain-spread)*attack
        rounding+=(round*gain-rounding)*attack
        closure+=(max(closed*gain,Self.unit(1-1.5*gain-0.52*hiss))-closure)*attack
        teeth+=(hiss*sqrt(gain)-teeth)*attack
        tongue+=(dental*gain-tongue)*attack
        envelope+=(gain-envelope)*(1-exp(-dt/0.17))
        accent=max(accent*exp(-dt/0.095),Self.unit((gain-envelope)*1.7))
        activity=gain
    }

    // Local clips have a known phrase but no phoneme timestamps. Use spelling
    // only as a weak prior along the voiced timeline; the waveform owns timing.
    private mutating func hint(_ ch:Character){
        if "מםבפmbpмбп".contains(ch) {
            closure=max(closure,0.78*(1-opening))
            opening*=1-0.45*closure
        } else if "וouоуёю".contains(ch) {
            rounding=max(rounding,0.48*activity)
            spread=max(-0.4,spread-0.08*activity)
        } else if "זסשצץףfvszшсзжфвщц".contains(ch) {
            teeth=max(teeth,0.45*activity)
        } else if "לנדתטןlntdлндт".contains(ch) {
            tongue=max(tongue,0.43*activity)
        } else if "יieеиы".contains(ch) {
            spread=max(spread,0.28*activity)
        }
    }

    static func track(_ data:Data, text:String="")->[Articulation] {
        guard data.count>44 else{return []}
        return data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            let samples=raw.bindMemory(to:Int16.self).dropFirst(22).map{Float($0)/32768}
            var result=[Articulation]()
            var shape=Articulation()
            samples.withUnsafeBufferPointer { buffer in
                for start in stride(from:0,to:buffer.count,by:441) {
                    let end=min(start+441,buffer.count)
                    shape.analyze(UnsafeBufferPointer(rebasing:buffer[start..<end]),rate:22050)
                    result.append(shape)
                }
            }
            let letters=Array(text.lowercased().unicodeScalars.filter{CharacterSet.letters.contains($0)}.map{Character(String($0))})
            let active=result.indices.filter{result[$0].activity>0.15}
            if !letters.isEmpty && active.count>=letters.count {
                for (i,j) in active.enumerated(){
                    result[j].hint(letters[i*letters.count/active.count])
                }
            }
            return result
        }
    }
}

// Local two-breath purr with pulse jitter, filtered air and chest harmonics.
// PCM is synthesized once per launch without network or audio input.
enum PetPurr {
    static let clip:Data = {
        let rate=22050, frames=rate*2
        var data=Data()
        func label(_ text:String){data.append(contentsOf:text.utf8)}
        func add<T:FixedWidthInteger>(_ x:T){
            var le=x.littleEndian
            withUnsafeBytes(of:&le){data.append(contentsOf:$0)}
        }
        label("RIFF");add(UInt32(36+2*frames));label("WAVEfmt ");add(UInt32(16))
        add(UInt16(1));add(UInt16(1));add(UInt32(rate));add(UInt32(rate*2))
        add(UInt16(2));add(UInt16(16));label("data");add(UInt32(2*frames))
        var phase=0.0,air=0.0,bass=0.0
        var seed:UInt32=37
        for i in 0..<frames {
            seed=seed &* 1664525 &+ 1013904223
            let noise=Double(seed)/2147483648-1
            air+=0.15*(noise-air)
            bass+=0.029*(air-bass)
            let t=Double(i)/Double(rate)
            let breath=sin(.pi*t)
            let envelope=min(1,t*10,(2-t)*3.2)*(0.24+0.76*abs(breath))
            phase+=2 * Double.pi*(25.2+breath*1.3+0.75*sin(14*t)+noise*2)/Double(rate)
            let pulse=pow(0.5+0.5*cos(phase),3)
            let chest=0.38*sin(phase*3)+0.55*sin(phase*5+0.48)+0.24*sin(phase*7)
            let sound=(chest+2.7*bass+0.64*air)*(0.20+0.80*pulse)*envelope
            add(Int16(clamping:Int(sound*4200)))
        }
        return data
    }()
}

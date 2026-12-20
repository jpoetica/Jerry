import Foundation
import AVFoundation
import AudioToolbox

/// Local single-voice MIDI performance. The system MIDI reader handles running
/// status, track timing, tempo maps and note-offs. We never play instrument data.
enum CatSong {
    struct Note {
        let start, duration:Double
        let pitch, velocity:Int
        init(_ start:Double,_ duration:Double,_ pitch:Int,_ velocity:Int=100) {
            self.start=start;self.duration=duration;self.pitch=pitch;self.velocity=velocity
        }
    }
    enum Failure:Error { case invalid, empty }
    static func melody(_ url:URL) throws -> [Note] {
        let access=url.startAccessingSecurityScopedResource()
        defer {if access {url.stopAccessingSecurityScopedResource()}}
        let h=try FileHandle(forReadingFrom:url)
        defer {try? h.close()}
        guard let data=try h.read(upToCount:2_000_001),data.count<2_000_001,data.starts(with:"MThd".utf8) else {throw Failure.invalid}
        var ref: MusicSequence?
        guard NewMusicSequence(&ref)==noErr, let seq=ref else {throw Failure.invalid}
        defer {DisposeMusicSequence(seq)}
        guard MusicSequenceFileLoadData(seq,data as CFData,.midiType,[])==noErr else {throw Failure.invalid}
        var count:UInt32=0
        guard MusicSequenceGetTrackCount(seq,&count)==noErr,count<=256 else {throw Failure.invalid}
        var notes=[Note]()
        var budget=100_000
        for i in 0..<count {
            var tr:MusicTrack?, it:MusicEventIterator?
            guard MusicSequenceGetIndTrack(seq,i,&tr)==noErr,let track=tr,
                  NewMusicEventIterator(track,&it)==noErr,let cursor=it else {continue}
            defer {DisposeMusicEventIterator(cursor)}
            var ok=DarwinBoolean(false)
            while MusicEventIteratorHasCurrentEvent(cursor,&ok)==noErr && ok.boolValue {
                budget-=1
                guard budget>0 else {throw Failure.invalid}
                var beat:MusicTimeStamp=0,kind:MusicEventType=0,bytes:UnsafeRawPointer?,length:UInt32=0
                guard MusicEventIteratorGetEventInfo(cursor,&beat,&kind,&bytes,&length)==noErr else {break}
                if kind==kMusicEventType_MIDINoteMessage,let bytes,length>=MemoryLayout<MIDINoteMessage>.size {
                    let n=bytes.loadUnaligned(as:MIDINoteMessage.self)
                    var a=0.0,b=0.0
                    if n.channel != 9,n.velocity>0,MusicSequenceGetSecondsForBeats(seq,beat,&a)==noErr,
                       MusicSequenceGetSecondsForBeats(seq,beat+Double(n.duration),&b)==noErr,
                       a.isFinite,b.isFinite,a>=0,b>a {
                        notes.append(Note(a,min(3,b-a),Int(n.note),Int(n.velocity)))
                    }
                }
                if MusicEventIteratorNextEvent(cursor) != noErr {break}
            }
        }
        notes.sort{$0.start==$1.start ? $0.pitch>$1.pitch:$0.start<$1.start}
        guard let origin=notes.first?.start else {throw Failure.empty}
        var result=[Note]()
        for n in notes {
            let t=n.start-origin
            if t>=120 {break}
            if let prior=result.last, t-prior.start<0.045 {continue}
            result.append(Note(t,n.duration,n.pitch,n.velocity))
        }
        return result
    }
    static let theme:[Note]=[72,76,79,81,79,74,77,76,72].enumerated().map {i,key in
        Note([0,0.20,0.39,0.84,1.03,1.58,1.84,2.26,2.52][i],
             [0.19,0.18,0.4,0.19,0.46,0.24,0.33,0.22,0.8][i],key,i%3==0 ? 114:86)
    }
    static let greeting=render([Note(0,0.19,74,65),Note(0.14,0.28,81,79)])
    static let tune=render(theme)
    static func render(_ notes:[Note])->Data {
        let rate=22050.0,tau=2*Double.pi
        let total=(notes.last.map{$0.start+$0.duration} ?? 0)+0.04
        var pcm=[Int16](repeating:0,count:Int(rate*total))
        for (i,n) in notes.enumerated(){
            let delta=i+1<notes.count ? notes[i+1].start-n.start:n.duration
            let count=Int(min(delta,n.duration)*rate)
            guard count>2 else {continue}
            var key=n.pitch
            while key<58 {key+=12}
            while key>87 {key-=12}
            let f=440*pow(2,Double(key-69)/12)
            var phase=0.0
            let start=Int(rate*n.start)
            let level=Double(n.velocity)/127.0
            for j in 0..<count where start+j<pcm.count {
                let t=Double(j)/rate,u=Double(j)/Double(count)
                let bend=1-0.115*exp(-t*46)-0.08*pow(u,5)+0.014*sin(t*35)*min(1,t*6)
                phase+=tau*f*bend/rate
                let open=min(1,min(u*4.3,(1-u)*2.4))
                let body=sin(phase)*(0.75-0.31*open)+0.33*sin(phase*2)
                let vowel=0.22*sin(phase*3)+0.12*sin(phase*4)+0.09*sin(phase*5)
                let nasal=0.10*sin(phase*6)+0.06*sin(phase*7)
                let shape=body+open*vowel+nasal*exp(-pow((u-0.2)*6,2))
                let envelope=min(1,min(t*110,(1-u)*Double(count)/300))*(0.45+0.55*open)
                pcm[start+j]=Int16(clamping:Int(19000*level*shape*envelope))
            }
        }
        var wav=Data()
        func tag(_ x:String){wav.append(contentsOf:x.utf8)}
        func number<T:FixedWidthInteger>(_ x:T) {var y=x.littleEndian;withUnsafeBytes(of:&y){wav.append(contentsOf:$0)}}
        tag("RIFF");number(UInt32(pcm.count*2+36));tag("WAVEfmt ");number(UInt32(16));number(UInt16(1));number(UInt16(1))
        number(UInt32(rate));number(UInt32(rate*2));number(UInt16(2));number(UInt16(16));tag("data");number(UInt32(pcm.count*2))
        pcm.withUnsafeBytes{wav.append(contentsOf:$0)}
        return wav
    }
}

enum Delivery {
    // Preserve ordinary bracketed text. Only remove known performance cues.
    static let cue=try! NSRegularExpression(pattern:#"(?i)\[(?:(?:softly|quietly|loudly|nervously|briefly) )?(?:laughs?|laughter|laughing|chuckles?|chuckling|giggles?|giggling|snickers?|sighs?|gasp[s]?|gasps for air|breathes?|inhales?|exhales?|whispers?|whispering|clears throat|purrs?|meows?|צוחק|מגחך|נאנח|צחוק|מגרגר)(?: [a-z ]{1,24})?\]"#)
    static func caption(_ value:String)->String {
        guard value.contains("[") else{return value}
        return cue.stringByReplacingMatches(in:value,range:NSRange(value.startIndex...,in:value),withTemplate:"").trimmingCharacters(in:.whitespaces)
    }
}

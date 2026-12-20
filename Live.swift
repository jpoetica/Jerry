import AVFoundation
import Foundation

final class LiveCall {
    let process=Process(), input=Pipe(), output=Pipe()
    private var engine=AVAudioEngine(), node=AVAudioPlayerNode()
    private var direct: DirectMic?
    private var lastSignal=Date.distantPast
    private var lastPacket=Date.distantPast
    private var since=Date()
    private var monitor: Timer?
    var compatibility:Bool { direct != nil }
    private var echoGateUntil=0.0
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
    private var sink: AVAudioSinkNode?
    let sender=DispatchQueue(label:"jerry.mic",qos:.userInitiated)
    private let playback=DispatchQueue(label:"jerry.playback",qos:.userInteractive)
    private var canPlay=false
    private var outputMuted=false
    private var outputEffect="clean"
    private var outputMix=0.5
    private var detector=InterruptionDetector()
    private var duckUntil=0.0
    private var lastSpeech=0.0
    private var currentGain:Float=1
    func syncControls(){
        guard let studio else{return}
        let post=studio.post,cat=studio.comedyOnly
        let muted=studio.muted, effect=studio.effect, mix=studio.mix
        playback.async {
            self.effects.controls=post;self.effects.expressive=cat
            self.outputMuted=muted
            self.outputEffect=effect
            self.outputMix=mix
            self.node.volume=muted ? 0:self.currentGain
        }
    }
    private func resumePlayback(){
        syncControls()
        playback.sync {
            node.play()
            canPlay=true
        }
    }
    private func stopPlayback(){
        playback.sync {
            canPlay=false
            generation+=1
            articulation=Articulation()
            node.stop()
            pending=0
            currentGain=1
            duckUntil=0
            lastSpeech=0
        }
    }
    var buffer=Data()
    var live=false
    var ended=false
    var lastRole=""
    var partial=""
    weak var studio:Studio?
    let effects=Effects(rate:48000)
    var lastMeter=Date.distantPast
    var pending=0
    var articulation=Articulation()
    var generation=0
    func sceneEvent(_ line:String){
        guard live,!ended,studio?.connected==true else{return}
        let message="ui:"+line.replacingOccurrences(of:"\n",with:" ")+"\n"
        sender.async {
            guard !self.ended,self.process.isRunning,self.studio?.connected==true else{return}
            try? self.input.fileHandleForWriting.write(contentsOf:Data(message.utf8))
        }
    }
    func switchVoice(_ name:String){reconnect("voice:"+name)}
    func switchAvatar(_ index:Int){reconnect("avatar:"+String(index))}
    private func reconnect(_ command:String){
        guard let studio,live,!ended else{return}
        studio.connected=false
        studio.phrase=""
        studio.volume=0
        studio.speaker = -1
        partial=""
        stopPlayback()
        sender.async {
            try? self.input.fileHandleForWriting.write(contentsOf:Data((command+"\n").utf8))
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+20){ [weak self] in
            guard let self,!self.ended,self.studio?.connected==false else{return}
            self.studio?.hangup("עדכון השיחה נכשל. נסה להתקשר שוב")
        }
    }
    var lastVoice=Date.distantPast
    init(_ studio:Studio){ self.studio=studio }

    func prepare() throws {
        guard let studio else {return}
        process.executableURL=studio.root.appendingPathComponent(".venv/bin/python")
        process.arguments=["-u",studio.root.appendingPathComponent("call.py").path,"--standby"]
        process.currentDirectoryURL=studio.root
        process.standardInput=input
        process.standardOutput=output
        output.fileHandleForReading.readabilityHandler={ [weak self] file in
            let bytes=file.availableData
            if bytes.isEmpty {file.readabilityHandler=nil;return}
            self?.playback.async {self?.read(bytes)}
        }
        process.terminationHandler={ [weak self] _ in DispatchQueue.main.async {
            guard let self,!self.ended,self.studio?.call===self else {return}
            self.studio?.hangup("השיחה הסתיימה")
        }}
        try process.run()
    }
    func connect() throws {
        guard let studio else{return}
        if !process.isRunning {try prepare()}
        let avatar=UserDefaults.standard.object(forKey:"cStyle") as? Int ?? 1
        try input.fileHandleForWriting.write(contentsOf:Data("begin:\(studio.liveVoice):\(avatar)\n".utf8))
        if let history=try? JSONSerialization.data(withJSONObject:studio.memory) {
            try input.fileHandleForWriting.write(contentsOf:Data(("context:"+history.base64EncodedString()+"\n").utf8))
        }
        // Prepare the audio graph while WebRTC negotiates. Capture only starts on connection.
        do {try prepareAudio()} catch {try useIndependentDevices()}
        DispatchQueue.main.asyncAfter(deadline:.now()+18){ [weak self] in
            guard let self,!self.live,!self.ended else{return}
            self.studio?.hangup("אין חיבור לקול בזמן אמת. נסה שוב")
        }
    }

    func prepareAudio() throws {
        engine.attach(node)
        engine.connect(node,to:engine.mainMixerNode,format:format)
        if compatibility { engine.prepare();return }
        let recorder=engine
        let source=recorder.inputNode
        if !compatibility {try source.setVoiceProcessingEnabled(true)}
        let hardware=source.outputFormat(forBus:0)
        guard hardware.sampleRate>0,hardware.channelCount>0 else {throw CocoaError(.fileReadUnknown)}
        let rate=hardware.sampleRate
        let capture=AVAudioSinkNode { [weak self] _,frameCount,list in
            guard let self,let bytes=list.pointee.mBuffers.mData else{return noErr}
            guard list.pointee.mBuffers.mDataByteSize >= frameCount * 4 else{return noErr}
            let channel=bytes.assumingMemoryBound(to:Float.self)
            let samples=Array(UnsafeBufferPointer(start:channel,count:Int(frameCount)))
            self.forward(samples,rate:rate)
            return noErr
        }
        sink=capture
        recorder.attach(capture)
        recorder.connect(source,to:capture,format:hardware)

        engine.prepare()
    }
    private func forward(_ samples:[Float],rate:Double){
            self.sender.async {
                guard !self.ended,!samples.isEmpty,self.process.isRunning,self.studio?.connected==true,self.studio?.micMuted==false,self.studio?.player==nil,self.studio?.attention.blocksSpeech==false else{return}
                if CACurrentMediaTime()<self.echoGateUntil {return}
                let count=Int((Double(samples.count)*48000/rate).rounded())
                var pcm=[Int16](repeating:0,count:count)
                var energy:Float=0
                var peak:Float=0
                for i in 0..<count {
                    let value=samples[min(samples.count-1,Int(Double(i)*rate/48000))] * (self.compatibility ? 2.0 : 1.0)
                    energy+=value*value
                    peak=max(peak,abs(value))
                    pcm[i]=Int16(max(-1,min(1,value))*32767)
                }
                var line=pcm.withUnsafeBytes {Data($0).base64EncodedData()}
                line.append(10)
                try? self.input.fileHandleForWriting.write(contentsOf:line)
                let rms=sqrt(energy/Float(max(1,count)))
                if self.detector.hearsSpeech(rms:rms,samples:count) {
                    self.playback.async {
                        let now=CACurrentMediaTime()
                        if now-self.lastSpeech<0.24 {self.duckUntil=now+0.21}
                    }
                }
                let level=min(1,Double(peak)*4)
                DispatchQueue.main.async {
                    if !self.ended,self.studio?.player==nil,Date().timeIntervalSince(self.lastVoice)>0.18,Date().timeIntervalSince(self.lastMeter)>0.032 {
                        self.lastMeter=Date()
                        if self.studio?.speaker != -2 {self.studio?.speaker = -2}
                        if abs((self.studio?.volume ?? 0)-level)>0.025 {self.studio?.volume=level}
                    }
                }
            }
    }
    // Plain, independent I/O allows different hardware rates without a system-wide change.
    private func useIndependentDevices() throws {
        engine.stop()
        sink=nil
        playback.sync {
            node=AVAudioPlayerNode()
            engine=AVAudioEngine()
            direct=DirectMic { [weak self] samples in self?.forward(samples,rate:48000) }
        }
        try prepareAudio()
    }
    func startAudio() throws {
        do {try engine.start()} catch {
            guard !compatibility else {throw error}
            try useIndependentDevices()
            try engine.start()
        }
        try direct?.start()
        live=true
        resumePlayback()
        studio?.connected=true
        since=Date()
        monitor=Timer.scheduledTimer(withTimeInterval:0.4,repeats:true){ [weak self] _ in self?.checkInput() }
    }
    private func checkInput(){
        guard let studio,!ended,studio.call===self else{return}
        let now=Date()
        guard studio.connected,!studio.micMuted,!studio.attention.blocksSpeech,studio.player==nil,
            now.timeIntervalSince(lastVoice)>0.55 else {since=now;studio.inputStatus="";return}
        let elapsed=now.timeIntervalSince(since)
        let absent=now.timeIntervalSince(lastPacket)>1.5
        if !compatibility && ((absent && elapsed>2) || (elapsed>4 && lastSignal<since)) {
            stopPlayback()
            do {
                try useIndependentDevices()
                try engine.start()
                try direct?.start()
                resumePlayback()
                since=Date()
                studio.inputStatus="בודק שוב את המיקרופון…"
            } catch {studio.hangup("לא ניתן להפעיל את המיקרופון. בדוק את התקן הקלט במק.")}
            return
        }
        let message:String
        if now.timeIntervalSince(lastSignal)<0.8 {message="בשיחה · קולט קול"}
        else if elapsed>2 && absent {message="לא מגיע שמע מהמיקרופון · בדוק את הקלט במק"}
        else if elapsed>4 && now.timeIntervalSince(lastSignal)>4 {message="מגיע שקט · בדוק את עוצמת הקלט במק"}
        else if absent {message="בודק את המיקרופון…"}
        else {message="בשיחה · מקשיב"}
        if studio.inputStatus != message {studio.inputStatus=message}
    }

    // Audio never waits for SwiftUI layout, caption updates or rendering.
    private func read(_ data:Data){
        buffer.append(data)
        while let end=buffer.firstIndex(of:10){
            let line=buffer.prefix(upTo:end)
            buffer.removeSubrange(...end)
            guard let obj=try? JSONSerialization.jsonObject(with:line) as? [String:Any] else {continue}
            if let encoded=obj["pcm"] as? String,let bytes=Data(base64Encoded:encoded){
                play(bytes)
            } else {
                DispatchQueue.main.async { [weak self] in self?.event(obj) }
            }
        }
    }
    private func event(_ obj:[String:Any]){
        guard !ended,let studio else{return}
        if let peak=obj["micPeak"] as? Int {
            lastPacket=Date()
            if peak>100 {lastSignal=lastPacket}
            return
        }
        if obj["visionError"] != nil {studio.warning="התמונה לא נותחה. נסו שוב בעוד רגע";return}
        if let camera=obj["visionOK"] as? Bool {if camera {studio.attention.markSeen()};return}
        if obj["uiError"] != nil {studio.warning="הקול לא קיבל את עדכון הבמה";return}
        if let message=obj["problem"] as? String {studio.hangup(message);return}
        if obj["connected"] != nil {
            if live {resumePlayback();studio.connected=true;return}
            do {try startAudio()} catch {studio.hangup("לא ניתן להפעיל שמע גם במצב גיבוי. בדוק את הקלט והפלט בהגדרות הצליל במק ונסה שוב (\((error as NSError).code))")}
        }
        guard studio.connected else{return}
        guard let role=obj["role"] as? String else{return}
        if role != lastRole {partial="";lastRole=role}
        partial+=obj["delta"] as? String ?? ""
        let raw=obj["final"] as? String ?? partial
        let text=role=="user" ? raw:Delivery.caption(raw)
        if role=="user" {
            studio.question=text
            if studio.speaker != 0 {studio.phrase=text;studio.answers=["",""]}
        } else {
            studio.answers[0]=text;studio.phrase=text
        }
        if obj["final"] != nil {
            studio.remember(role,text)
            if role=="user" {studio.receiveUser(text)}
            else {studio.journal.add("Codex",text)}
            partial=""
        }
    }
    func play(_ data:Data){
        guard canPlay,!outputMuted else{return}
        let count=AVAudioFrameCount(data.count/2)
        guard let block=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:count),let dst=block.floatChannelData?[0] else{return}
        block.frameLength=count
        var peak:Float=0
        data.withUnsafeBytes { bytes in
            for i in 0..<Int(count) {
                dst[i]=Float(bytes.loadUnaligned(fromByteOffset:2*i,as:Int16.self))/32768
                peak=max(peak,abs(dst[i]))
            }
        }
        articulation.analyze(UnsafeBufferPointer(start:dst,count:Int(count)),rate:48000)
        let current=articulation
        let sequence=generation
        let voiced=peak>0.009
        let now=CACurrentMediaTime()
        if voiced {
            lastSpeech=now
            if compatibility {
                let deadline=now+0.16+Double(pending+1)*Double(count)/48000
                sender.async {self.echoGateUntil=max(self.echoGateUntil,deadline)}
            }
        }
        else if now-lastSpeech>0.14 {articulation=Articulation()}
        let gain:Float=now<duckUntil ? 0.16:1
        if abs(gain-currentGain)>0.001 {
            currentGain+=(gain-currentGain)*(gain<currentGain ? 0.83:0.31)
            node.volume=currentGain
        }
        if pending>=5 && !voiced && (outputEffect=="clean" || now-lastSpeech>0.55) {return}
        effects.apply(dst,count:Int(count),effect:outputEffect,mix:outputMix)
        pending+=1
        node.scheduleBuffer(block,completionCallbackType:.dataRendered){ [weak self] _ in
            self?.playback.async { [weak self] in
                guard let self,self.generation==sequence else{return}
                self.pending-=1
                DispatchQueue.main.async { [weak self] in
                guard let self,!self.ended,let studio=self.studio,studio.connected,!studio.muted,studio.player==nil else{return}
                let now=Date()
                if voiced {
                    self.lastVoice=now
                    if studio.speaker != 0 {studio.speaker=0}
                }
                if studio.speaker==0 && now.timeIntervalSince(self.lastMeter)>0.016 {
                    self.lastMeter=now
                    studio.shape=current
                    studio.volume=current.opening
                }
                }
            }
        }
    }
    func close(){
        if !partial.isEmpty,let studio {
            studio.journal.add(lastRole=="user" ? "המשתמש":"Codex",lastRole=="user" ? partial:Delivery.caption(partial))
            partial=""
        }
        ended=true
        if live {stopPlayback()}
        monitor?.invalidate(); monitor=nil
        direct?.stop()
        engine.stop()
        sender.async {
            try? self.input.fileHandleForWriting.write(contentsOf:Data("end\n".utf8))
            try? self.input.fileHandleForWriting.close()
        }
        let child=process
        DispatchQueue.main.asyncAfter(deadline:.now()+15){if child.isRunning {child.terminate()}}
    }
}

struct InterruptionDetector {
    private var noise:Float=0.002
    private var sustained=0
    private var votes=0
    mutating func hearsSpeech(rms:Float,samples:Int)->Bool {
        if rms>max(0.015,noise*3.8) {
            sustained=min(4800,sustained+samples)
            votes+=1
        } else {
            noise+=0.04*(min(rms,0.012)-noise)
            sustained=max(0,sustained-2*samples)
            votes=max(0,votes-2)
        }
        // Strong sustained onsets can interrupt before the conservative 70 ms threshold.
        return sustained>=3360 || (sustained>=840 && votes>=2 && rms>max(0.055,noise*8))
    }
}

// Use a capture session independent of the output device and its sample rate.
private final class DirectMic:NSObject,AVCaptureAudioDataOutputSampleBufferDelegate {
    private let session=AVCaptureSession()
    private let queue=DispatchQueue(label:"jerry.capture",qos:.userInitiated)
    private let deliver:([Float])->Void
    init(_ deliver:@escaping ([Float])->Void){self.deliver=deliver;super.init()}
    func start() throws {
        guard let device=AVCaptureDevice.default(for:.audio) else {throw CocoaError(.fileReadUnknown)}
        let source=try AVCaptureDeviceInput(device:device)
        let output=AVCaptureAudioDataOutput()
        output.audioSettings=[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,
            AVNumberOfChannelsKey:1,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,
            AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false]
        guard session.canAddInput(source) else {throw CocoaError(.fileReadUnknown)}
        session.addInput(source)
        guard session.canAddOutput(output) else {throw CocoaError(.fileReadUnknown)}
        session.addOutput(output)
        output.setSampleBufferDelegate(self,queue:queue)
        session.startRunning()
        guard session.isRunning else {throw CocoaError(.fileReadUnknown)}
    }
    func stop(){session.stopRunning()}
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection){
        guard let buffer=CMSampleBufferGetDataBuffer(sampleBuffer) else{return}
        let size=CMBlockBufferGetDataLength(buffer)
        guard size>0,size%2==0 else{return}
        var pcm=[Int16](repeating:0,count:size/2)
        let result=pcm.withUnsafeMutableBytes {CMBlockBufferCopyDataBytes(buffer,atOffset:0,dataLength:size,destination:$0.baseAddress!)}
        if result==noErr {deliver(pcm.map {Float($0)/32768})}
    }
}

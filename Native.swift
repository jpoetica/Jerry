import SwiftUI
import AVFoundation

final class Studio:NSObject,ObservableObject,AVAudioPlayerDelegate {
    let attention=Attention()
    let journal=Journal()
    @Published var ready=false
    @Published var waiting=false
    func startup(){
        guard !ready,!waiting else{return}
        waiting=true
        start()
        ready=backend.isRunning
        waiting=false
        if ready {prepareCall()}
    }
    @Published var post:SIMD4<Float> = {
        let values=UserDefaults.standard.array(forKey:"jerry.post") as? [NSNumber] ?? []
        return values.count==4 ? SIMD4<Float>(values.map{$0.floatValue}) : .zero
    }() {
        didSet {
            UserDefaults.standard.set((0..<4).map{post[$0]},forKey:"jerry.post")
            call?.syncControls()
        }
    }
    @Published var mode=0
    @Published var liveVoice=UserDefaults.standard.string(forKey:"jerry.liveVoice") ?? "cove"
    @Published var micMuted=false {didSet {if !micMuted {purr?.stop()}}}
    @Published var effect=UserDefaults.standard.string(forKey:"jerry.effect") ?? "clean" {
        didSet {UserDefaults.standard.set(effect,forKey:"jerry.effect");call?.syncControls()}
    }
    @Published var mix=UserDefaults.standard.object(forKey:"jerry.mix") as? Double ?? 0.5 {
        didSet {UserDefaults.standard.set(mix,forKey:"jerry.mix");call?.syncControls()}
    }
    func selectVoice(_ name:String){
        guard liveVoice != name,call == nil || connected else {return}
        liveVoice=name
        UserDefaults.standard.set(name,forKey:"jerry.liveVoice")
        call?.switchVoice(name)
    }
    var standby:LiveCall?
    func prepareCall(){
        guard standby==nil else{return}
        let next=LiveCall(self)
        do {try next.prepare();standby=next} catch {standby=nil}
    }
    @Published var call:LiveCall?
    @Published var inputStatus=""
    @Published var connected=false {didSet {if !connected {inputStatus=""}}}
    func hangup(_ message:String=""){
        call?.close()
        call=nil;connected=false;micMuted=false;phrase="";warning=message
        prepareCall()
        silence()
    }
    func phone(){
        if call != nil {hangup();return}
        silence();phrase="";warning="";question="";answers=["",""]
        let session=standby ?? LiveCall(self)
        standby=nil
        call=session
        if comedyOnly && !muted {
            hello=try? AVAudioPlayer(data:CatSong.greeting)
            hello?.volume=0.39;hello?.play()
        }
        AVCaptureDevice.requestAccess(for:.audio){ok in DispatchQueue.main.async {
            guard self.call===session else{return}
            guard ok else {self.hangup("אפשר גישה למיקרופון עבור Jerry בהגדרות הפרטיות");return}
            do {try session.connect()} catch {self.hangup(error.localizedDescription)}
        }}
    }
    @Published var busy=false
    @Published var mic=false
    @Published var muted=false { didSet {if muted {purr?.stop();hello?.stop();stopSong()};call?.syncControls()} }
    @Published var warning=""
    @Published var answers=["",""]
    @Published var phrase=""
    @Published var question=""
    @Published var speaker = -1
    @Published var volume=0.0
    @Published var shape=Articulation()
    var localShapes=[Articulation]()
    var memory=[[String:String]]()
    var comedyOnly:Bool {
        let prefs=UserDefaults.standard
        let c=prefs.integer(forKey:"cStyle")>=8
        let a=prefs.integer(forKey:"aStyle")>=8
        return mode==0 ? c : mode==1 ? a : c && a
    }
    func receiveUser(_ text:String){
        let defaults=UserDefaults.standard
        if ((mode != 1 && defaults.integer(forKey:"cStyle")==9) || (mode != 0 && defaults.integer(forKey:"aStyle")==9)),
           let place=Scenery.destination(text){Scenery.shared.request(place)}
        if comedyOnly {journal.add("המשתמש",text)}
        else {journal.request(text)}
    }
    func remember(_ role:String,_ text:String){
        guard !text.isEmpty else{return}
        memory.append(["role":role,"text":String(text.prefix(650))])
        if memory.count>8 {memory.removeFirst()}
    }
    let sourceRoot=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Jerry/Engine")
    let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Jerry/Engine")
    let backend=Process(), input=Pipe(), output=Pipe()
    var recordingURL:URL {root.appendingPathComponent("voice.wav")}
    var recorder:AVAudioRecorder?
    var player:AVAudioPlayer?
    var clips=[(Data,Int,String)]()
    var token=0
    var buffer=Data()
    var timer:Timer?
    @Published var songJaw=0.0
    @Published private(set) var singing=false
    private var tunePlayer:AVAudioPlayer?
    private var songKey=UUID()
    private var hello:AVAudioPlayer?
    func stopSong(){
        songKey=UUID()
        tunePlayer?.stop(); tunePlayer=nil
        singing=false; songJaw=0
    }
    func sing(_ url:URL?=nil) {
        if singing && url==nil {stopSong();return}
        stopSong()
        guard !mic,!muted else {warning="אפשר לשיר כשהשמע פעיל ואין הקלטה";return}
        let key=songKey
        singing=true
        DispatchQueue.global(qos:.userInitiated).async {
            let wav=try? url.map {try CatSong.render(CatSong.melody($0))} ?? CatSong.tune
            DispatchQueue.main.async { [weak self] in
                guard let self,self.songKey==key else{return}
                guard let wav,let sound=try? AVAudioPlayer(data:wav) else {
                    self.stopSong();self.warning="נדרש קובץ MIDI עם תווי מנגינה, עד 2 מ״ב";return
                }
                self.tunePlayer=sound
                sound.volume=self.call==nil ? 0.77:0.47
                sound.isMeteringEnabled=true
                if !sound.play(){self.stopSong()}
            }
        }
    }
    func thank(_ name:String){
        if connected {call?.sceneEvent("snack:"+name)}
        guard ready,!busy,!mic else{return}
        if !muted {send(["snack":true,"snackName":name])}
    }
    private var purr:AVAudioPlayer?
    @objc private func pet(_ notification:Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self,!self.muted,!self.mic,!self.busy,
                  self.call == nil || self.connected,
                  self.purr?.isPlaying != true else{return}
            if self.purr == nil {self.purr=try? AVAudioPlayer(data:PetPurr.clip)}
            self.purr?.volume=self.call != nil ? 0.34 : self.speaker>=0 ? 0.38 : 0.78
            self.purr?.currentTime=0
            self.purr?.play()
        }
    }
    func start(){
        NotificationCenter.default.addObserver(self,selector:#selector(pet(_:)),name:Notification.Name("JerryPet"),object:nil)
        DispatchQueue.global(qos:.utility).async { _ = PetPurr.clip; _ = CatSong.greeting; _ = CatSong.tune }

        backend.executableURL=root.appendingPathComponent(".venv/bin/python")
        backend.arguments=["-u",root.appendingPathComponent("engine.py").path]
        backend.currentDirectoryURL=root
        var env=ProcessInfo.processInfo.environment
        env["HF_HUB_OFFLINE"]="1"
        env["PYTHONDONTWRITEBYTECODE"]="1"
        backend.environment=env
        backend.standardInput=input
        backend.standardOutput=output
        output.fileHandleForReading.readabilityHandler={ [weak self] file in
            let bytes=file.availableData
            if bytes.isEmpty {file.readabilityHandler=nil;return}
            DispatchQueue.main.async {self?.read(bytes)}
        }
        backend.terminationHandler={ _ in DispatchQueue.main.async {self.busy=false;self.warning="המנוע נסגר. פתח את ג׳רי מחדש"} }
        do {try backend.run()} catch {warning=error.localizedDescription}
        timer=Timer.scheduledTimer(withTimeInterval:0.02,repeats:true){ [weak self] _ in self?.meter() }
    }
    func meter(){
        if let tune=tunePlayer {
            if tune.isPlaying {
                tune.updateMeters()
                let target=max(0,min(1,Double(tune.averagePower(forChannel:0)+40)/27))
                songJaw += 0.58*(target-songJaw)
            } else {stopSong()}
        }
        if let call, connected, player==nil, Date().timeIntervalSince(call.lastVoice)>0.18,
           speaker==0 || ((micMuted || attention.blocksSpeech) && volume>0) {
            speaker = -2
            shape=Articulation()
            volume=0
        }
        if let r=recorder {
            r.updateMeters()
            volume=min(1,pow(10,Double(r.averagePower(forChannel:0)+15)/25))
            if r.currentTime>=120 {submit("",voice:true)}
        } else if let p=player {
            let index=Int(p.currentTime*50)
            if localShapes.indices.contains(index) {
                shape=localShapes[index]
                volume=shape.opening
            }
        }
    }
    func read(_ data:Data){
        buffer.append(data)
        while let end=buffer.firstIndex(of:10){
            let line=buffer.prefix(upTo:end)
            buffer.removeSubrange(...end)
            guard let obj=try? JSONSerialization.jsonObject(with:line) as? [String:Any] else {continue}
            if let msg=obj["warning"] as? String {warning=msg}
            if let text=obj["transcript"] as? String {question=text;receiveUser(text)}
            if obj["done"] != nil {
                if busy && !question.isEmpty {
                    for (i,value) in answers.enumerated() where !value.isEmpty {
                        journal.add(i==0 ? "Codex":"Claude",value)
                    }
                }
                if busy && !question.isEmpty && mode==0 && !answers[0].isEmpty {
                    remember("user",question)
                    remember("assistant",answers[0])
                }
                busy=false
            }
            guard let id=obj["speaker"] as? Int else {continue}
            if let text=obj["answer"] as? String {answers[id]=Delivery.caption(text);if player==nil {phrase=answers[id]}}
            if let encoded=obj["audio"] as? String,obj["token"] as? Int == token,!muted,let data=Data(base64Encoded:encoded){
                clips.append((data,id,obj["phrase"] as? String ?? ""))
                if player==nil {playNext()}
            }
        }
    }
    @Published var localCaption=""
    func playNext(){
        localCaption=""
        player=nil;shape=Articulation();volume=0;speaker = -1
        guard !clips.isEmpty else {return}
        let (data,id,text)=clips.removeFirst()
        do {
            localShapes=Articulation.track(data,text:text)
            let rack=Effects(rate:22050)
            rack.controls=post; rack.expressive=comedyOnly
            let processed=rack.localClip(data,effect:effect,mix:mix)
            let sound=try AVAudioPlayer(data:processed)
            sound.delegate=self;sound.isMeteringEnabled=true
            speaker=id;phrase=text;player=sound
            if call != nil || answers[id].isEmpty || (comedyOnly && !answers[id].contains(text)) {localCaption=Delivery.caption(text)}
            if !sound.play(){player=nil;warning="לא ניתן לנגן את הקול"}
        } catch {warning=error.localizedDescription}
    }
    func audioPlayerDidFinishPlaying(_ player:AVAudioPlayer,successfully flag:Bool){
        if player===self.player {playNext()}
    }
    func silence(){
        purr?.stop();hello?.stop();stopSong()
        localCaption="";token+=1;shape=Articulation();player?.stop();player=nil;clips.removeAll();volume=0;speaker = -1
    }
    func send(_ obj:[String:Any]){
        var data=obj
        data["world"]=UserDefaults.standard.integer(forKey:"jerry.world")
        if obj["snack"]==nil, obj["aside"]==nil, obj["preview"]==nil, obj["new"]==nil, mode==0,let image=attention.freshJPEG() {data["camera"]=image}
        data["avatars"]=[UserDefaults.standard.object(forKey:"cStyle") as? Int ?? 1,UserDefaults.standard.integer(forKey:"aStyle")]
        data["provider"]=["Codex","Claude","Room"][mode]
        data["token"]=token
        data["mute"]=muted
        data["voices"]=[UserDefaults.standard.integer(forKey:"cVoice"),UserDefaults.standard.object(forKey:"aVoice") as? Int ?? 1]
        guard backend.isRunning,var bytes=try? JSONSerialization.data(withJSONObject:data) else {busy=false;warning="המנוע אינו זמין";return}
        bytes.append(10)
        do {try input.fileHandleForWriting.write(contentsOf:bytes)} catch {busy=false;warning=error.localizedDescription}
    }
    func submit(_ text:String,voice:Bool=false){
        guard !busy,voice || !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        recorder?.stop();recorder=nil;mic=false
        silence();phrase="";warning="";busy=true;answers=["",""];question=text
        if !voice {
            let oldTask=journal.pendingTask
            receiveUser(text)
            if !comedyOnly && (MediaRequest.parse(text) != nil || journal.pendingTask != oldTask) {
                busy=false
                return
            }
        }
        send(["text":text,"voice":voice])
    }
    func toggle(){
        if mic {submit("",voice:true);return}
        silence();warning=""
        busy=true
        AVCaptureDevice.requestAccess(for:.audio){ok in DispatchQueue.main.async{
            self.busy=false
            if ok {self.startMic()} else {self.warning="אפשר גישה למיקרופון עבור Jerry בהגדרות הפרטיות של המק"}
        }}
    }
    func startMic(){
        purr?.stop()
        let settings:[String:Any]=[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:16000,AVNumberOfChannelsKey:1,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false]
        do {
            let r=try AVAudioRecorder(url:recordingURL,settings:settings)
            r.isMeteringEnabled=true
            guard r.record() else {throw CocoaError(.fileWriteUnknown)}
            recorder=r;mic=true;speaker = -2
        } catch {warning=error.localizedDescription}
    }
    func cancel(){
        silence()
        if mic {recorder?.stop();recorder=nil;mic=false;try? FileManager.default.removeItem(at:recordingURL)}
    }
}
final class Delegate:NSObject,NSApplicationDelegate {
    let studio=Studio()
    var window:NSWindow!
    func applicationDidFinishLaunching(_ notification:Notification){
        let menu = NSMenu()
        let main = menu.addItem(withTitle:"Jerry",action:nil,keyEquivalent:"")
        main.submenu = NSMenu()
        main.submenu?.addItem(withTitle:"Quit Jerry",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = menu.addItem(withTitle:"Edit",action:nil,keyEquivalent:"")
        edit.submenu = NSMenu()
        for (title,key) in [("Cut","x"),("Copy","c"),("Paste","v"),("SelectAll","a")] {
            let name = title.prefix(1).lowercased() + title.dropFirst() + ":"
            edit.submenu?.addItem(withTitle:title,action:NSSelectorFromString(name),keyEquivalent:key)
        }
        NSApp.mainMenu = menu
        window = NSWindow(contentRect:NSMakeRect(0,0,930,760),styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named:.darkAqua)
        window.backgroundColor = .black
        window.minSize = NSSize(width:620,height:590)
        window.contentView = NSHostingView(rootView:Room(studio:studio,attention:studio.attention,journal:studio.journal))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        DispatchQueue.main.async {self.studio.startup()}
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationWillTerminate(_ n:Notification){studio.attention.stop();studio.call?.close();studio.standby?.close();studio.cancel();if studio.backend.isRunning{studio.backend.terminate()}}
}
@main struct Launch {
    static let delegate=Delegate()
    static func main(){
        UserDefaults.standard.register(defaults:["cStyle":9,"aStyle":9])
        let app=NSApplication.shared
        app.delegate=delegate;app.setActivationPolicy(.regular);app.run()
    }
}

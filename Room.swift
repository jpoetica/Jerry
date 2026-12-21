import SwiftUI

struct Room: View {
    @ObservedObject var scenery=Scenery.shared
    @ObservedObject var studio: Studio
    @ObservedObject var attention: Attention
    @ObservedObject var journal: Journal
    @State private var fullScreen=false
    @State private var draft = ""
    @State private var settings = false
    @State private var voices = false
    @State private var effects = false
    @State private var gallery=false
    @AppStorage("jerry.world") private var world=0
    @AppStorage("jerry.autoScene") private var autoScene=true
    @State private var robot=false
    @State private var eating=0.0
    @State private var snack=""
    @State private var tossed=Date.distantPast
    @State private var currentGame=""
    @State private var banter=""
    @State private var feedMenu=false
    @State private var automaticRobot=UUID()
    @State private var intro=0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("jerry.comments") private var audible=true
    private var duringGame:Bool {!game.isEmpty}
    private var catID:Int {ids.first(where:{[cStyle,aStyle][$0]==9}) ?? 0}
    private var catSlot:Int {ids.firstIndex(of:catID) ?? 0}
    private func menu(_ page:Int){
        if windowShare.active {windowShare.stop()}
        tab=page;panel=true
    }
    private var canFeed:Bool {snack.isEmpty && !studio.busy && !studio.mic && !studio.singing && studio.speaker<0 && (!inCall || studio.connected)}
    private var warm:Color {Finish.gold}
    private var opening:String {
        let lines=["מי הזיז לי את השמש?!!!","מי הזמין אותי לפגישה עם עכבר?","לא ישנתי. שמרתי על הכרית.","איפה הגלידה שהזמנתי?"]
        return lines[intro%lines.count]
    }
    @State private var game=""
    @StateObject private var windowShare=WindowShare()
    @State private var panel=false
    @State private var tab=0
    @State private var lastQuip=Date.distantPast
    @State private var lastImage=Date.distantPast
    @State private var token=UUID()
    private var catVisible:Bool {ids.contains(where:{[cStyle,aStyle][$0]==9})}
    private func describe(){
        guard cStyle==9,studio.connected else{return}
        let menu=panel ? ["במה","משחקים","טלפון","סטודיו"][tab] : (gallery ? "בחירת דמות":voices ? "קולות":effects ? "אפקטים":feedMenu ? "אוכל":"סגור")
        let board=WorldMenu.games.firstIndex(of:currentGame).map{WorldMenu.titles[$0]} ?? "אין"
        let place=scenery.label.isEmpty ? WorldMenu.places[world]:scenery.label
        studio.call?.sceneEvent("נוף "+place+" · תפריט "+menu+" · משחק "+board+" · גוף "+(robot ? "רובוט":"רגיל")+" · שינוי נוף אוטומטי "+(autoScene ? "פעיל":"כבוי")+" · שיתוף תמונה "+(attention.sharing ? "כן":"לא"))
    }
    private func frame(){
        guard studio.connected,studio.mode==0,!studio.micMuted,!attention.blocksSpeech,Date().timeIntervalSince(lastImage)>14,let photo=attention.freshJPEG() else{return}
        lastImage=Date()
        studio.call?.sceneEvent("jpeg:"+photo)
    }
    private func activity(_ key:String){
        panel=false
        if WorldMenu.games.contains(key){if currentGame != key {banter="";currentGame=key;game=key};return}
        if key=="share" {windowShare.start(studio);return}
        if key=="song" {studio.sing();return}
        if key=="midi" {
            let picker=NSOpenPanel()
            picker.allowedContentTypes=[.midi]
            picker.begin {result in if result == .OK,let url=picker.url {studio.sing(url)}}
            return
        }
        guard canFeed else{return}
        feedMenu=false
        let food=key=="🐟" ? "דג":(key=="🍦" ? "גלידה":"חטיף")
        let id=UUID()
        token=id;tossed=Date();snack=key
        let beats:[Double]=[0.18,0.75,0.91,0.12,0.43,0.06,0.28,0]
        for (i,f) in beats.enumerated(){
            let delay=0.23+Double(i)*0.105
            DispatchQueue.main.asyncAfter(deadline:.now()+delay){
                guard id==token else{return}
                eating=f
                if i==7 {snack="";studio.thank(food)}
            }
        }
    }
    private func listen(_ text:String,previous:String) {
        let line=text.lowercased()
        let cues=["חזרנו הביתה","עכשיו אנחנו בחלל","עברנו ליער","עברנו לחוף","יורד שלג"]
        if scenery.pending.isEmpty,scenery.label.isEmpty,autoScene,let index=cues.firstIndex(where:{line.contains($0) && !previous.contains($0)}) {world=index}
        if magic,line.contains("עכשיו אני רובוט") && !previous.contains("עכשיו אני רובוט") {
            if !robot {
                let id=UUID();automaticRobot=id;robot=true
                DispatchQueue.main.asyncAfter(deadline:.now()+9){if automaticRobot==id {robot=false}}
            }
        }
        if line.contains("הנה שיר במיאו") && !previous.contains("הנה שיר במיאו") && !studio.singing {studio.sing()}
        if line.contains("בוא נשחק"),game.isEmpty {
            for (i,name) in WorldMenu.titles.enumerated() where line.contains(name) && !previous.contains(name){activity(WorldMenu.games[i]);break}
        }
    }
    private func quip(_ id:String,_ comment:String){
        guard !game.isEmpty,!comment.isEmpty,catVisible else{return}
        currentGame=id
        banter=comment
        if let i=WorldMenu.games.firstIndex(of:id){studio.call?.sceneEvent("משחק "+WorldMenu.titles[i]+" · תגובה "+comment)}
        guard studio.ready,audible,!studio.singing,Date().timeIntervalSince(lastQuip)>10,!studio.busy,!studio.mic,!studio.muted,(studio.speaker == -1 || (studio.connected && studio.speaker == -2 && studio.volume<0.05)) else{return}
        lastQuip=Date()
        if !inCall || (studio.connected && !studio.micMuted && !attention.blocksSpeech) {studio.send(["aside":comment])}
    }
    private var sceneLabel:String {
        if !scenery.pending.isEmpty {return "יוצר נוף · "+String(scenery.pending.prefix(35))}
        if !scenery.notice.isEmpty {return "יצירת הנוף נכשלה · פתחו סטודיו"}
        return scenery.label.isEmpty ? WorldMenu.places[world]:String(scenery.label.prefix(45))
    }
    private var stage:some View {
        Stage(ids:ids,styles:[cStyle,aStyle],level:studio.volume,speaker:studio.speaker,phrase:studio.phrase,busy:studio.busy,shape:studio.shape,live:inCall && studio.connected,pose:attention.pose,outfits:outfits,worldIndex:world,eating:eating,robot:robot,songJaw:studio.songJaw)
            .accessibilityHidden(true)
            .overlay {
                if !snack.isEmpty {TreatFlight(food:snack,start:tossed,count:ids.count,slot:catSlot)}
            }
    }
    private func actionIcon(_ icon:String,_ label:String,_ action:@escaping()->Void)->some View {
        Button(action:action){
            Image(systemName:icon).font(.system(size:16,weight:.medium)).frame(width:36,height:36)
        }.buttonStyle(KeyStyle()).foregroundStyle(Finish.ice).help(label).accessibilityLabel(label)
    }
    private var quickBar:some View {
        VStack(spacing:4){
            actionIcon("gamecontroller.fill","משחקים"){menu(1)}
            actionIcon("fish.fill","להאכיל את ג׳רי"){feedMenu.toggle()}
                .disabled(!canFeed)
                .popover(isPresented:$feedMenu){
                    HStack(spacing:6){
                        ForEach(["🐟","🍦","🍗"],id:\.self){icon in
                            Button {activity(icon)} label:{
                                VStack {Text(icon).font(.system(size:30));Text(icon=="🐟" ? "דג":icon=="🍦" ? "גלידה":"חטיף").font(.callout)}
                                .frame(width:68,height:67)
                            }.buttonStyle(KeyStyle())
                        }
                    }.padding(10).background(Finish.ink).preferredColorScheme(.dark)
                }
            actionIcon(studio.singing ? "stop.fill":"music.note",studio.singing ? "הפסק שירה":"שיר במיאו"){activity("song")}
                .disabled(!studio.singing && (studio.mic || studio.busy || studio.muted || studio.speaker>=0))
        }.padding(5).background(Color.black.opacity(0.57),in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(Finish.edge))
    }
    private var worldButton:some View {
        Button {menu(0)} label:{
            HStack(spacing:7){
                Image(systemName:"pawprint.fill").foregroundStyle(Finish.gold)
                Text("העולם של ג׳רי").font(.system(size:13,weight:.semibold))
                Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).foregroundStyle(Finish.soft)
            }.padding(.horizontal,12).frame(height:34)
                .background(Color.black.opacity(0.59),in:Capsule()).overlay(Capsule().stroke(Finish.edge))
        }.buttonStyle(KeyStyle()).accessibilityLabel("העולם של ג׳רי")
        .popover(isPresented:$panel){WorldMenu(studio:studio,place:$world,auto:$autoScene,robot:$robot,tab:$tab,choose:activity)}
    }
    private var gameSide:some View {
        VStack(spacing:10){
            worldButton
            Spacer(minLength:0)
            stage.aspectRatio(1.06,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:19))
            Text("ג׳רי").font(.headline).foregroundStyle(Finish.gold)
            Text(studio.localCaption.isEmpty ? banter:studio.localCaption)
                .font(.system(size:15,weight:.medium)).multilineTextAlignment(.center).lineLimit(4)
                .fixedSize(horizontal:false,vertical:true).padding(.horizontal,6).frame(minHeight:44)
            Spacer(minLength:0)
            HStack(spacing:10){
                actionIcon(audible ? "bubble.left.fill":"bubble.left","תגובות קוליות במשחק"){audible.toggle()}
                actionIcon("gamecontroller.fill","משחק אחר"){menu(1)}
            }
            Button {game="";currentGame="";banter=""} label:{
                Label("סיום משחק",systemImage:"xmark").font(.system(size:13,weight:.medium)).padding(.horizontal,12).frame(height:34)
                    .background(.white.opacity(0.08),in:Capsule())
            }.buttonStyle(KeyStyle())
        }.frame(minWidth:150,idealWidth:185,maxWidth:240).padding(.vertical,6)
    }
    private var playground:some View {
        Group{
            if duringGame {
                GeometryReader {geometry in
                    HStack(spacing:12){
                        gameSide.frame(width:min(240,max(150,geometry.size.width*0.22)))
                        CardRoom(game:game,report:quip).clipShape(RoundedRectangle(cornerRadius:18))
                            .overlay(RoundedRectangle(cornerRadius:18).stroke(Finish.edge))
                    }
                }
            } else {
                stage
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
                    .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).stroke(LinearGradient(colors:[.white.opacity(0.14),.white.opacity(0.025),.white.opacity(0.07)],startPoint:.topLeading,endPoint:.bottomTrailing)))
                    .overlay(alignment:.topLeading){if catVisible {worldButton.padding(14)}}
                    .overlay(alignment:.trailing){if catVisible {quickBar.padding(14)}}
                    .overlay(alignment:.bottomLeading){
                        if catVisible {
                            Label(sceneLabel,systemImage:["sparkle","moon.stars","tree","sun.horizon","snowflake"][world])
                                .font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.84))
                                .padding(.horizontal,10).padding(.vertical,6).background(.black.opacity(0.42),in:Capsule())
                                .padding(14).allowsHitTesting(false)
                        }
                    }
            }
        }.frame(minHeight:185)
        .onChange(of:scenery.label){_,_ in describe()}
        .onChange(of:world){_,_ in describe()}
        .onChange(of:panel){_,_ in describe()}
        .onChange(of:robot){_,_ in describe()}
        .onChange(of:currentGame){_,_ in describe()}
        .onChange(of:tab){_,_ in describe()}
        .onChange(of:gallery){_,_ in describe()}
        .onChange(of:voices){_,_ in describe()}
        .onChange(of:effects){_,_ in describe()}
        .onChange(of:feedMenu){_,_ in describe()}
        .onChange(of:autoScene){_,_ in describe()}
        .onChange(of:studio.connected){_,connected in if connected {lastImage = .distantPast;describe();frame()} else {windowShare.stop()}}
        .onChange(of:attention.sharedJPEG){_,_ in frame()}
        .onChange(of:attention.sharing){_,on in if !on {lastImage = .distantPast;studio.call?.sceneEvent("cameraOff")}}
        .onChange(of:catVisible){_,visible in if !visible {game="";token=UUID();snack="";eating=0;robot=false;studio.stopSong()}}
    }
    @State private var owner=0
    @State private var scriptOpen=false
    @State private var outfits=[SIMD4<Float>.zero,SIMD4<Float>.zero]
    @State private var expirations=[UUID(),UUID()]
    @AppStorage("jerry.magic") private var magic=true
    func transform(_ id:Int,_ kind:Int) {
        var w=SIMD4<Float>.zero
        if kind>=0 {w[kind]=1}
        outfits[id]=w
        let nonce=UUID()
        expirations[id]=nonce
        guard kind>=0 else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+8) {
            if expirations[id]==nonce {outfits[id] = .zero}
        }
    }
    private var felineSelected:Bool {(owner==0 ? cStyle:aStyle)>=8}
    private static let script=(try? String(contentsOf:Bundle.main.url(forResource:"Jerry",withExtension:"txt") ?? URL(fileURLWithPath:"/dev/null"),encoding:.utf8)) ?? ""

    @AppStorage("cStyle") private var cStyle = 9
    @AppStorage("aStyle") private var aStyle = 9
    @AppStorage("cVoice") private var cVoice = 0
    @AppStorage("aVoice") private var aVoice = 1

    private let names = ["Codex", "Claude", "חדר משותף"]
    private let voiceNames = ["cove","spruce","ember","arbor","maple","juniper","sol","vale","breeze"]
    private let presets = Effects.presets
    private let labels = Effects.labels
    private let accent = Color(red:0.53, green:0.96, blue:0.82)
    private var ids: [Int] { studio.mode == 2 ? [0,1] : [studio.mode] }
    private var inCall: Bool { studio.call != nil }
    private var locked: Bool { studio.busy || studio.mic || inCall }
    private var status: String {
        if !studio.ready {return studio.waiting ? "מכין את מנוע השיחה…" : "מצב מקומי"}
        if studio.singing {return "ג׳רי שר"}
        if !snack.isEmpty {return "ג׳רי מנשנש"}
        if !studio.localCaption.isEmpty {return "ג׳רי מדבר"}
        if inCall {
            if !studio.connected { return "מתחבר לשיחה…" }
            if attention.blocksSpeech {return "השיחה מושתקת עד שתחזור למסך"}
            if studio.micMuted { return "המיקרופון מושתק" }
            return studio.speaker == 0 ? "בשיחה · מדבר" : (studio.inputStatus.isEmpty ? "בודק את המיקרופון…" : studio.inputStatus)
        }
        if studio.mic { return "מקליט הודעה · Esc לביטול" }
        if studio.speaker >= 0 { return names[studio.speaker] + " · מדבר" }
        if studio.busy { return studio.question.isEmpty ? "מתמלל על המק…" : "חושב…" }
        return studio.comedyOnly ? "ג׳רי":"מוכן לשיחה"
    }
    private func stopCamera() {
        if inCall && attention.gate {studio.micMuted=true}
        attention.stop()
    }
    private func clear() {
        studio.silence()
        studio.warning = ""
        studio.answers = ["",""]
        studio.question = ""
        studio.phrase = ""
    }
    private func submit() {
        guard !locked, !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
        studio.submit(draft)
        draft = ""
    }
    var body: some View {
        ZStack(alignment:.trailing) {
            main
            if journal.visible {
                Color.black.opacity(0.25).ignoresSafeArea().onTapGesture {journal.visible=false}
                HistoryPanel(journal:journal).transition(.move(edge:.trailing))
            }
        }
        .animation(.easeOut(duration:0.16),value:journal.visible)
        .onChange(of:journal.visible){_,visible in if visible {journal.unread=0;journal.load()}}
    }
    private var main: some View {
        VStack(spacing: 9) {
            header
            playground
            if studio.mode == 2 {
                HStack(spacing:0) {
                    ForEach(ids,id:\.self) { id in
                        Text(names[id]).foregroundStyle(studio.speaker == id ? accent : .secondary)
                            .frame(maxWidth:.infinity)
                    }
                }
            }
            if game.isEmpty || inCall || studio.mic || studio.busy {
                HStack(spacing:10){
                    VoiceSignal(level:max(studio.volume,studio.songJaw),busy:studio.busy || (inCall && !studio.connected),tint:accent)
                    Text(status).font(.system(size:13,weight:.semibold))
                    VoiceSignal(level:max(studio.volume,studio.songJaw),busy:studio.busy || (inCall && !studio.connected),tint:accent).scaleEffect(x:-1,y:1)
                }.foregroundStyle(studio.mic || studio.micMuted ? Color.orange : accent)
            }
            if windowShare.active || windowShare.choosing {
                Button("עצירת שיתוף מסך עם OpenAI"){windowShare.stop()}.tint(.orange)
            }
            if !studio.warning.isEmpty {
                Text(studio.warning).foregroundStyle(.orange).lineLimit(3).textSelection(.enabled)
            }
            if attention.active {
                HStack(spacing:12) {
                    if duringGame {Button("כיבוי מצלמה"){stopCamera()}}
                    Label(attention.label,systemImage:"viewfinder").foregroundStyle(accent)
                    if studio.mode==0 {
                        Toggle(attention.sharing ? (attention.seen ? "משתף עם OpenAI · נותח":"משתף עם OpenAI"):"שתף תמונות עם OpenAI",isOn:$attention.sharing).toggleStyle(.switch).controlSize(.small).help("תמונה בהודעה או בערך כל 15 שניות בשיחה. משתמש במנוי. כיבוי המצלמה עוצר שיתוף.")
                        Toggle("השתק במבט הצידה",isOn:$attention.gate).toggleStyle(.switch).controlSize(.small)
                    }
                }.font(.system(size:13))
            } else if !attention.notice.isEmpty {
                Text(attention.notice).foregroundStyle(.orange)
            }
            if journal.opening {Text("מחפש ביוטיוב…").foregroundStyle(.mint)}
            if !journal.error.isEmpty {Button(journal.error){journal.error=""}.foregroundStyle(.orange)}
            if game.isEmpty {
                transcript.frame(height:66)
                soundBar
            }
            if studio.ready {composer}
            else if !studio.waiting {Button("הפעלה חוזרת של מנוע השיחה"){studio.startup()}}
            else {ProgressView().controlSize(.small).frame(height:40)}
            if game.isEmpty && (attention.active || studio.mic || inCall) {Text(footer).foregroundStyle(.secondary).font(.system(size:12))}
        }
        .padding(.horizontal,18).padding(.bottom,16).padding(.top,9)
        .background(LinearGradient(colors:[Color(red:0.05,green:0.077,blue:0.104),Finish.ink,Color(red:0.041,green:0.064,blue:0.086)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .environment(\.layoutDirection,.leftToRight)
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didMiniaturizeNotification)) { _ in
            if attention.active {stopCamera()}
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didHideNotification)) { _ in
            if attention.active {stopCamera()}
        }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didEnterFullScreenNotification)) { _ in fullScreen=true }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didExitFullScreenNotification)) { _ in fullScreen=false }
        .onExitCommand {
            if !game.isEmpty {game="";currentGame="";banter=""}
            else if fullScreen {NSApp.mainWindow?.toggleFullScreen(nil)}
            else if inCall {studio.hangup()}
            else {studio.cancel()}
        }
        .onChange(of:studio.answers) { old,new in
            for id in ids where [cStyle,aStyle][id]==9 && old[id] != new[id] {
                listen(new[id],previous:old[id])
                if magic,let kind=Masquerade.match(new[id]),Masquerade.match(old[id]) != kind {transform(id,kind)}
            }
        }
        .onChange(of:cStyle) {old,new in
            transform(0,-1)
            if (old>=8) != (new>=8) {
                studio.memory.removeAll()
                if inCall {studio.call?.switchAvatar(new)}
                else if studio.mode != 1 {clear()}
            }
        }
        .onChange(of:aStyle) {old,new in
            transform(1,-1)
            if (old>=8) != (new>=8) && studio.mode != 0 {clear()}
        }
        .onChange(of:studio.mode) { _,_ in attention.sharing=false;clear() }
    }
    private var header: some View {
        HStack(spacing:8) {
            HStack(spacing:7) {
                JerryMark()
                Text("JERRY").tracking(2.6).font(.system(size:14,weight:.bold,design:.rounded))
                tool(fullScreen ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",fullScreen ? "יציאה ממסך מלא":"מסך מלא") {
                    NSApp.mainWindow?.toggleFullScreen(nil)
                }.keyboardShortcut("f",modifiers:[.control,.command])
            }.frame(width:134,alignment:.leading)
            Spacer(minLength:0)
            HStack(spacing:2) {
                ForEach(0..<3,id:\.self) { id in
                    let active = studio.mode == id
                    Button { if !active {studio.mode = id} } label: {
                        Text(names[id]).font(.system(size:14,weight:.semibold))
                            .padding(.horizontal,13).frame(height:32)
                            .foregroundStyle(active ? .black : .white)
                            .background(active ? accent : .clear,in:Capsule()).animation(reduced ? nil:.easeInOut(duration:0.16),value:active)
                    }.disabled((locked || duringGame) && !active)
                        .accessibilityAddTraits(active ? .isSelected : [])
                }
            }.padding(4).background(.white.opacity(0.085),in:Capsule())
            Spacer(minLength:0)
            HStack(spacing:3) {
                Button {journal.visible=true} label:{
                    Image(systemName:"sidebar.right").font(.system(size:17)).frame(width:30,height:34)
                        .overlay(alignment:.topTrailing){
                            if journal.unread>0 || journal.taskRunning || journal.opening {
                                Circle().fill(Color.orange).frame(width:9,height:9)
                            }
                        }
                }.help("שיחות, משימות וקישורים").accessibilityLabel("שיחות וקישורים")
                tool(studio.muted ? "speaker.slash.fill":"speaker.wave.2",studio.muted ? "הפעל שמע":"השתק שמע") {
                    studio.muted.toggle()
                    studio.silence()
                }
                tool("person.crop.circle","דמויות וקולות להודעות") { settings.toggle() }
                    .popover(isPresented:$settings) { controls }.disabled(locked || !studio.ready)
                tool("plus","שיחה חדשה") {
                    studio.cancel()
                    studio.journal.newSession();studio.memory.removeAll();studio.send(["new":true])
                    clear()
                    intro+=1
                    draft = ""
                }.disabled(locked || !studio.ready)
            }.frame(width:145,alignment:.trailing)
        }.buttonStyle(.plain)
    }
    private func tool(_ symbol:String,_ title:String, action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:17)).frame(width:34,height:34).contentShape(Rectangle())
        }.buttonStyle(KeyStyle()).accessibilityLabel(title).help(title)
    }
    @ViewBuilder private var transcript: some View {
        if !studio.localCaption.isEmpty {
            Text(studio.localCaption).font(.system(size:20,weight:.medium)).lineLimit(2).multilineTextAlignment(.center)
        } else if inCall {
            let text=studio.answers[0].isEmpty ? studio.question : studio.answers[0]
            let lastWords=text.split(separator:" ").suffix(15).joined(separator:" ")
            Text(lastWords.isEmpty ? (studio.connected ? "אני מקשיב" : "עוד רגע…") : lastWords)
                .font(.system(size:19,weight:.medium)).lineSpacing(3)
                .foregroundStyle(studio.answers[0].isEmpty ? Color.secondary : Color.white)
                .multilineTextAlignment(.center).lineLimit(2).truncationMode(.head)
                .frame(maxWidth:580,minHeight:60,maxHeight:60).textSelection(.enabled)
        } else if studio.answers == ["",""] {
            Text(studio.question.isEmpty ? (inCall ? (studio.connected ? "אפשר לדבר" : "עוד רגע…") : (studio.comedyOnly ? opening : "היי, מה נבנה היום?")) : studio.question)
                .font(.system(size:21,weight:.medium)).multilineTextAlignment(.center)
                .lineLimit(3).textSelection(.enabled).frame(minHeight:42)
        } else {
            ScrollView {
                ForEach(0..<2,id:\.self) { i in
                    if !studio.answers[i].isEmpty {
                        Text((studio.mode == 2 ? names[i]+" · " : "")+studio.answers[i])
                            .font(.system(size:18)).textSelection(.enabled)
                            .multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,3)
                    }
                }
            }.defaultScrollAnchor(.center,for:.alignment).frame(height:64)
        }
    }
    private var soundBar: some View {
        HStack(spacing:10) {
            Button(action:{if attention.active {stopCamera()} else {attention.toggle()}}) {
                Label(attention.active ? "כיבוי מצלמה" : "מצלמה",systemImage:attention.active ? "video.fill" : "video.slash")
                    .foregroundStyle(attention.active ? Color.black : Color.white)
                    .padding(.horizontal,13).frame(height:34)
                    .background(attention.active ? accent : .white.opacity(0.085),in:Capsule())
            }.help("מעקב אחרי כיוון הראש על המק בלבד. לחיצה נוספת מכבה את המצלמה")
            if studio.mode == 0 {
                chip("waveform", "קול · " + studio.liveVoice.capitalized) { voices.toggle() }
                    .popover(isPresented:$voices) { voicePicker }
                    .disabled(inCall && !studio.connected)
            }
            chip("sparkles",(studio.mode==1 ? aStyle:cStyle)>=8 ? "ג׳רי":"דמות") {owner=studio.mode==1 ? 1:0;gallery.toggle()}
                .popover(isPresented:$gallery) {avatarGallery}
                .disabled(studio.busy || studio.mic || (inCall && !studio.connected))
            chip("slider.horizontal.3","אפקט · "+labels[presets.firstIndex(of:studio.effect) ?? 0]) { effects.toggle() }
                .popover(isPresented:$effects) { effectPicker }
        }.buttonStyle(KeyStyle()).font(.system(size:13,weight:.medium))
    }
    private func chip(_ symbol:String,_ title:String, action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:8) {
                Image(systemName:symbol).foregroundStyle(accent)
                Text(title)
                Image(systemName:"chevron.down").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,10).frame(height:32).background(.white.opacity(0.05),in:Capsule())
        }
    }
    private var voicePicker: some View {
        VStack(spacing:12) {
            Text("קול לשיחה חיה").font(.headline)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)) {
                ForEach(voiceNames,id:\.self) { name in
                    Button {
                        voices = false
                        if name != studio.liveVoice { studio.selectVoice(name) }
                    } label: {
                        Text(name.capitalized).frame(maxWidth:.infinity,minHeight:24)
                    }.buttonStyle(.borderedProminent).tint(studio.liveVoice == name ? .teal : .gray)
                }
            }
            Text("החלפת קול בשיחה מחברת אותה מחדש לרגע. הגדרת הקול בחשבון ChatGPT משתנה זמנית.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
        }.padding(18).frame(width:310)
    }
    private let avatarNames=["ג׳רי","שומר הערפל","סול","נֵאוֹן","סהר","להבה","פעימה","מסלול","חתול · נייר","חתול · תלת־ממד"]
    private var avatarGallery:some View {
        VStack(spacing:12) {
            Picker("",selection:$owner){Text("Codex").tag(0);Text("Claude").tag(1)}
                .labelsHidden().pickerStyle(.segmented).frame(width:230)
            ScrollView {
                VStack(alignment:.trailing,spacing:9) {
                    Text("דמויות מיוחדות · משחק תפקידים").font(.headline).foregroundStyle(accent)
                    avatarGrid([9,8],columns:2)
                    if felineSelected {
                        VStack(alignment:.trailing,spacing:6){
                            Text("ג׳רי  •  קומדיה").font(.headline)
                            Text("חתול ג׳ינג׳י עם חוש הומור. ג׳רי הופך משימות לבדיחות.")
                                .fixedSize(horizontal:false,vertical:true)
                            HStack {
                                Button(scriptOpen ? "הסתר הוראות":"הוראות כתיבה ומשחק קולי"){scriptOpen.toggle()}
                                if !locked && studio.ready {
                                    Button("השמע דוגמה"){
                                        studio.silence()
                                        studio.muted=false
                                        studio.send(["preview":owner+1])
                                    }
                                }
                            }.buttonStyle(.bordered)
                            if (owner==0 ? cStyle:aStyle)==9 {
                                Divider()
                                Toggle("תחפושות אוטומטיות בזמן דיבור",isOn:$magic).toggleStyle(.switch).controlSize(.small)
                                Text("לטפו את המצח או הלחיים בגרירה. לחצו על תחפושת לתצוגה של שמונה שניות.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                                HStack {
                                    Button("רגיל"){transform(owner,-1);gallery=false}
                                    ForEach(0..<4,id:\.self){kind in
                                        Button(Masquerade.names[kind]) {transform(owner,kind);gallery=false}
                                    }
                                }.buttonStyle(.bordered)
                            }
                            if scriptOpen {
                                Text(Self.script).font(.callout).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                            }
                        }.multilineTextAlignment(.trailing).frame(maxWidth:.infinity,alignment:.trailing)
                        .padding(12).background(accent.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                    }
                    Divider()
                    Text("דמויות כלליות · עזרה ומשימות").font(.headline)
                    avatarGrid([3,4,5,6,7,0,1,2],columns:4)
                }.padding(.horizontal,5)
            }.frame(height:478)
        }.padding(16).frame(width:556)
    }
    private func avatarGrid(_ indices:[Int],columns:Int)->some View {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:columns),spacing:10){
                ForEach(indices,id:\.self){ index in
                    let chosen=(owner==0 ? cStyle:aStyle)==index
                    Button {
                        if owner==0 {cStyle=index} else {aStyle=index}
                    } label:{
                        VStack(spacing:5){
                            if index>=3,let resource=Bundle.main.url(forResource:index>=8 ? "Jerry" : "form"+String(index),withExtension:"png"),let image=NSImage(contentsOf:resource){
                                Image(nsImage:image).resizable().scaledToFit().frame(height:56)
                            } else {
                                Stage(ids:[0],styles:[index],level:0,speaker:-1,phrase:"",busy:false,shape:Articulation(),live:false,pose:HeadPose())
                                    .frame(height:56).allowsHitTesting(false)
                            }
                            Text(avatarNames[index]).foregroundStyle(chosen ? accent : .white)
                        }.padding(5).frame(maxWidth:.infinity).background(.black,in:RoundedRectangle(cornerRadius:10))
                            .overlay(RoundedRectangle(cornerRadius:10).stroke(chosen ? accent:Color.white.opacity(0.13),lineWidth:1.5))
                    }.disabled(inCall && !studio.connected).buttonStyle(.plain).accessibilityLabel(avatarNames[index])
                }
            }
    }
    private var effectPicker: some View {
        VStack(spacing:16) {
            Text("אפקטים לשמע במק").font(.headline)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:8) {
                ForEach(presets.indices,id:\.self) { i in
                    let selected = studio.effect == presets[i]
                    Button {
                        studio.effect = presets[i]
                    } label: {
                        Text(labels[i]).font(.system(size:14,weight:.medium))
                            .frame(maxWidth:.infinity,minHeight:35)
                            .foregroundStyle(selected ? .black : .white)
                            .background(selected ? accent : .white.opacity(0.1),in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.environment(\.layoutDirection,.rightToLeft)
            HStack {
                Text(studio.mix,format:.percent.precision(.fractionLength(0))).monospacedDigit().frame(width:45)
                Slider(value:$studio.mix,in:0...1).accessibilityLabel("עוצמת האפקט")
                Text("עוצמה")
            }.disabled(studio.effect == "clean")
            Divider()
            HStack {
                Button("איפוס"){studio.post = .zero}
                Spacer()
                Text("עיבוד נוסף").bold()
            }
            ForEach(0..<4,id:\.self){ i in
                HStack {
                    Text("\(Int(studio.post[i]*100))%").monospacedDigit().frame(width:42)
                    Slider(value:Binding(get:{studio.post[i]},set:{studio.post[i]=$0}),in:0...1)
                        .accessibilityLabel(["Overdrive","בהירות","חלל","דעיכה"][i])
                    Text(["Overdrive","בהירות","חלל","דעיכה"][i]).frame(width:76,alignment:.trailing)
                }.disabled(i==3 && studio.post[2]==0)
            }
        }.padding(18).frame(width:354)
    }
    private var composer: some View {
        HStack(spacing:12) {
            if studio.mode == 0 {
                let title = inCall ? "ניתוק" : "שיחה חיה"
                Button(action:studio.phone) {
                    Label(title,systemImage:inCall ? "phone.down.fill":"phone.fill")
                        .font(.system(size:15,weight:.semibold)).foregroundColor(.black)
                        .padding(.horizontal,17).frame(height:46).background(inCall ? Color.red : accent,in:Capsule()).shadow(color:accent.opacity(inCall ? 0:0.18),radius:9)
                }.disabled(studio.busy || studio.mic)
            }
            if inCall {
                Spacer()
                Text(!studio.connected ? "מתחבר…" : (studio.micMuted || attention.blocksSpeech) ? "המיקרופון מושתק" : (studio.call?.compatibility == true ? "שמע נשלח ל־OpenAI · דבר בתורך" : "שמע נשלח ל־OpenAI"))
                    .font(.system(size:15))
                Spacer()
                tool(studio.micMuted ? "mic.slash.fill" : "mic.fill",studio.micMuted ? "הפעל מיקרופון":"השתק מיקרופון") {
                    studio.micMuted.toggle()
                }.disabled(!studio.connected)
            } else {
                tool(studio.mic ? "stop.fill":"mic.fill",studio.mic ? "עצור ושלח":"הקלט הודעה",action:studio.toggle)
                    .foregroundStyle(studio.mic ? .orange : .white).disabled(studio.busy)
                Divider().frame(height:22)
                tool("arrow.up.circle.fill","שליחה",action:submit).disabled(locked || draft.isEmpty)
                TextField("כתוב לי כאן…",text:$draft).textFieldStyle(.plain).multilineTextAlignment(.trailing)
                    .font(.system(size:17)).onSubmit(submit).disabled(locked)
            }
        }.buttonStyle(.plain).padding(7).padding(.trailing,12)
            .background(Finish.slate.opacity(0.68),in:Capsule())
            .overlay(Capsule().stroke(LinearGradient(colors:[accent.opacity(0.36),Finish.edge],startPoint:.leading,endPoint:.trailing))).frame(maxWidth:duringGame ? 880:685)
    }
    private var footer:String {
        if inCall {return fullScreen ? "Esc ליציאה ממסך מלא" : "לניתוק לחץ על הכפתור האדום או Esc"}
        if studio.mic {return "לחץ שוב לשליחה"}
        if attention.sharing {return "שיתוף תמונות עם OpenAI פעיל"}
        if attention.active {return "תנועות הראש מעובדות במק בלבד"}
        return "לחיצה על המיקרופון להודעה קולית"
    }
    private var controls: some View {
        VStack(spacing:14) {
            ForEach(0..<2,id:\.self) { i in
                if i == 1 { Divider() }
                Text(names[i]).font(.headline)
                Picker("דמות",selection:i == 0 ? $cStyle : $aStyle) {
                    Section("דמויות כלליות") {
                        ForEach(0..<8,id:\.self){i in Text(avatarNames[i]).tag(i)}
                    }
                    Section("דמויות מיוחדות · קומדיה") {
                        ForEach(8..<10,id:\.self){i in Text("ג׳רי · "+avatarNames[i]).tag(i)}
                    }
                }
                if (i==0 ? cStyle:aStyle)>=8 {Text("ג׳רי · קומדיה בלבד, בלי משימות וסיכומים").font(.caption).foregroundStyle(accent)}
                Picker("קול להודעות",selection:i == 0 ? $cVoice : $aVoice) {
                    Text("גברי").tag(0)
                    Text("נשי").tag(1)
                }
                Button("השמעת דוגמה") {
                    studio.silence()
                    studio.muted = false
                    studio.send(["preview":i+1])
                }
            }
        }.padding(22).frame(width:280).environment(\.layoutDirection,.rightToLeft)
    }
}

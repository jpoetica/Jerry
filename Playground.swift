import SwiftUI
import WebKit
import UniformTypeIdentifiers

struct CardRoom:NSViewRepresentable {
    var game:String
    var report:(String,String)->Void
    final class Bridge:NSObject,WKScriptMessageHandler,WKNavigationDelegate {
        let report:(String,String)->Void
        var choice=""
        init(_ report:@escaping(String,String)->Void){self.report=report}
        func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage){
            guard message.frameInfo.isMainFrame,let data=message.body as? [String:String],let id=data["id"],let comment=data["comment"],WorldMenu.games.contains(id) else{return}
            choice=id
            report(id,String(comment.prefix(160)))
        }
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
            if WorldMenu.games.contains(choice){webView.evaluateJavaScript("window.openGame('"+choice+"')")}
        }
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
            decisionHandler(action.request.url?.isFileURL==true ? .allow:.cancel)
        }
    }
    func makeCoordinator()->Bridge {Bridge(report)}
    func makeNSView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator,name:"game")
        let web=WKWebView(frame:.zero,configuration:config)
        web.navigationDelegate=context.coordinator
        let folder=Bundle.main.resourceURL!.appendingPathComponent("Arcade")
        context.coordinator.choice=game
        web.loadFileURL(folder.appendingPathComponent("index.html"),allowingReadAccessTo:folder)
        return web
    }
    func updateNSView(_ web:WKWebView,context:Context){
        guard context.coordinator.choice != game,WorldMenu.games.contains(game) else{return}
        context.coordinator.choice=game
        web.evaluateJavaScript("window.openGame('"+game+"')")
    }
    static func dismantleNSView(_ web:WKWebView,coordinator:Bridge){web.configuration.userContentController.removeScriptMessageHandler(forName:"game")}
}

struct WorldMenu:View {
    static let games=["tiles","durak","checkers","chess","solitaire","roulette","blackjack","ttt"]
    static let titles=["סדרות","דוראק","דמקה","שחמט","סוליטר","רולטה","בלאק ג׳ק","איקס עיגול"]
    static let places=["שדה אור","חלל","יער","חוף","שלג"]
    @ObservedObject var studio:Studio
    @Binding var place:Int
    @Binding var auto:Bool
    @Binding var robot:Bool
    @Binding var tab:Int
    let choose:(String)->Void
    @State private var link=""
    @State private var pending=false
    private var remote:URL {studio.sourceRoot.appendingPathComponent("Remote")}
    @State private var refreshing=false
    func refresh(){
        guard !refreshing,tab==2 else{return}
        refreshing=true
        let url=remote.appendingPathComponent("link")
        DispatchQueue.global(qos:.utility).async {
            let value=(try? String(contentsOf:url,encoding:.utf8)) ?? ""
            DispatchQueue.main.async {link=value;refreshing=false}
        }
    }
    func linkToggle(){
        pending=true
        if link.isEmpty {
            let task=Process()
            task.executableURL=studio.sourceRoot.appendingPathComponent("start12.sh")
            do {try task.run()} catch {studio.warning="לא ניתן להפעיל חיבור"}
        } else {try? Data().write(to:remote.appendingPathComponent("stop"))}
        DispatchQueue.main.asyncAfter(deadline:.now()+3){pending=false;refresh()}
    }
    var body:some View {
        VStack(spacing:14){
            HStack {Image(systemName:"pawprint.fill").foregroundStyle(Finish.gold);Text("העולם של ג׳רי").font(.title3.weight(.semibold));Spacer()}
            Picker("",selection:$tab){Text("במה").tag(0);Text("משחקים").tag(1);Text("טלפון").tag(2);Text("סטודיו").tag(3)}
                .labelsHidden().pickerStyle(.segmented)
            if tab==0 {
                HStack(spacing:6){
                    ForEach(0..<5,id:\.self){ i in
                        Button {Scenery.shared.clear();place=i} label:{
                            VStack(spacing:7){
                                Image(systemName:["sparkles","moon.stars.fill","tree.fill","sun.horizon.fill","snowflake"][i]).font(.system(size:19))
                                Text(Self.places[i]).font(.system(size:12,weight:.medium))
                            }.frame(maxWidth:.infinity,minHeight:64)
                             .foregroundStyle(place==i ? Finish.ice:Finish.soft)
                             .background((place==i ? Finish.ice:Color.white).opacity(place==i ? 0.14:0.04),in:RoundedRectangle(cornerRadius:12))
                             .overlay(RoundedRectangle(cornerRadius:12).stroke(place==i ? Finish.ice.opacity(0.54):Finish.edge))
                        }.buttonStyle(KeyStyle()).accessibilityAddTraits(place==i ? .isSelected:[])
                    }
                }
                Toggle("ג׳רי בוחר נוף לפי הסיפור",isOn:$auto)
                Toggle("גוף רובוט",isOn:$robot)
                Divider()
                Text("מה ניתן לג׳רי?").font(.headline)
                HStack {
                    Button("🐟  דג"){choose("🐟")}
                    Button("🍦  גלידה"){choose("🍦")}
                    Button("🍗  חטיף"){choose("🍗")}
                }.disabled(studio.busy || studio.mic || (studio.call != nil && !studio.connected))
                Divider()
                HStack{
                    Button(studio.singing ? "הפסק שירה":"שיר במיאו"){choose("song")}
                    Button("בחירת MIDI…"){choose("midi")}
                }
                Button("בחירת חלון או מסך לשיתוף עם OpenAI…"){choose("share")}.disabled(!studio.connected)
                Text("בשיחה חיה בלבד. תמונה כל כ־15 שניות. הסתירו מידע פרטי. פתיחת התפריט עוצרת את השיתוף.").font(.caption).foregroundStyle(.secondary)
                Text("לחיצה או גרירה על הפנים מלטפת את ג׳רי").foregroundStyle(.secondary).font(.callout)
            } else if tab==3 { SceneControls() } else if tab==1 {
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:9) {
                    ForEach(Self.games.indices,id:\.self){i in
                        Button {choose(Self.games[i])} label:{GameTile(index:i)}.buttonStyle(KeyStyle()).accessibilityLabel(Self.titles[i])
                    }
                }
                Text("לכיף בלבד · נקודות דמיוניות").foregroundStyle(.secondary)
            } else {
                if studio.ready,!link.isEmpty,let image=NSImage(contentsOf:remote.appendingPathComponent("pair.png")){
                    Image(nsImage:image).resizable().interpolation(.none).scaledToFit().frame(width:176,height:176)
                    Text("סרקו בטלפון האישי בלבד. הקוד מאפשר לדבר עם ג׳רי דרך המנוי שלכם.")
                    Button("העתקת קישור פרטי"){
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(link,forType:.string)
                    }
                }
                Text("המק צריך להישאר ער ומחובר. הקישור זמני לעד 12 שעות, גם אם סוגרים את החלון. כיבוי החיבור מבטל אותו.").font(.callout).foregroundStyle(.secondary)
                Button(link.isEmpty ? "הפעלת חיבור פרטי":"כיבוי וביטול הקישור"){linkToggle()}.disabled(pending || refreshing || !studio.ready)
            }
        }.toggleStyle(.switch).buttonStyle(.bordered).multilineTextAlignment(.center).frame(width:371).padding(20).background(Finish.ink).tint(Finish.ice).preferredColorScheme(.dark)
         .environment(\.layoutDirection,.rightToLeft)
         .onAppear{if studio.ready {refresh()}}
         .onChange(of:tab){_,_ in refresh()}
         .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in if studio.ready && tab==2 {refresh()}}
    }
}

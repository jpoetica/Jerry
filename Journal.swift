import SwiftUI

struct Entry:Codable,Identifiable {
    var id=UUID()
    var date=Date()
    let session:UUID
    let author:String
    let text:String
    var link:URL?
}

final class Journal:ObservableObject {
    @Published var entries=[Entry]()
    @Published var unread=0
    @Published var visible=false
    @Published var error=""
    @Published var taskRunning=false
    @Published var pendingTask=""
    @Published var drafting=false
    @Published var opening=false
    @Published var workspace=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Jerry/Engine/Chat")
    func chooseWorkspace(){
        let panel=NSOpenPanel()
        panel.canChooseDirectories=true
        panel.canChooseFiles=false
        panel.allowsMultipleSelection=false
        panel.prompt="בחירת תיקיית עבודה"
        if panel.runModal() == .OK,let url=panel.url {workspace=url}
    }
    private var session=UUID()
    private let folder=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Jerry/Engine/History")
    private let disk=DispatchQueue(label:"jerry.history")
    private static let encoder:JSONEncoder={
        let encoder=JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting=[.withoutEscapingSlashes,.sortedKeys]
        return encoder
    }()
    private let detector=try? NSDataDetector(types:NSTextCheckingResult.CheckingType.link.rawValue)
    @Published private(set) var loading=false
    private var loadedHistory=false
    func load(){
        guard !loading,!loadedHistory else{return}
        loading=true
        let existing=Set(entries.map(\.id))

        disk.async { [folder] in
            do {
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                let files=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)

                let decoder=JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                var previous=[Entry]()
                var failed=false
                for file in files where file.pathExtension=="jsonl" {
                    guard let data=try? Data(contentsOf:file) else{failed=true;continue}
                    previous.append(contentsOf:data.split(separator:10).compactMap{try? decoder.decode(Entry.self,from:$0)})
                }
                let loaded=previous.sorted{$0.date<$1.date}
                let partial=failed
                DispatchQueue.main.async {
                    self.loading=false
                    self.loadedHistory=true
                    self.entries.insert(contentsOf:loaded.filter{!existing.contains($0.id)},at:0)
                    if partial {self.error="חלק מהארכיון לא נטען"}
                }
            } catch {
                DispatchQueue.main.async {self.loading=false;self.error="נדרשת גישה למסמכים כדי לקרוא את השיחות השמורות"}
            }
        }
    }
    func newSession(){session=UUID()}
    func add(_ author:String,_ text:String,url:URL?=nil,group:UUID?=nil) {
        guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        let entry=Entry(session:group ?? session,author:author,text:text,link:url)
        entries.append(entry)
        if !visible && (url != nil || author=="משימה") {unread+=1}
        let path=folder.appendingPathComponent(entry.session.uuidString+".jsonl")
        disk.async {
            do {
                try FileManager.default.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                var data=try Self.encoder.encode(entry)
                data.append(10)
                if !FileManager.default.fileExists(atPath:path.path){
                    _=FileManager.default.createFile(atPath:path.path,contents:nil,attributes:[.posixPermissions:0o600])
                }
                let file=try FileHandle(forWritingTo:path)
                defer {try? file.close()}
                try file.seekToEnd()
                try file.write(contentsOf:data)
            }catch{DispatchQueue.main.async {self.error="שמירת השיחה נכשלה: "+error.localizedDescription}}
        }
        if author != "המשתמש",url==nil {
            for match in detector?.matches(in:text,range:NSRange(text.startIndex...,in:text)) ?? [] {
                guard let target=match.url,["http","https"].contains(target.scheme ?? ""),let host=target.host else {continue}
                add(host,target.absoluteString,url:target,group:entry.session)
            }
        }
    }
    func request(_ text:String) {
        add("המשתמש",text)
        if let action=MediaRequest.parse(text) {
            let group=session
            opening=true
            MediaRequest.find(action.query){ url,title,found in
                self.opening=false
                self.add("YouTube",title,url:url,group:group)
                if action.autoplay {
                    if !NSWorkspace.shared.open(url) {self.error="אפשר לפתוח את הקישור מהצד"}
                    if !found {self.error="נפתח חיפוש ביוטיוב. בחר תוצאה לניגון."}
                }
            }
        } else if text.range(of:"^\\s*(?:קודקס[, ]+)?(?:בצע משימה|תבצע משימה|run codex task)[: ,]+",options:[.regularExpression,.caseInsensitive]) != nil {
            pendingTask=text
            visible=true
        }
    }
    func execute(_ text:String) {
        guard !taskRunning,!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        pendingTask=""
        drafting=false
        taskRunning=true
        let group=session
        let directory=workspace
        DispatchQueue.global(qos:.userInitiated).async {
            let process=Process(),input=Pipe(),output=Pipe()
            process.executableURL=URL(fileURLWithPath:"/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex")
            process.currentDirectoryURL=directory
            process.arguments=["exec","--ephemeral","--skip-git-repo-check","-s","workspace-write","--color","never","-"]
            var env=ProcessInfo.processInfo.environment
            env.removeValue(forKey:"OPENAI_API_KEY")
            env.removeValue(forKey:"CODEX_API_KEY")
            process.environment=env
            process.standardInput=input
            process.standardOutput=output
            process.standardError=FileHandle.nullDevice
            var response=""
            do {
                try process.run()
                try input.fileHandleForWriting.write(contentsOf:Data(text.utf8))
                try input.fileHandleForWriting.close()
                let raw=output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                response=String(decoding:raw,as:UTF8.self)
                if response.isEmpty {response="המשימה הסתיימה ללא תשובה. בדוק את חיבור Codex ואת ההרשאות."}
            }catch {response=error.localizedDescription}
            let result=response
            DispatchQueue.main.async {
                self.add("משימה",result,group:group)
                self.taskRunning=false
            }
        }
    }
}

struct MediaRequest {
    let query:String
    let autoplay:Bool
    static func parse(_ text:String)->MediaRequest? {
        let trimmed=text.trimmingCharacters(in:.whitespacesAndNewlines)
        let command=#"(?i)^\s*(?:(?:היי|ג׳רי|קודקס|נא|בבקשה|אפשר|אתה יכול|please|can you)[, ]+)*(תנגן|נגן|שים|תשים|תפעיל|תדליק|תפתח|תשמיע|תשלח|שלח|play|open|send)\s+"#
        guard let prefix=trimmed.range(of:command,options:.regularExpression) else{return nil}
        let verb=trimmed[prefix].lowercased()
        let youtube=#"(?i)(?:ב|מ|ל)?יוטיוב|(?:ב|מ|ל)?יו[ ־-]?טיוב|(?:on |from )?youtube"#
        let explicit=trimmed.range(of:youtube,options:.regularExpression) != nil
        guard explicit || verb.contains("נגן") || verb.contains("תשמיע") || trimmed.contains("שיר ") || verb.contains("play ") else{return nil}
        let query=String(trimmed[prefix.upperBound...]).replacingOccurrences(of:youtube,with:" ",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)^\s*(?:(?:לי|קישור|לשיר|את|השיר|הקליפ|שיר|של|me|the song|a link to)\s+)*"#,with:"",options:.regularExpression)
            .trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        guard query.count>=2,query.count<=160 else{return nil}
        return MediaRequest(query:query,autoplay:!verb.contains("שלח") && !verb.contains("send"))
    }
    static func find(_ query:String,completion:@escaping(URL,String,Bool)->Void) {
        DispatchQueue.global(qos:.userInitiated).async {
            let p=Process(),pipe=Pipe()
            let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Jerry/Engine")
            p.executableURL=root.appendingPathComponent(".venv/bin/yt-dlp")
            p.arguments=["--ignore-config","--flat-playlist","--skip-download","--socket-timeout","5","--retries","0","--extractor-retries","0","--print","%(id)s","--print","%(title)s","ytsearch1:"+query]
            p.standardOutput=pipe
            p.standardError=FileHandle.nullDevice
            var parts=[String]()
            do {
                try p.run()
                let bytes=pipe.fileHandleForReading.readDataToEndOfFile()
                parts=String(decoding:bytes,as:UTF8.self).components(separatedBy:"\n")
                p.waitUntilExit()
            } catch {}
            let found=parts.count>=2 && parts[0].range(of:"^[a-zA-Z0-9_-]{11}$",options:.regularExpression) != nil
            var link=URLComponents(string:found ? "https://www.youtube.com/watch":"https://www.youtube.com/results")!
            link.queryItems=found ? [URLQueryItem(name:"v",value:parts[0]),URLQueryItem(name:"autoplay",value:"1")] : [URLQueryItem(name:"search_query",value:query)]
            guard let url=link.url else{return}
            let title=found ? parts[1]:query
            DispatchQueue.main.async {completion(url,title,found)}
        }
    }
}

struct HistoryPanel:View {
    @ObservedObject var journal:Journal
    @State var search=""
    @State var scope=0
    var body:some View {
        VStack(spacing:12) {
            HStack {
                Button {journal.visible=false} label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)
                Spacer()
                Text("השיחות שלי").font(.headline)
            }
            if journal.loading {ProgressView("טוען שיחות מהמק…").controlSize(.small)}
            Picker("",selection:$scope) {
                Text("הכול").tag(0);Text("קישורים").tag(1);Text("משימות").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            TextField("חיפוש בהיסטוריה",text:$search).multilineTextAlignment(.trailing)
            if !journal.drafting && journal.pendingTask.isEmpty && !journal.taskRunning {
                Button("משימה חדשה ב־Codex"){journal.drafting=true}
            }
            if journal.taskRunning {ProgressView("Codex עובד על המשימה…").controlSize(.small)}
            if journal.drafting || !journal.pendingTask.isEmpty {
                TextField("משימה",text:$journal.pendingTask,axis:.vertical).lineLimit(1...5)
                Button {journal.chooseWorkspace()} label:{
                    Label(journal.workspace.lastPathComponent,systemImage:"folder")
                }.help(journal.workspace.path)
                Text("Codex יוכל ליצור ולערוך קבצים בתיקייה שבחרת.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("ביטול"){journal.pendingTask="";journal.drafting=false}
                    Button("ביצוע ב־Codex"){journal.execute(journal.pendingTask)}.disabled(journal.taskRunning)
                }
            }
            ScrollView {
                LazyVStack(alignment:.trailing,spacing:14){
                    ForEach(journal.entries.reversed().filter{item in
                        (scope==0 || (scope==1 && item.link != nil) || (scope==2 && item.author=="משימה")) &&
                        (search.isEmpty || item.text.localizedCaseInsensitiveContains(search))
                    }) {item in
                        VStack(alignment:.trailing,spacing:5) {
                            HStack {
                                Text(item.date.formatted(date:.numeric,time:.shortened)).font(.caption2).foregroundStyle(.secondary)
                                Spacer()
                                Text(item.author).font(.caption.bold()).foregroundStyle(.mint)
                            }
                            if let link=item.link {Link(item.text,destination:link).foregroundStyle(.cyan)}
                            else {Text(item.text).font(.system(size:15)).textSelection(.enabled)}
                            if item.author=="המשתמש" {
                                Button("הפוך למשימה"){journal.pendingTask=item.text}.buttonStyle(.link).font(.caption)
                            }
                            Divider()
                        }
                    }
                }
            }
        }.padding(16).frame(width:295).background(Color(white:0.075)).preferredColorScheme(.dark)
    }
}

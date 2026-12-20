import SwiftUI

enum Emotion {
    case calm, joyful, concerned, curious

    init(_ speech: String) {
        let tail = speech.suffix(150).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let clause = tail.split(whereSeparator: { ".!?:\n".contains($0) }).last.map(String.init) ?? tail
        let words = Set(clause.split(whereSeparator: { !$0.isLetter }).map(String.init))
        let negated = !words.isDisjoint(with: ["לא","בלי","אין","אל","no","not","never","without"])
        if tail.hasSuffix("?") || !words.isDisjoint(with: ["איך","מדוע","למה","האם","what","why","how"]) {
            self = .curious
        } else if !negated && !words.isDisjoint(with: ["חושש","תקלה","מצטער","מתסכל","אכזבה","בעיה","זהירות","שגיאה","כואב","סכנה","מסוכן","קשה","מדאיג","סיכון","error","sorry","danger","careful","risk","worried"]) {
            self = .concerned
        } else if !negated && !words.isDisjoint(with: ["מעולה","נהדר","שמח","כיף","עבד","עובד","מושלם","מצוין","הצלחתי","הצלחנו","הצלחה","הצלחת","מדהים","יפה","נפלא","happy","amazing","great","wonderful","love","awesome"]) {
            self = .joyful
        } else {
            self = .calm
        }
    }
    var weights: SIMD3<Double> {
        switch self {
        case .calm: return .zero
        case .joyful: return [1,0,0]
        case .concerned: return [0,1,0]
        case .curious: return [0,0,1]
        }
    }
}

struct Stage: View {
    let ids:[Int]
    let styles:[Int]
    let level:Double
    let speaker:Int
    let phrase:String
    let busy:Bool
    let shape:Articulation
    let live:Bool
    let pose:HeadPose
    var outfits:[SIMD4<Float>]=[]
    var worldIndex=0
    var eating=0.0
    var robot=false
    var songJaw=0.0
    @State private var lastNod = Date.distantPast
    @State private var soundStarted = Date.distantPast
    @State private var heardSpeech = false
    @State private var lookAway = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var prior = SIMD3<Double>.zero
    @State private var target = SIMD3<Double>.zero
    @State private var transitionStart = Date.distantPast

    private func weights(_ date: Date) -> SIMD3<Double> {
        let u = min(1,max(0,date.timeIntervalSince(transitionStart)/0.42))
        return prior + (target-prior) * (u*u*(3-2*u))
    }

    var body: some View {
        ZStack {
            if ids.contains(where:{styles[$0] < 3}) { artwork.contentShape(Rectangle()).onTapGesture(count:2) {NSApp.mainWindow?.toggleFullScreen(nil)} }
            if ids.contains(where:{styles[$0] >= 3}) {
                HStack(spacing:0) {
                    ForEach(ids,id:\.self) { id in
                        if styles[id]>=3 {
                            Prism(stage:self,id:id).frame(maxWidth:.infinity,maxHeight:.infinity)
                        } else {
                            Color.clear.frame(maxWidth:.infinity,maxHeight:.infinity)
                        }
                    }
                }
            }
        }
    }

    private var artwork: some View {
        let mood = Emotion(phrase)
        let fps = speaker == -1 && !busy ? 24.0 : 48.0
        return TimelineView(.animation(minimumInterval: 1/fps, paused: reduceMotion || phase == .background)) { clock in
            Canvas { canvas,size in
                let t = reduceMotion ? 1.5 : clock.date.timeIntervalSinceReferenceDate
                let width = size.width / Double(max(1,ids.count))
                let affect = reduceMotion ? mood.weights : weights(clock.date)
                for (n,id) in ids.enumerated() where styles.indices.contains(id) && styles[id] < 3 {
                    var g = canvas
                    g.translateBy(x:width*(Double(n)+0.5),y:size.height*0.51)
                    let scale = min(width/455,size.height/444)
                    g.scaleBy(x:scale,y:scale)
                    let partner = ids.count>1 && speaker>=0 && speaker != id
                    let look = partner ? (n==0 ? 1.0 : -1.0) : 0
                    let nodAge = clock.date.timeIntervalSince(lastNod)
                    let nod = reduceMotion ? 0 : exp(-pow((nodAge-0.18)/0.105,2))*6 - exp(-pow((nodAge-0.38)/0.16,2))*1.8
                    let pause = clock.date.timeIntervalSince(lookAway)
                    let thinking = speaker == -2 && pause>0 && pause<1.25 ? sin(pause*Double.pi/1.25) : 0
                    let speaking = speaker==id
                    let mouth = speaking ? shape.opening : 0
                    let expression = partner || ids.count>1 && !speaking ? SIMD3<Double>.zero : affect
                    draw(g,t+Double(id)*1.27,styles[id],mouth,expression,look,nod,thinking,speaking)
                }
            }
        }
        .onChange(of:level > 0.12 && speaker == -2) { _,active in
            let now=Date()
            if active {
                if !heardSpeech {soundStarted=now}
                heardSpeech=true
                lookAway = .distantPast
            } else if heardSpeech && now.timeIntervalSince(soundStarted)>0.42 {
                heardSpeech=false
                if now.timeIntervalSince(lastNod)>2.4 {lastNod=now}
                lookAway=now
            }
        }
        .onChange(of:speaker) { _,newValue in
            if newValue != -2 {heardSpeech=false;lookAway = .distantPast}
        }
        .onChange(of:mood,initial:true) { _,newMood in
            let now = Date()
            prior = weights(now)
            target = newMood.weights
            transitionStart = now
        }
        .accessibilityHidden(true)
    }

    private func draw(_ context:GraphicsContext, _ time:Double, _ style:Int, _ mouth:Double,
                      _ affect: SIMD3<Double>, _ look:Double, _ nod:Double, _ thinking:Double, _ speaking:Bool) {
        var g=context
        let dark=style==1
        let joy=affect.x, concern=affect.y, curiosity=affect.z
        let listening = speaker == -2
        let motion = reduceMotion ? 0.0 : 1.0
        let emphasis = speaking ? shape.accent : 0
        let breathing = (sin(time*1.37)+sin(time*0.64)*0.31)*motion
        let tilt = motion*pose.roll*0.28 + 0.078*curiosity - 0.046*concern + 0.016*joy + (listening ? 0.048 : 0)
        // Eyes rest on a target, then take a short saccade to the next fixation.
        func fixation(_ period:Double, _ seed:Double) -> Double {
            let cycle=time/period
            let location=floor(cycle)
            let fraction=min(1,(cycle-location)*period/0.105)
            func value(_ index:Double)->Double {
                let n=sin(index*73.41+seed)*934.29
                let v=n-floor(n)-0.5
                return 4*v*abs(v)
            }
            return value(location-1)+(value(location)-value(location-1))*fraction*fraction*(3-2*fraction)
        }
        let focus = listening ? 0.29 : 1.0
        let gazeX = look*11 + motion*(focus*fixation(1.47,5)*(pose.present ? 3 : 9) + thinking*8 + pose.x*12)
        let gazeY = pose.y*7*motion + (busy && speaker == -1 ? -6.0 : 0) + focus*fixation(1.93,12)*4*motion-thinking*6*motion
        let interval=floor(time/4.8)
        let blinkTime=time-interval*4.8
        let blinkAt=2.35+1.38*sin(interval*19.71)
        let gap=blinkTime-blinkAt
        let distance=sin(interval*41)>0.65 ? min(abs(gap),abs(gap-0.29)) : abs(gap)
        let open = reduceMotion ? 1 : min(1,max(0.03,distance*10))
        let aura=Color(red:0.48+joy*0.48+concern*0.47-curiosity*0.33,
                       green:0.38+joy*0.19+concern*0.03+curiosity*0.43,
                       blue:1-joy*0.49-concern*0.59)
        let ink=Color(red:0.033,green:0.045,blue:0.063)
        let mint=Color(red:0.58,green:0.91,blue:0.78)
        let light=dark ? aura : (style==2 ? Color.orange : mint)
        let environment = dark ? light : Color(red:0.32+joy*0.67+concern*0.67, green:0.82-concern*0.37, blue:0.69+curiosity*0.3-joy*0.35)
        func oval(_ x:Double,_ y:Double,_ a:Double,_ b:Double,_ color:Color){
            g.fill(Path(ellipseIn:CGRect(x:x-a,y:y-b,width:2*a,height:2*b)),with:.color(color))
        }
        func stroke(_ a:CGPoint,_ b:CGPoint,_ control:CGPoint,_ color:Color,_ w:Double){
            var p=Path();p.move(to:a);p.addQuadCurve(to:b,control:control)
            g.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:w,lineCap:.round))
        }
        func mist(_ x:Double,_ y:Double,_ r:Double,_ color:Color){
            let point=CGPoint(x:x,y:y)
            let gradient=Gradient(colors:[color,.clear])
            g.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)),with:.radialGradient(gradient,center:point,startRadius:0,endRadius:r))
        }
        mist(0,0,244,environment.opacity(0.29+0.23*mouth))
        let intensity = 0.08 + mouth*0.11 + joy*0.05
        for side in [-1.0,1.0] {
            for band in 0..<3 {
                var ribbon = Path()
                let offset = 13.0*Double(band)
                for i in 0...20 {
                    let u = Double(i)/20
                    let angle = 8*u+time*0.91+offset*0.12+side
                    let swirl = sin(angle)*(15+8*mouth)+sin(angle*2.1)*6
                    let point = CGPoint(x:side*(145+offset+swirl), y:185-u*365)
                    if i==0 {ribbon.move(to:point)} else {ribbon.addLine(to:point)}
                }
                let fade = Gradient(colors:[.clear,environment.opacity(intensity),.clear])
                let color = GraphicsContext.Shading.linearGradient(fade,startPoint:.init(x:0,y:185),endPoint:.init(x:0,y:-180))
                g.stroke(ribbon,with:color,style:StrokeStyle(lineWidth:Double(3-band)*2,lineJoin:.round))
            }
        }
        for i in 0..<44 {
            let f=Double(i)
            let phase=(time*0.09+f*0.618).truncatingRemainder(dividingBy:1)
            let x=sin(f*55)*220+sin(time+f)*13
            let y=210-phase*420
            let fade=sin(phase*Double.pi)
            oval(x,y,1.2,1.2,environment.opacity(fade*0.72))
            if i<18 {
                let side:Double=i%2==0 ? 1 : -1
                let drift=sin(time*1.5+phase*8+f)*(23+mouth*7)
                mist(side*(143+drift),y,52+phase*38,environment.opacity((0.23+mouth*0.09)*fade))
            }
        }
        oval(0,191,84+sin(time*2)*6,5,light.opacity(0.18))
        let headX=gazeX*0.22+pose.x*5*motion
        g.translateBy(x:headX,y:breathing*4.6+nod+emphasis*2.8*motion)
        let nearness=(live ? 1.05 : 1.0)+breathing*0.005
        g.scaleBy(x:nearness,y:nearness)
        g.rotate(by:.radians(sin(time*0.77)*0.022+tilt+headX*0.009))
        if dark {
            var hood=Path()
            hood.move(to:.init(x:0,y:-185))
            hood.addCurve(to:.init(x:180,y:131),control1:.init(x:151,y:-164),control2:.init(x:135,y:36))
            hood.addCurve(to:.init(x:-180,y:131),control1:.init(x:110,y:177),control2:.init(x:-110,y:177))
            hood.addCurve(to:.init(x:0,y:-185),control1:.init(x:-135,y:36),control2:.init(x:-151,y:-164))
            hood.closeSubpath()
            g.fill(hood,with:.linearGradient(Gradient(colors:[light.opacity(0.85),Color(white:0.12),Color(white:0.04)]),startPoint:.init(x:0,y:-195),endPoint:.init(x:0,y:132)))
            let rim=Gradient(colors:[.white.opacity(0.8),light.opacity(0.6),light.opacity(0.05)])
            g.stroke(hood,with:.linearGradient(rim,startPoint:.init(x:-115,y:-160),endPoint:.init(x:95,y:143)),lineWidth:2)
            for side in [-1.0,1.0] {
                for j in 0..<4 {
                    let i=Double(j)
                    stroke(.init(x:side*(15+i*20),y:-155+i*15),.init(x:side*(126+i*12),y:142-i*4),.init(x:side*(142+i*2),y:-68+i*14),light.opacity(0.08+i*0.025),1.4+i)
                }
            }
            oval(0,18,130,136,Color(white:0.018))
            let face = Path(ellipseIn:CGRect(x:-105,y:-59,width:210,height:206))
            let shade = Gradient(colors:[Color(red:0.30,green:0.26,blue:0.43),Color(red:0.14,green:0.12,blue:0.22)])
            g.fill(face,with:.linearGradient(shade,startPoint:.init(x:0,y:-59),endPoint:.init(x:0,y:147)))
            mist(-6,56,91,light.opacity(0.19))
            for s in [-1.0,1.0] {
                stroke(.init(x:0,y:-115),.init(x:141*s,y:132),.init(x:113*s,y:-74),Color(white:0.065),27)
                stroke(.init(x:0,y:-128),.init(x:151*s,y:126),.init(x:129*s,y:-80),light.opacity(0.5),3)
                mist(s*43,14,65,light.opacity(0.55))
                let eyeHeight=(29+3*curiosity-4*joy+1.8*emphasis)*open
                let cx=s*43+headX
                let cy=14.0+nod*0.26
                let irisX=cx+gazeX*0.76-3*s
                let irisY=cy+gazeY*open
                let eye=Path(ellipseIn:CGRect(x:cx-32,y:cy-eyeHeight,width:64,height:eyeHeight*2))
                var eyeLayer=g
                eyeLayer.clip(to:eye)
                let pearl=Gradient(colors:[Color(white:0.98),Color(red:0.68,green:0.66,blue:0.89)])
                eyeLayer.fill(eye,with:.radialGradient(pearl,center:.init(x:cx,y:cy+6),startRadius:5,endRadius:35))
                func iris(_ x:Double,_ y:Double,_ radius:Double,_ color:Color){
                    let circle=CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)
                    eyeLayer.fill(Path(ellipseIn:circle),with:.color(color))
                }
                iris(irisX,irisY,20,ink)
                iris(irisX,irisY,18,light)
                iris(irisX,irisY-2,15,Color(red:0.15,green:0.10,blue:0.29))
                iris(irisX,irisY,11.8+curiosity*1.9+emphasis,ink)
                iris(irisX-5,irisY-7,4.3,.white)
                iris(irisX+7,irisY+6,1.9,.white.opacity(0.8))
                g.stroke(eye,with:.color(ink.opacity(0.88)),lineWidth:2.5)
                let lift = 10*curiosity*(1+s)/2 + 5*joy + 7*emphasis
                stroke(.init(x:17*s,y:-21-lift-9*concern),.init(x:72*s,y:-21-lift+7*concern),.init(x:43*s,y:-38-lift),ink,8)
                mist(s*68,53,26,Color.pink.opacity(0.10+joy*0.22))
                for j in 0..<3 {oval(s*(61+Double(j)*7),52+Double(j%2)*4,1.45,1.45,light.opacity(0.6))}
            }
            mist(0,-116,42,light.opacity(0.35+mouth*0.4))
            stroke(.init(x:-22,y:-116),.init(x:22,y:-116),.init(x:0,y:-153),light,1.6)
            oval(0,-116,15,20,Color(red:0.96,green:0.78,blue:0.48))
            oval(0,-116,13,18,ink)
            oval(0,-116,7,11,light)
            oval(-2,-120,2,3,.white)
        } else {
            let skin=style==0 ? mint : Color(red:1,green:0.72,blue:0.4)
            for s in [-1.0,1.0] {
                var ear=Path()
                ear.move(to:.init(x:s*125,y:-13))
                ear.addLine(to:.init(x:s*197,y:-42))
                ear.addQuadCurve(to:.init(x:s*129,y:51),control:.init(x:s*189,y:26))
                g.fill(ear,with:.color(skin.opacity(0.8)))
            }
            oval(0,5,149,151,skin.opacity(0.6));oval(-3,-5,146,149,skin)
            var ring=g
            ring.rotate(by:.radians(-0.22))
            ring.stroke(Path(ellipseIn:CGRect(x:-77,y:-165,width:154,height:30)),with:.color(.orange),lineWidth:6)
            ring.fill(Path(ellipseIn:CGRect(x:65,y:-164,width:26,height:26)),with:.color(.orange))
            for s in [-1.0,1.0] {
                oval(s*97,43,21,10,.orange.opacity(0.65))
                for i in 0...2 {oval(s*(91+Double(i)*7),42+Double(i%2)*4,1.8,1.8,.brown)}
                let height = (61-7*joy+4*curiosity)*open
                oval(s*48,-5,52,height+2,ink)
                oval(s*48,-5,50,height,.white)
                let x = s*38+gazeX
                let y = -5+gazeY*open
                oval(x,y,11,15*open,ink)
                oval(x-3,y-5*open,3.5,3.5*open,.white)
                let lift = 12*curiosity*(1+s)/2 + 6*joy + 5*mouth
                stroke(.init(x:29*s,y:-82-10*concern-lift),.init(x:91*s,y:-77+8*concern-lift),.init(x:62*s,y:-103+sin(time*2)*4-lift),ink,8)
                if style==2 {
                    oval(s*49,-6,55,37,ink)
                    oval(s*49,-6,50,32,Color(red:0.13,green:0.16,blue:0.21))
                    oval(x,y,9,12*open,.orange)
                    oval(x-3,y-4*open,3,3*open,.white)
                    oval(s*51+gazeX*0.3,-25,24,2,Color.white.opacity(0.48))
                }
            }
        }
        // The same curve forms the resting smile and the moving corners.
        let spread = speaking ? shape.spread : 0
        let halfWidth = 25 + 7*joy - 4*curiosity + spread*26 + mouth*3
        let centerY = 78.0 + nod*0.45
        let smile = (dark ? 6.0 : 10.0) + 9*joy - 15*concern - 5*curiosity
        let jaw = max(0,mouth-0.035)*32
        let left=CGPoint(x:-halfWidth+headX,y:centerY-smile*0.58)
        let right=CGPoint(x:halfWidth+headX,y:centerY-smile*0.58-4*curiosity)
        let top=CGPoint(x:headX,y:centerY+smile*0.68-jaw*0.68)
        let bottom=CGPoint(x:headX,y:centerY+smile*0.68+jaw*1.6)
        var lips=Path()
        lips.move(to:left)
        lips.addQuadCurve(to:right,control:top)
        lips.addQuadCurve(to:left,control:bottom)
        lips.closeSubpath()
        let outline=dark ? Color(red:0.12,green:0.055,blue:0.18) : ink
        g.fill(lips,with:.color(outline))
        g.stroke(lips,with:.color(outline),style:StrokeStyle(lineWidth:4.3,lineJoin:.round))
        if jaw>1 {
            var inside=g
            inside.clip(to:lips)
            let tongue=CGRect(x:headX-17,y:centerY+jaw*0.46,width:34,height:16)
            inside.fill(Path(ellipseIn:tongue),with:.color(Color(red:0.91,green:0.39,blue:0.49)))
            let teeth=CGRect(x:headX-halfWidth*0.76,y:centerY-jaw*0.42-4,width:halfWidth*1.52,height:9)
            inside.fill(Path(roundedRect:teeth,cornerRadius:4),with:.color(Color(white:0.98)))
        }
        if dark {oval(headX,centerY+smile*0.16+jaw*0.8+7,8,1.5,light.opacity(0.45))}
        if busy {for i in -1...1 {oval(Double(i)*17,178+sin(time*6+Double(i))*4,4,4,light)}}
    }
}

// One material per speaker. Keep the same animated mouth, gaze and touch mesh.
extension Stage {
    func costume(_ id:Int)->SIMD4<Float> {
        guard styles[id] == 9, outfits.indices.contains(id) else{return .zero}
        return outfits[id]
    }
}
enum Masquerade {
    static let names=["אריה","צב","מטוס","טנק"]
    static let patterns=[
        #"(?<!\p{L})(?:אריה|lion|лев|львом)(?!\p{L})"#,
        #"(?<!\p{L})(?:צב|turtle|tortoise|черепаха|черепахой)(?!\p{L})"#,
        #"(?<!\p{L})(?:מטוס|(?:air)?plane|jet|самол[её]т(?:ом)?)(?!\p{L})"#,
        #"(?<!\p{L})(?:טנק|tank|танк(?:ом)?)(?!\p{L})"#]
    static func match(_ text:String)->Int? {
        let clean=text.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:nil)
        guard clean.range(of:#"(?:אני|הפכתי|נהייתי|i['’ ]?m|i am|я)\s+(?:(?:עכשיו|כבר|רוצה להיות|היום|теперь|now|a|an|стал)\s+){0,3}ל?(?:אריה|צב|מטוס|טנק|lion|turtle|tortoise|(?:air)?plane|jet|tank|лев|львом|черепаха|черепахой|самол[её]т(?:ом)?|танк(?:ом)?)(?!\p{L})"#,options:.regularExpression) != nil else{return nil}
        return patterns.firstIndex{clean.replacingOccurrences(of:" ל",with:" ").range(of:$0,options:.regularExpression) != nil}
    }
}

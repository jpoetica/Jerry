import SwiftUI

enum Finish {
    static let ice=Color(red:0.52,green:0.96,blue:0.85)
    static let gold=Color(red:1,green:0.78,blue:0.52)
    static let ink=Color(red:0.025,green:0.041,blue:0.066)
    static let slate=Color(red:0.13,green:0.17,blue:0.21)
    static let edge=Color.white.opacity(0.105)
    static let soft=Color(red:0.72,green:0.78,blue:0.82)
}
struct JerryMark:View {
    var body:some View {
        ZStack {
            Circle().stroke(Finish.ice,lineWidth:1.55).frame(width:19,height:19)
            Capsule().stroke(Finish.ice,lineWidth:1.1).frame(width:29,height:8).rotationEffect(.degrees(-33))
            Circle().fill(Finish.gold).frame(width:5,height:5).offset(x:10,y:-7)
        }.frame(width:28,height:26)
    }
}
struct KeyStyle:ButtonStyle {
    var accent=Finish.ice
    func makeBody(configuration:Configuration)->some View {
        HoverKey(content:configuration.label,down:configuration.isPressed,tint:accent)
    }
    private struct HoverKey:View {
        var content:ButtonStyleConfiguration.Label
        let down:Bool
        let tint:Color
        @State private var hot=false
        @Environment(\.accessibilityReduceMotion) var reduced
        var body:some View {
            content.contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius:10).fill(tint.opacity(down ? 0.22:hot ? 0.105:0)))
                .scaleEffect(!reduced && down ? 0.94:1)
                .onHover{hot=$0}
                .animation(reduced ? nil:.easeOut(duration:0.12),value:hot)
        }
    }
}
struct VoiceSignal:View {
    let level:Double
    let busy:Bool
    let tint:Color
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        TimelineView(.animation(minimumInterval:0.05,paused:reduced || !busy)){date in
            Canvas {ctx,size in
                let t=date.date.timeIntervalSinceReferenceDate
                let power=reduced ? 0.0:min(1,max(0,level))
                for i in 0..<11 {
                    let x=Double(i)
                    let a=max(0,1-abs(x-5)/6)
                    let wave=busy && !reduced ? (1+sin(x*0.8-t*5))*0.33 : 0
                    let h=2+a*(2+12*max(wave,power*(0.75+0.25*sin(x*4))))
                    let rect=CGRect(x:3.6*x,y:(size.height-h)*0.5,width:2.1,height:h)
                    ctx.fill(Path(roundedRect:rect,cornerRadius:1.05),with:.color(tint.opacity(0.43+0.57*a)))
                }
            }
        }.frame(width:39,height:20).accessibilityHidden(true)
    }
}
struct TreatFlight:View {
    let food:String
    let start:Date
    let count:Int
    let slot:Int
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        TimelineView(.animation(minimumInterval:1/50)){clock in
            let t=min(1,max(0,clock.date.timeIntervalSince(start)/0.54))
            GeometryReader {geo in
                let w=geo.size.width/Double(max(1,count))
                let h=geo.size.height
                let endX=(Double(slot)+0.5)*w
                let endY=h*0.5+0.17*min(h,w/1.14)
                let u=reduced ? 1:t*t*(3-2*t)
                ZStack {
                    Text(food).font(.system(size:52))
                        .rotationEffect(.degrees(reduced ? 0:24-65*u))
                        .shadow(color:.black.opacity(0.6),radius:4,y:4)
                        .scaleEffect(1.07-0.94*pow(t,4))
                        .opacity(1-pow(t,7))
                        .position(x:endX-(1-u)*w*0.32,y:endY+(1-u)*h*0.21-(reduced ? 0:sin(u * .pi)*0.16*h))
                    if t>0.64 && !reduced {
                        let p=(t-0.64)/0.36
                        ForEach(0..<7,id:\.self){i in
                            let a=Double(i)*2.4
                            Circle().fill(Finish.gold).frame(width:4,height:4).opacity(1-p)
                                .position(x:endX+cos(a)*p*55,y:endY+sin(a)*p*40)
                        }
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct GameTile:View {
    let index:Int
    static let icons=["square.grid.3x3.fill","suit.spade.fill","circle.grid.3x3.fill","crown.fill","rectangle.stack.fill","circle.dotted","suit.club.fill","xmark.circle.fill"]
    static let captions=["קבוצות ורצפים","עם העברות","אלכסונים ומלכות","לבן פותח","קלונדייק","סיבוב אחד","עד 21","שלושה ברצף"]
    var body:some View {
        HStack(spacing:10){
            Image(systemName:Self.icons[index]).font(.system(size:19,weight:.medium))
                .frame(width:34,height:34).foregroundStyle(index%3==0 ? Finish.gold:Finish.ice)
            VStack(alignment:.leading,spacing:3){
                Text(WorldMenu.titles[index]).font(.system(size:14,weight:.semibold))
                Text(Self.captions[index]).font(.system(size:11)).foregroundStyle(Finish.soft)
            }
            Spacer(minLength:0)
        }.padding(9).frame(maxWidth:.infinity).background(.white.opacity(0.052),in:RoundedRectangle(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(Finish.edge))
    }
}

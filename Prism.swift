import MetalKit
import SwiftUI

struct PrismFrame {
    var simulation=SIMD4<Float>(3,0,1,0)
    var screen=SIMD4<Float>(0,0,0,1)
    var face=SIMD4<Float>.zero
    var mood=SIMD4<Float>.zero
    var pose=SIMD4<Float>.zero
    var touch=SIMD4<Float>(0,0,0,10)
    var motion=SIMD4<Float>.zero
    var speech=SIMD4<Float>.zero
    var caress=SIMD4<Float>.zero
    var vista=SIMD4<Float>.zero
    var art=SIMD4<Float>.zero
    var eyes=SIMD4<Float>.zero
    var mouth=SIMD4<Float>.zero
    var costume=SIMD4<Float>.zero
}

final class PrismRenderer:NSObject,MTKViewDelegate {
    let relief:MTLRenderPipelineState
    let mesh:MTLBuffer
    let loader:MTKTextureLoader
    let resources:URL
    private var portraits=[Int:MTLTexture]()
    private func portrait(_ index:Int)->MTLTexture? {
        if let texture=portraits[index] {return texture}
        let url=resources.appendingPathComponent("Jerry.png")
        let texture=try? loader.newTexture(URL:url,options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft.rawValue])
        portraits[index]=texture
        return texture
    }
    let solver:MTLComputePipelineState
    let particles:MTLBuffer
    let pipeline:MTLRenderPipelineState
    let queue:MTLCommandQueue
    var target=PrismFrame()
    var frame=PrismFrame()
    var reduced=false
    var started=CACurrentMediaTime()
    var last=0.0
    var pulse:Float=0
    var lastTouch = -20.0
    var pressed=false
    var stroking=false
    var lastPet = -10.0
    func touch(_ point:CGPoint, in bounds:CGRect, down:Bool) {
        guard bounds.width>0,bounds.height>0 else{return}
        let ratio=Float(bounds.width/bounds.height)
        let scale:Float=0.90*min(1,ratio/1.03)
        let x=Float(2*point.x/bounds.width-1)*ratio/scale
        let y=Float(2*point.y/bounds.height-1)/scale
        if down != pressed { lastTouch=CACurrentMediaTime()-started }
        // Share head-space bounds with the portrait, independent of aspect.
        let fit = min(1,ratio/1.14)
        let px = x*scale/fit, py = y*scale/fit
        let inside = down && target.simulation.x==9 && px*px+py*py < 0.59
        if inside {
            let now = CACurrentMediaTime()-started
            if !stroking && now-lastPet>0.6 {
                NotificationCenter.default.post(name:Notification.Name("JerryPet"),object:nil)
            }
            lastPet=now
            target.caress.x=max(-1,min(1,px*2.2))
            target.caress.y=max(-1,min(1,py*2.2))
        }
        stroking=inside
        pressed=down
        target.touch=SIMD4(x,y,down ? 1:0,0)
        if down {frame.touch.x=x;frame.touch.y=y}
    }
    var wasSpeaking=false
    var lastInput = -10.0
    var trackingTurn=false
    var answeredPause=false
    var speaking=false
    var previousPhrase=""
    init(device:MTLDevice,source:URL) throws {
        let library=try device.makeLibrary(source:String(contentsOf:source,encoding:.utf8),options:nil)
        resources=source.deletingLastPathComponent()
        loader=MTKTextureLoader(device:device)
        let surface=MTLRenderPipelineDescriptor()
        surface.vertexFunction=library.makeFunction(name:"felineSurface")
        surface.fragmentFunction=library.makeFunction(name:"felineColor")
        surface.colorAttachments[0].pixelFormat = .bgra8Unorm
        relief=try device.makeRenderPipelineState(descriptor:surface)
        var triangles=[UInt16]()
        triangles.reserveCapacity(320*192*6)
        for y in 0..<192 {
            for x in 0..<320 {
                let a=UInt16(y*321+x)
                triangles.append(contentsOf:[a,a+321,a+1,a+1,a+321,a+322])
            }
        }
        mesh=device.makeBuffer(bytes:triangles,length:triangles.count*2,options:.storageModeShared)!
        solver=try device.makeComputePipelineState(function:library.makeFunction(name:"integrate")!)
        particles=device.makeBuffer(length:131072*48,options:.storageModePrivate)!
        let config=MTLRenderPipelineDescriptor()
        config.vertexFunction=library.makeFunction(name:"project")
        config.fragmentFunction=library.makeFunction(name:"illuminate")
        let color=config.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled=true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .one
        pipeline=try device.makeRenderPipelineState(descriptor:config)
        queue=device.makeCommandQueue()!
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func encode(_ buffer:MTLCommandBuffer,_ pass:MTLRenderPassDescriptor,_ size:CGSize,_ time:Double){
        let reset=last==0 || time-last>0.5
        frame.simulation=SIMD4(target.simulation.x,Float(time-last),reset ? 1:0,reduced ? 1:0)
        let dt=Float(max(0.001,min(0.08,time-last)))
        last=time
        let t:Float=reduced ? 0.5 : Float(time)
        let energy=speaking ? target.face.z:0
        if target.face.w>0 && target.motion.w>0.105 {
            lastInput=time
            trackingTurn=true
            answeredPause=false
        }
        if speaking || target.face.w==0 { trackingTurn=false }
        let gap=time-lastInput
        let acknowledging=trackingTurn && gap>0.125 && gap<2.2
        if acknowledging && !answeredPause {
            answeredPause=true
            pulse=0.72
        }
        target.motion.z=acknowledging ? 0.9 : (target.face.w==0 ? target.motion.z:0)
        if speaking && !wasSpeaking {pulse=1}
        wasSpeaking=speaking
        pulse*=exp(-dt*3.2)
        let cat=target.simulation.x >= 8
        let priorJaw=frame.face.x
        frame.face+=(target.face-frame.face)*(1-exp(-dt*38))
        if cat {
            // Jaw mass resists high-frequency changes. Use the same relaxation
            // at every frame rate, with slightly longer release through vowels.
            let tau:Float=target.face.x>priorJaw ? 0.029:0.050
            frame.face.x=priorJaw+(target.face.x-priorJaw)*(1-exp(-dt/tau))
        }
        if target.vista.y != frame.vista.y {
            if frame.vista.z>=0.5 {frame.vista.x=frame.vista.y}
            frame.vista.y=target.vista.y
            frame.vista.z=0
        }
        frame.vista.z=min(1,frame.vista.z+dt*(reduced ? 1000:1.84))
        frame.vista.w+=(target.vista.w-frame.vista.w)*(1-exp(-dt*9))
        frame.costume+=(target.costume-frame.costume)*(1-exp(-dt*9))
        frame.speech+=(target.speech-frame.speech)*(1-exp(-dt*19))
        let petAge=Float(max(0,time-lastPet))
        target.caress.z=target.simulation.x==9 ? (stroking ? 1:exp(-max(0,petAge-0.26)*3.4)):0
        frame.caress+=(target.caress-frame.caress)*(1-exp(-dt*12))
        frame.motion+=(target.motion-frame.motion)*(1-exp(-dt*10))
        frame.mood+=(target.mood-frame.mood)*(1-exp(-dt*5))
        frame.mood.w=reduced ? 0 : max(pulse,energy*0.64)
        // The eyes land before the head, then the neck settles. Suppress
        // wandering when a viewer is tracked or while listening to a turn.
        let fixation=floor(t*0.67+0.21*sin(t*1.13))
        let engagement=max(target.face.w,min(1,abs(target.motion.x)*28+abs(target.motion.y)*32))
        let gaze=sin(71.71*fixation)*(1-0.77*engagement)
        let yaw=0.064*sin(t*1.37)-0.145*gaze
        let listening=min(1,target.motion.w*2.8)*target.face.w
        frame.caress.w+=(listening-frame.caress.w)*(1-exp(-dt*7))
        let pitch=0.04*sin(t*2.3)-energy*0.07
        let blinkPhase=(t+0.46*sin(1.2*t)).truncatingRemainder(dividingBy:4.07)-2.03
        let blink=1-min(1,abs(blinkPhase)*(blinkPhase<0 ? 14:7.4))
        frame.touch.z+=(target.touch.z-frame.touch.z)*(1-exp(-dt*(pressed ? 26:6)))
        frame.touch.w=reduced ? 10 : Float(max(0,time-lastTouch))
        var goal=target.pose
        if frame.touch.z>0.01 && target.simulation.x != 9 {
            let pull=min(1,frame.touch.z)
            goal.x-=max(-0.32,min(0.32,frame.touch.x*0.35))*pull
            goal.y-=max(-0.24,min(0.24,frame.touch.y*0.31))*pull
            frame.motion.x+=min(0.033,max(-0.033,frame.touch.x*0.05))*pull*dt*10
            frame.motion.y+=min(0.026,max(-0.026,frame.touch.y*0.04))*pull*dt*10
        }
        if !reduced {
            let eyeSpeed=1-exp(-dt*24)
            let focus:Float=target.face.w>0 ? 0.36:1
            frame.motion.x+=eyeSpeed*(target.motion.x+focus*0.026*gaze-frame.motion.x)
            frame.motion.y+=eyeSpeed*(target.motion.y+0.011*cos(4.61*fixation)+0.014*frame.motion.z-frame.motion.y)
            goal.x+=yaw*(1-target.face.w*0.72)
            goal.y+=pitch-0.095*frame.caress.w
            goal.z+=0.105*frame.caress.w*sin(t*1.57)
            if cat {
                goal.z+=0.055*frame.mood.w*sin(t*3.15)
                goal.y-=0.035*frame.mood.w
            }
            if acknowledging {
                let nod=Float(gap-0.125)
                goal.y+=0.135*sin(nod*15)*exp(-nod*4.1)
                goal.x+=0.085*sin(nod*4.5)*exp(-nod*1.8)
            }
            goal.z+=0.038*sin(t*1.03)+frame.mood.z*0.09
            goal.w=blink
        }
        if target.simulation.x>=8 {
            if !reduced && speaking {
                goal.z+=0.065*sin(4.3*t)*frame.face.x
                goal.y-=0.067*frame.face.x
            }
            goal.x*=0.58
            goal.y*=0.72
            goal.z+=0.08*frame.mood.z-0.065*frame.mood.y
            if target.simulation.x==9 {
                let pet=frame.caress.z
                goal.w=max(goal.w,pet*1.07)
                if !reduced {
                    goal.z+=pet*(0.17*frame.caress.x+0.035*sin(t*5))
                    goal.x-=pet*frame.caress.x*0.14
                    goal.y-=pet*(0.105+0.05*frame.caress.y)
                }
                goal.x=0.29*tanh(goal.x/0.29)
                goal.y=0.19*tanh(goal.y/0.19)
                goal.z=0.26*tanh(goal.z/0.26)
            }
        }
        frame.pose+=(goal-frame.pose)*(1-exp(-dt*(cat ? 7.9:12)))
        frame.pose.w=goal.w
        frame.screen=SIMD4(Float(size.width),Float(size.height),t,max(0.65,Float(min(size.height,size.width))/575))
        let scene=Scenery.shared
        let active=frame.simulation.x==9
        let custom=active && scene.face != nil && scene.marks.count==3
        let backdrop=active ? scene.sky:nil
        let targetMix:Float=backdrop==nil ? 0:1
        frame.art.x=targetMix==0 ? 0:min(1,frame.art.x+dt*(reduced ? 1000:2.6))
        frame.art.y=custom ? 1:0
        if custom {
            let pts=scene.marks
            frame.eyes=SIMD4(pts[0].x,pts[0].y,pts[1].x,pts[1].y)
            frame.mouth=SIMD4(pts[2].x,pts[2].y,0,0)
        }
        guard let compute=buffer.makeComputeCommandEncoder() else{return}
        compute.setComputePipelineState(solver)
        compute.setBytes(&frame,length:MemoryLayout<PrismFrame>.stride,index:0)
        compute.setBuffer(particles,offset:0,index:1)
        compute.dispatchThreads(MTLSize(width:131072,height:1,depth:1),threadsPerThreadgroup:MTLSize(width:256,height:1,depth:1))
        compute.endEncoding()
        guard let encoder=buffer.makeRenderCommandEncoder(descriptor:pass) else{return}
        if frame.simulation.x>=8,let image=portrait(Int(frame.simulation.x)) {
            encoder.setRenderPipelineState(relief)
            encoder.setVertexBytes(&frame,length:MemoryLayout<PrismFrame>.stride,index:0)
            encoder.setFragmentBytes(&frame,length:MemoryLayout<PrismFrame>.stride,index:0)
            encoder.setFragmentTexture(custom ? scene.face:image,index:0)
            encoder.setFragmentTexture(backdrop ?? image,index:1)
            encoder.drawIndexedPrimitives(type:.triangle,indexCount:320*192*6,indexType:.uint16,indexBuffer:mesh,indexBufferOffset:0)
        }
        encoder.setVertexBuffer(particles,offset:0,index:1)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&frame,length:MemoryLayout<PrismFrame>.stride,index:0)
        encoder.drawPrimitives(type:.point,vertexStart:0,vertexCount:131072)
        encoder.endEncoding()
    }
    func draw(in view:MTKView){
        guard let window=view.window,window.occlusionState.contains(.visible),
              let pass=view.currentRenderPassDescriptor,let drawable=view.currentDrawable,
              let buffer=queue.makeCommandBuffer() else{return}
        encode(buffer,pass,view.drawableSize,CACurrentMediaTime()-started)
        buffer.present(drawable)
        buffer.commit()
    }
}

final class FieldView:MTKView {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    private func track(_ event:NSEvent,down:Bool){
        var point=convert(event.locationInWindow,from:nil)
        if isFlipped {point.y=bounds.height-point.y}
        (delegate as? PrismRenderer)?.touch(point,in:bounds,down:down)
    }
    override func mouseDown(with event:NSEvent){
        if event.clickCount==2 {window?.toggleFullScreen(nil);return}
        track(event,down:true)
    }
    override func mouseDragged(with event:NSEvent){track(event,down:true)}
    override func mouseUp(with event:NSEvent){track(event,down:false)}
}

struct Prism: NSViewRepresentable {
    let stage:Stage
    let id:Int
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeCoordinator()->PrismRenderer? {
        guard let gpu=MTLCreateSystemDefaultDevice(),let url=Bundle.main.url(forResource:"Prism",withExtension:"metal") else{return nil}
        return try? PrismRenderer(device:gpu,source:url)
    }
    func makeNSView(context:Context)->MTKView {
        let view=FieldView(frame:.zero,device:context.coordinator?.queue.device)
        view.clearColor=MTLClearColorMake(0.012,0.014,0.024,1)
        view.delegate=context.coordinator
        if context.coordinator==nil {
            let label=NSTextField(labelWithString:"Metal אינו זמין · אפשר לבחור דמות אחרת")
            label.sizeToFit()
            view.addSubview(label)
        }
        return view
    }
    func updateNSView(_ view:MTKView,context:Context) {
        guard let renderer=context.coordinator else{return}
        renderer.target.simulation.x=Float(stage.styles[id])
        let speaking=stage.speaker==id
        let forced=stage.styles[id]>=8 ? Float(max(stage.songJaw,stage.eating)):0
        renderer.target.vista.y=Float(stage.worldIndex)
        renderer.target.vista.w=stage.robot ? 1:0
        let active=stage.live || stage.busy || speaking || forced>0
        let fps=reduced ? 20 : (active ? 60 : 30)
        if view.preferredFramesPerSecond != fps {view.preferredFramesPerSecond=fps}
        renderer.speaking=speaking
        renderer.reduced=reduced
        let shape=stage.shape
        let mood=Emotion(stage.phrase).weights
        if stage.phrase != renderer.previousPhrase {
            if stage.phrase.last.map({"!?".contains($0)}) == true {renderer.pulse=1}
            renderer.previousPhrase=stage.phrase
        }
        renderer.target.face=SIMD4(speaking ? Float(shape.opening):0,speaking ? Float(shape.spread):0,speaking ? Float(shape.accent):0,stage.speaker == -2 ? 1:0)
        renderer.target.face.x=max(renderer.target.face.x,forced)
        renderer.target.costume=stage.costume(id)
        renderer.target.speech=speaking ? SIMD4(Float(shape.rounding),Float(shape.closure),Float(shape.teeth),Float(shape.tongue)) : .zero
        renderer.target.mood=SIMD4(Float(mood.x),Float(mood.y),Float(mood.z),0)
        let head=stage.pose
        let partner=stage.ids.count==2 && stage.speaker>=0 && !speaking
        renderer.target.pose=SIMD4(-Float(head.x)*0.25+(partner ? (id==0 ? -0.33:0.33):0),Float(head.y)*0.17,Float(head.roll)*0.45,0)
        renderer.target.motion=SIMD4(Float(head.x)*0.028,-Float(head.y)*0.02,stage.busy ? 1:0,Float(stage.level))
    }
}

import AVFoundation
import Vision
import CoreImage
import SwiftUI

struct HeadPose: Equatable {
    var x = 0.0
    var y = 0.0
    var roll = 0.0
    var present = false
    var facing = false
}

struct FocusFilter {
    var pose = HeadPose()
    var lastForward = -Double.infinity
    private var neutral:CGPoint?
    private var lastSeen = -Double.infinity

    mutating func observe(center:CGPoint?, yaw:Double, pitch:Double, roll:Double, now:Double) -> HeadPose {
        if let center {
            lastSeen = now
            if neutral == nil {neutral = center}
            let base = neutral ?? center
            let facing = abs(yaw) < (pose.facing ? 0.54 : 0.38) && abs(pitch) < 0.48
            if facing {lastForward = now}
            pose.present = true
            pose.x += (max(-1,min(1,(base.x-center.x)*5-yaw*0.5))-pose.x)*0.34
            pose.y += (max(-1,min(1,(base.y-center.y)*6+pitch*0.4))-pose.y)*0.34
            pose.roll += (max(-0.36,min(0.36,roll))-pose.roll)*0.25
        } else if now-lastSeen>0.42 {
            pose.present = false
            pose.x *= 0.7
            pose.y *= 0.7
            pose.roll *= 0.7
            if now-lastSeen>2 {neutral=nil}
        }
        pose.facing = now-lastForward < 0.85
        return pose
    }
}

final class Attention: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published private(set) var active=false
    @Published private(set) var pose=HeadPose()
    @Published var gate=false
    @Published var sharing=false {didSet {if !sharing {sharedJPEG=nil;seen=false}}}
    @Published private(set) var sharedJPEG:String?
    private let converter=CIContext()
    private var lastSample=Date.distantPast
    private var capturedAt=Date.distantPast
    @Published var seen=false
    func markSeen(){if sharing {seen=true}}
    func freshJPEG()->String? {
        guard active,sharing,Date().timeIntervalSince(capturedAt)<4 else{return nil}
        return sharedJPEG
    }
    @Published private(set) var notice=""
    private let queue=DispatchQueue(label:"jerry.local.vision",qos:.userInitiated)
    private var session:AVCaptureSession?
    private var output:AVCaptureVideoDataOutput?
    private var generation=UUID()
    private var filter=FocusFilter()
    private var lastFrame=0.0
    private var watchdog:Timer?
    private var lastUpdate=Date.distantPast
    var blocksSpeech:Bool {active && gate && !pose.facing}
    var label:String {
        if !notice.isEmpty {return notice}
        if !pose.present {return "המצלמה מחפשת פנים"}
        return pose.facing ? "מול המסך" : "מבט הצידה"
    }
    func toggle(){
        if active {stop();return}
        notice="מפעיל מצלמה…"
        active=true
        let key=UUID()
        generation=key
        AVCaptureDevice.requestAccess(for:.video){ [weak self] granted in
            DispatchQueue.main.async {
                guard let self,self.generation==key else{return}
                guard granted else {self.stop("נדרשת הרשאת מצלמה ל־Jerry בהגדרות הפרטיות");return}
                self.queue.async {self.open(key)}
            }
        }
    }
    func stop(_ message:String=""){
        generation=UUID()
        active=false
        gate=false;sharing=false;sharedJPEG=nil
        pose=HeadPose()
        notice=message
        watchdog?.invalidate()
        queue.async {
            self.output?.setSampleBufferDelegate(nil,queue:nil)
            self.session?.stopRunning()
            self.session=nil
            self.output=nil
        }
    }
    private func open(_ key:UUID){
        let camera=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.unspecified) ?? AVCaptureDevice.default(for:.video)
        let capture=AVCaptureSession()
        let video=AVCaptureVideoDataOutput()
        video.alwaysDiscardsLateVideoFrames=true
        video.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
        guard let camera,let source=try? AVCaptureDeviceInput(device:camera),capture.canAddInput(source),capture.canAddOutput(video) else {
            DispatchQueue.main.async {if self.generation==key {self.stop("המצלמה אינה זמינה")}}
            return
        }
        if capture.canSetSessionPreset(.vga640x480) {capture.sessionPreset = .vga640x480}
        capture.addInput(source)
        capture.addOutput(video)
        video.setSampleBufferDelegate(self,queue:queue)
        if let conn=video.connection(with:.video),conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring=false
            conn.isVideoMirrored=false
        }
        session=capture
        output=video
        filter=FocusFilter()
        capture.startRunning()
        DispatchQueue.main.async { [weak self] in
            guard let self,self.generation==key else{return}
            self.lastUpdate=Date()
            self.watchdog=Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){[weak self] _ in
                guard let self,self.active,Date().timeIntervalSince(self.lastUpdate)>1.5 else{return}
                self.pose=HeadPose()
                self.notice="אין תמונה מהמצלמה"
            }
        }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection){
        let now=ProcessInfo.processInfo.systemUptime
        guard output===self.output,now-lastFrame>=0.09,let image=CMSampleBufferGetImageBuffer(sampleBuffer) else{return}
        lastFrame=now
        let faces=VNDetectFaceRectanglesRequest()
        let handler=VNImageRequestHandler(cvPixelBuffer:image,orientation:.up,options:[:])
        try? handler.perform([faces])
        let face=faces.results?.max(by:{$0.boundingBox.width<$1.boundingBox.width})
        let center=face.map {CGPoint(x:$0.boundingBox.midX,y:$0.boundingBox.midY)}
        let observation=filter.observe(center:center,yaw:face?.yaw?.doubleValue ?? 0,pitch:face?.pitch?.doubleValue ?? 0,roll:face?.roll?.doubleValue ?? 0,now:now)
        DispatchQueue.main.async {
            guard self.active,self.output===output else{return}
            self.lastUpdate=Date()
            if !self.notice.isEmpty {self.notice=""}
            self.pose=observation
            if self.sharing && Date().timeIntervalSince(self.lastSample)>2.5 {
                self.lastSample=Date()
                let token=self.generation
                self.queue.async {
                    let frame=CIImage(cvPixelBuffer:image).transformed(by:CGAffineTransform(scaleX:0.70,y:0.70))
                    let jpeg=self.converter.jpegRepresentation(of:frame,colorSpace:CGColorSpaceCreateDeviceRGB(),options:[kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption:0.56])
                    DispatchQueue.main.async {
                        guard self.active,self.sharing,self.generation==token else{return}
                        self.sharedJPEG=jpeg?.base64EncodedString()
                        self.capturedAt=Date()
                    }
                }
            }
        }
    }
}

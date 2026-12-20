import ScreenCaptureKit
import SwiftUI
import CoreImage
// No persistent screen permission and no stream until a system picker selection.
final class WindowShare:NSObject,ObservableObject,SCContentSharingPickerObserver,SCStreamDelegate,SCStreamOutput {
    @Published var active=false
    @Published var choosing=false
    private var pipe:SCStream?
    private let picker=SCContentSharingPicker.shared
    private let queue=DispatchQueue(label:"jerry.window.sample",qos:.utility)
    private let context=CIContext()
    private var last=Date.distantPast
    weak var studio:Studio?
    func start(_ studio:Studio){
        guard studio.connected,!active,!choosing else{return}
        self.studio=studio
        choosing=true
        var config=SCContentSharingPickerConfiguration()
        config.allowedPickerModes=[.singleWindow,.singleDisplay]
        picker.defaultConfiguration=config
        picker.add(self)
        picker.isActive=true
        picker.present()
    }
    func stop(){
        guard choosing || active || pipe != nil else{return}
        if active {studio?.call?.sceneEvent("screenOff")}
        active=false;choosing=false
        let old=pipe
        pipe=nil
        old?.stopCapture(completionHandler:{_ in})
        picker.remove(self)
        picker.isActive=false
    }
    func contentSharingPicker(_ picker:SCContentSharingPicker,didCancelFor stream:SCStream?){DispatchQueue.main.async {if !self.active {self.stop()}}}
    func contentSharingPickerStartDidFailWithError(_ error:Error){DispatchQueue.main.async {self.stop();self.studio?.warning="לא ניתן לפתוח בורר שיתוף"}}
    func contentSharingPicker(_ picker:SCContentSharingPicker,didUpdateWith filter:SCContentFilter,for stream:SCStream?){
        DispatchQueue.main.async {
            guard self.choosing || self.active,self.studio?.connected==true else{self.stop();return}
            if let stream,stream===self.pipe {stream.updateContentFilter(filter){_ in};return}
            let c=SCStreamConfiguration()
            c.width=800;c.height=500;c.capturesAudio=false;c.showsCursor=false
            c.minimumFrameInterval=CMTime(value:2,timescale:1)
            c.queueDepth=3
            let source=SCStream(filter:filter,configuration:c,delegate:self)
            self.pipe=source
            do {
                try source.addStreamOutput(self,type:.screen,sampleHandlerQueue:self.queue)
                source.startCapture {error in DispatchQueue.main.async {
                    guard self.pipe===source else{return}
                    if error != nil {self.stop();self.studio?.warning="שיתוף המסך לא התחיל";return}
                    self.active=true;self.choosing=false
                }}
            } catch {self.stop()}
        }
    }
    func stream(_ stream:SCStream,didStopWithError error:Error){DispatchQueue.main.async {if self.pipe===stream {self.stop()}}}
    func stream(_ stream:SCStream,didOutputSampleBuffer sampleBuffer:CMSampleBuffer,of type:SCStreamOutputType){
        guard type == .screen,Date().timeIntervalSince(last)>14,let pix=sampleBuffer.imageBuffer else{return}
        let image=CIImage(cvPixelBuffer:pix)
        guard let data=context.jpegRepresentation(of:image,colorSpace:CGColorSpaceCreateDeviceRGB(),options:[kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption:0.48]) else{return}
        DispatchQueue.main.async {
            guard stream===self.pipe,self.active,let studio=self.studio,studio.connected,!studio.micMuted,!studio.attention.blocksSpeech else{return}
            studio.call?.sceneEvent("screen:"+data.base64EncodedString())
            self.queue.async {self.last=Date()}
        }
    }
}

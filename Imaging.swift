import SwiftUI
import Vision
import CoreImage

struct Adjustments: Codable {
    var threshold = 0.5, sharpness = 0.0, saturation = 1.0, ev = 0.0, hue = 0.0
    var kelvin = 6500.0, gamma = 1.0, shadows = 0.0, highlights = 1.0
    var red = 1.0, green = 1.0, blue = 1.0
    var black = 0.0, white = 1.0
    var invert = false, auto = false, median = false, denoise = false
    var adaptive = false, descreen = false
    var dropout = 0
    func apply(_ source:CIImage)->CIImage{
        let extent = source.extent
        var im = source
        func run(_ name:String,_ params:[String:Any] = [:]){
            im = im.applyingFilter(name,parameters:params).cropped(to:extent)
        }
        if auto {
            for filter in im.autoAdjustmentFilters(options:[.redEye:false,.crop:false,.level:false]) {
                filter.setValue(im,forKey:kCIInputImageKey)
                im = filter.outputImage ?? im
            }
        }
        if invert {run("CIColorInvert")}
        if median {run("CIMedianFilter")}
        if denoise {run("CINoiseReduction")}
        if descreen {im=im.clampedToExtent();run("CIGaussianBlur",["inputRadius":1.2])}
        if ev != 0 {run("CIExposureAdjust",["inputEV":ev])}
        if kelvin != 6500 {run("CITemperatureAndTint",["inputTargetNeutral":CIVector(x:kelvin,y:0)])}
        if hue != 0 {run("CIHueAdjust",["inputAngle":hue])}
        if gamma != 1 {run("CIGammaAdjust",["inputPower":gamma])}
        if highlights != 1 || shadows != 0 {run("CIHighlightShadowAdjust",["inputShadowAmount":shadows,"inputHighlightAmount":highlights])}
        if red != 1 || green != 1 || blue != 1 || dropout != 0 || black != 0 || white != 1 {
            let gain = 1/max(0.01,white-black), bias = -black*gain
            let channels = [CIVector(x:red*gain,y:0,z:0,w:0),CIVector(x:0,y:green*gain,z:0,w:0),CIVector(x:0,y:0,z:blue*gain,w:0)]
            func vector(_ i:Int)->CIVector{channels[dropout==0 ? i : dropout-1]}
            run("CIColorMatrix",["inputRVector":vector(0),"inputGVector":vector(1),"inputBVector":vector(2),"inputBiasVector":CIVector(x:bias,y:bias,z:bias,w:0)])
        }
        if sharpness>0 {run("CISharpenLuminance",["inputSharpness":sharpness])}
        if adaptive {
            let local=im.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":max(8,extent.width/60)]).cropped(to:extent)
            let before=im
            im=local
            run("CIDivideBlendMode",["inputBackgroundImage":before])
        }
        return im
    }
}

extension Page {
    func metrics() throws -> (blank:Bool,colour:Bool,signature:Data) {
        let im=try render(true)
        let c=try canvas(100,100)
        c.draw(im,in:CGRect(x:0,y:0,width:100,height:100))
        let bytes=c.data!.assumingMemoryBound(to:UInt8.self)
        var ink=0,coloured=0
        var signature=Data()
        for i in 0..<10000 {
            let k=(i/100)*c.bytesPerRow+(i%100)*4
            let a=Int(bytes[k]),b=Int(bytes[k+1]),d=Int(bytes[k+2])
            if min(a,b,d)<234{ink+=1}
            if max(a,b,d)-min(a,b,d)>22{coloured+=1}
            signature.append(UInt8((a+b+d)/24))
        }
        return (ink<4,coloured>12,signature)
    }
    func rectangles() throws -> [Page] {
        let r=VNDetectRectanglesRequest()
        r.maximumObservations=16;r.minimumConfidence=0.6;r.minimumSize=0.09;r.minimumAspectRatio=0.15
        try VNImageRequestHandler(cgImage:try render(true)).perform([r])
        return (r.results ?? []).sorted{$0.boundingBox.width*$0.boundingBox.height > $1.boundingBox.width*$1.boundingBox.height}.map{
            let box=$0.boundingBox
            var p=self
            p.crop=CGRect(x:crop.minX+box.minX*crop.width,y:crop.minY+(1-box.maxY)*crop.height,width:box.width*crop.width,height:box.height*crop.height)
            return p
        }
    }
}

extension Studio {
    func process(_ transform:@escaping ([Page],Int)throws->([Page],String)){
        guard busy.isEmpty,pages.indices.contains(index) else{return}
        busy="Processing…"
        DispatchQueue.global(qos:.utility).async { [pages,index] in
            do {
                let (output,message)=try transform(pages,index)
                DispatchQueue.main.async {
                    self.busy=""
                    if !output.isEmpty {self.edit(output,focus:index)}
                    self.note=message
                }
            }catch{DispatchQueue.main.async{self.busy="";self.note=error.localizedDescription}}
        }
    }
    func detect(_ multiple:Bool){
        process{pages,i in
            var result=pages
            let regions=try pages[i].rectangles()
            guard !regions.isEmpty else{throw Problem("No clear rectangle found. Try cropping manually.")}
            result.replaceSubrange(i...i,with:multiple ? regions : [regions[0]])
            return (result,"Review detected regions before saving. Undo via Pages.")
        }
    }
    func audit(_ remove:Bool){
        process{pages,_ in
            var blanks=[Int](),dupes=[Int](),seen=Set<Data>(),kept=[Page]()
            for (i,page) in pages.enumerated(){
                let m=try autoreleasepool{try page.metrics()}
                if m.blank {blanks.append(i+1)}else {kept.append(page)}
                if !seen.insert(m.signature).inserted{dupes.append(i+1)}
            }
            return (remove && !blanks.isEmpty ? kept : [],"Likely blank pages \(blanks). Possible duplicates \(dupes). \(remove && !kept.isEmpty ? "Review before saving. Undo via Pages." : "")")
        }
    }
}

struct Adjust:View {
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @State var original=false
    @State var values:Adjustments
    func row(_ name:String,_ v:Binding<Double>,_ range:ClosedRange<Double>)->some View{
        HStack{Text(name).frame(width:100,alignment:.leading);Slider(value:v,in:range);Text(String(format:"%.2f",v.wrappedValue)).monospacedDigit().frame(width:72)}
    }
    var body:some View {
        HStack{
            VStack{
                if let image=try? sample.render(true){
                    Image(decorative:image,scale:1).resizable().scaledToFit()
                }
                Toggle("Show original",isOn:$original)
            }.frame(width:370)
            VStack{
                ScrollView{
                    VStack(alignment:.leading){
                        Group{
                            Toggle("Automatic colour, brightness and contrast",isOn:$values.auto)
                            Toggle("Reduce noise",isOn:$values.denoise)
                            Toggle("Median speckle filter",isOn:$values.median)
                            Toggle("Soften printed dot patterns",isOn:$values.descreen)
                            Toggle("Normalise uneven background",isOn:$values.adaptive)
                            Toggle("Invert negative",isOn:$values.invert)
                            Picker("Drop colour",selection:$values.dropout){Text("None").tag(0);Text("Red").tag(1);Text("Green").tag(2);Text("Blue").tag(3)}
                            row("B&W cutoff",$values.threshold,0.05...0.99)
                            row("Sharpness",$values.sharpness,0...2)
                        }
                        Group{
                            row("Black point",$values.black,0...0.45)
                            row("White point",$values.white,0.55...1)
                            row("Saturation",$values.saturation,0...2)
                            row("Exposure",$values.ev,-3...3)
                            row("Gamma",$values.gamma,0.2...3)
                            row("Highlights",$values.highlights,0...1)
                            row("Shadows",$values.shadows,0...1)
                            row("White balance",$values.kelvin,2500...10500)
                            row("Hue",$values.hue,-3.14...3.14)
                        }
                        row("Red",$values.red,0...2)
                        row("Green",$values.green,0...2)
                        row("Blue",$values.blue,0...2)
                    }.padding(8)
                }
                HStack{
                    Button("Cancel"){dismiss()}
                    Button("Reset"){values=Adjustments()}
                    Button("Apply to all"){
                        let p=sampleWithEdits
                        s.edit(s.pages.map{var x=$0;x.fx=values;x.mode=p.mode;x.light=p.light;x.contrast=p.contrast;return x},focus:s.index)
                        dismiss()
                    }
                    Button("Apply"){s.pages[s.index].fx=values;dismiss()}.keyboardShortcut(.defaultAction)
                }
            }.frame(width:390)
        }.padding().frame(height:570)
    }
    var sampleWithEdits:Page{var p=s.pages[s.index];p.fx=values;return p}
    var sample:Page{original ? Page(url:sampleWithEdits.url,dpi:sampleWithEdits.dpi,mode:0) : sampleWithEdits}
}

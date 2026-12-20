import SwiftUI
import PDFKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

let context = CIContext(options:[.cacheIntermediates:false])
let rgb = CGColorSpaceCreateDeviceRGB()
let sizes = ["A4","A5","Letter","6 × 4 photo","Full glass","A6","B5","5 × 7 photo","ID-1","Passport","90 × 55 card"]
let dims = [[210,297],[148,210],[216,279],[102,152],[216,297],[105,148],[176,250],[127,178],[86,54],[125,88],[90,55]]
let modes = ["Colour","Greyscale","Black & white"]
let formats = ["PDF","JPEG","PNG","TIFF","HEIC","BMP","Multipage TIFF"]
struct Problem: LocalizedError {
 let message:String
 var errorDescription:String? { message }
 init(_ s:String){message=s}
}
struct Page: Codable {
 let url:URL
 let dpi:Int
 var mode:Int
 var turns:Int = 0
 var crop = CGRect(x:0,y:0,width:1,height:1)
 var light = 0.0
 var contrast = 1.0
 var fx=Adjustments()
 var angle = 0.0
 func render(_ small:Bool = false) throws -> CGImage {
 guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
 let raw = small ? CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1000] as [CFString:Any] as CFDictionary) : CGImageSourceCreateImageAtIndex(src,0,nil) else { throw Problem("Couldn’t read the scanned page.") }
 var im = CIImage(cgImage:raw).oriented([.up,.right,.down,.left][turns])
 im = im.transformed(by:CGAffineTransform(translationX:-im.extent.minX,y:-im.extent.minY))
 let e = im.extent
 if angle != 0 {
 let t = CGAffineTransform(translationX:e.midX,y:e.midY).rotated(by:angle * .pi/180).translatedBy(x:-e.midX,y:-e.midY)
 im = im.transformed(by:t).composited(over:CIImage(color:.white)).cropped(to:e)
 }
 im = im.cropped(to:CGRect(x:crop.minX*e.width,y:(1-crop.maxY)*e.height,width:crop.width*e.width,height:crop.height*e.height).integral.intersection(e))
 im = fx.apply(im)
 im = im.applyingFilter("CIColorControls",parameters:["inputSaturation":mode == 0 ? fx.saturation : 0.0,"inputBrightness":light,"inputContrast":contrast])
 if mode == 2 { im = im.applyingFilter("CIColorThreshold",parameters:["inputThreshold":fx.threshold]) }
 guard let out = context.createCGImage(im,from:im.extent) else {throw Problem("Couldn’t render the page.")}
 return out
 }
}
func export(_ pages:[Page], _ dir:URL, _ name:String, _ format:Int, _ ocr:Bool, _ separate:Bool, _ quality:Double,_ options:OutputOptions=OutputOptions(),_ control:WorkControl?=nil) throws -> [URL] {
 guard !pages.isEmpty,formats.indices.contains(format),(0...12000).contains(options.width),(0...2400).contains(options.dpi) else{throw Problem("Check output size, dpi and page selection.")}
 guard format==0 || options.password.isEmpty else{throw Problem("Clear the PDF password before saving unprotected images.")}
 let dir=options.dated ? dir.appendingPathComponent(String(stamp().dropFirst(5).prefix(10))) : dir
 if options.dated {try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)}

 var staged=try StagedFiles(dir)
 defer{staged.clean()}
 let chunk = (format==0 && !separate || format==6) ? (options.chunk>0 ? options.chunk : pages.count) : 1
 let groups = stride(from:0,to:pages.count,by:chunk).map{Array(pages[$0..<min($0+chunk,pages.count)])}
 for (i,group) in groups.enumerated() {
 try control?.check()
 let base = name + (groups.count > 1 ? String(format:" - %03d",i+1) : "")
 let data = NSMutableData()
 if format == 0 {
 guard let sink = CGDataConsumer(data:data), let pdf = CGContext(consumer:sink,mediaBox:nil,nil) else {throw Problem("PDF creation failed.")}
 for (index,p) in group.enumerated() {
 try autoreleasepool {
 try control?.check()
 let im = try options.scaled(p.render())
 let dpi=options.dpi>0 ? options.dpi:p.dpi
 var r = CGRect(x:0,y:0,width:Double(im.width)*72/Double(dpi),height:Double(im.height)*72/Double(dpi))
 pdf.beginPage(mediaBox:&r)
 let jpg = NSMutableData()
 if !options.lossless,let enc = CGImageDestinationCreateWithData(jpg,UTType.jpeg.identifier as CFString,1,nil) {
 CGImageDestinationAddImage(enc,im,[kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
 if CGImageDestinationFinalize(enc),let provider=CGDataProvider(data:jpg),let compressed=CGImage(jpegDataProviderSource:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent){pdf.draw(compressed,in:r)} else {pdf.draw(im,in:r)}
 } else {pdf.draw(im,in:r)}
 if ocr {
 let req = VNRecognizeTextRequest()
 req.recognitionLevel = .accurate
 req.automaticallyDetectsLanguage=UserDefaults.standard.object(forKey:"autoLanguage") as? Bool ?? true
 let langs=(UserDefaults.standard.string(forKey:"languages") ?? "").split(separator:",").map(String.init)
 if !langs.isEmpty {req.recognitionLanguages=langs}
 try VNImageRequestHandler(cgImage:im).perform([req])
 for item in req.results ?? [] {
 guard let str = item.topCandidates(1).first?.string else {continue}
 let box = VNImageRectForNormalizedRect(item.boundingBox,im.width,im.height)
 let scale = 72/Double(dpi)
 let font = CTFontCreateWithName("Helvetica" as CFString,box.height*scale*0.85,nil)
 let line = CTLineCreateWithAttributedString(NSAttributedString(string:str,attributes:[.font:font]))
 let width = CTLineGetTypographicBounds(line,nil,nil,nil)
 pdf.saveGState()
 pdf.setTextDrawingMode(.invisible)
 pdf.textMatrix = CGAffineTransform(scaleX:box.width*scale/max(1,width),y:1)
 pdf.textPosition = CGPoint(x:box.minX*scale,y:box.minY*scale)
 CTLineDraw(line,pdf)
 pdf.restoreGState()
 }
 }
 options.mark(pdf,r,index+1)
 pdf.endPage()
 }
 }
 pdf.closePDF()
 } else {
 let type:[UTType]=[.pdf,.jpeg,.png,.tiff,.heic,.bmp,.tiff]
 guard let enc=CGImageDestinationCreateWithData(data,type[format].identifier as CFString,group.count,nil) else{throw Problem("Format unavailable on this Mac")}
 for p in group {
 try autoreleasepool {
 try control?.check()
 let dpi=options.dpi>0 ? options.dpi:p.dpi
 let props:[CFString:Any]=[kCGImagePropertyDPIWidth:dpi,kCGImagePropertyDPIHeight:dpi,kCGImageDestinationLossyCompressionQuality:quality]
 CGImageDestinationAddImage(enc,try options.scaled(p.render()),props as CFDictionary)
 }
 }
 guard CGImageDestinationFinalize(enc),let check=CGImageSourceCreateWithData(data,nil),CGImageSourceGetCount(check)==group.count else{throw Problem("Image verification failed.")}
 }
 let bytes=format==0 ? try options.finalPDF(data as Data,count:group.count) : data as Data
 try staged.add(bytes,base,["pdf","jpg","png","tiff","heic","bmp","tiff"][format],options.sequence)
 }
 try control?.check()
 return try staged.publish()
}
func stamp() -> String {
 let f = DateFormatter();f.dateFormat="yyyy-MM-dd HH.mm.ss";return "Scan "+f.string(from:Date())
}
class Studio:NSObject,ObservableObject,NSApplicationDelegate,NSWindowDelegate {
 @Published var tabs=[Parked]()
 var restoring = false
 @Published var selection = Set<Int>()
 @Published var past = [Session]()
 @Published var future = [Session]()
 @Published var pages = [Page]() {
   willSet {
     if !restoring {
       past.append(snapshot)
       if past.count>50 {past.removeFirst()}
       future.removeAll()
     }
   }
   didSet {selection=[];if !restoring {dirty=true}}
 }
 @Published var index = 0 {didSet{if selection.count<=1{selection=[]}}}
 @Published var busy = ""
 @Published var note = "Place page 1 face down on the glass."
 @Published var name = stamp() {didSet{checkpoint()}}
 @Published var folder = UserDefaults.standard.url(forKey:"lastFolder") ?? FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0] { didSet {if !restoring {UserDefaults.standard.set(folder,forKey:"lastFolder")}} }
 @Published var dirty = false {didSet{checkpoint()}}
 @Published var target = 1 {didSet{checkpoint()}}
 @Published var timer:Timer?
 @Published var paused=false
 @Published var split=false
 @Published var custom=false
 @Published var landscape=false
 @Published var between=0
 @Published var delay=10
 @Published var autoSave=false
 @Published var sound=false
 @Published var mmWidth=210
 @Published var mmHeight=297
 var remaining=0
 @Published var work:WorkControl?
 @Published var output=OutputOptions()
 let library=Library()
 var share:NSSharingServicePicker?
 let devices=Discovery()
 @Published var timeout=180
 @Published var retry=true
 @Published var proofPage:Page?
 var pendingRegions=[Region]()
 var finalDPI=300, finalSize=0, finalMode=0
 var child:Process?
 var window:NSWindow!
 var temp = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("ParrisScan/Current")
 func applicationDidFinishLaunching(_ n:Notification){
 recover()
 devices.refresh()
 window = NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:690),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
 // Studio owns this window until application termination, not AppKit close.
 window.isReleasedWhenClosed=false
 window.delegate=self
 window.title="ParrisScan"
 window.contentView=NSHostingView(rootView:Screen(s:self))
 window.contentMinSize=NSSize(width:1090,height:640)
 window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
 func windowShouldClose(_ sender:NSWindow)->Bool{canClear()}
 func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{ window?.isVisible == true && !canClear() ? .terminateCancel : .terminateNow }
 func applicationWillTerminate(_ notification:Notification){try? FileManager.default.removeItem(at:temp)}
 func canClear(activeOnly:Bool=false)->Bool{
 if !busy.isEmpty {NSSound.beep();return false}
 if !(activeOnly ? dirty:hasUnsaved){return true}
 let a=NSAlert();a.messageText=activeOnly ? "Discard this document?" : "Discard unsaved changes across all tabs?";a.addButton(withTitle:"Keep editing");a.addButton(withTitle:"Discard")
 return a.runModal() == .alertSecondButtonReturn
 }
 func scan(_ dpi:Int,_ size:Int,_ mode:Int,_ replace:Bool=false,proof:Bool=false){
 let regions=pendingRegions
 pendingRegions=[]
 guard busy.isEmpty else{return}
 if let space=try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity,space<200_000_000 {note="Free at least 200 MB before scanning.";return}
 guard let device=devices.selected else{note="Select an available scanner. Open scanner details for troubleshooting.";return}
 let proc=Process(), id=UUID().uuidString, log=Pipe()
 proc.executableURL=Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("Capture")
 proc.arguments=[temp.path,String(dpi),String(custom ? mmWidth:dims[size][0]),String(custom ? mmHeight:dims[size][1]),id,device.id,String(timeout),retry ? "1":"0"]
 proc.standardError=log
 let progress=Pipe()
 proc.standardOutput=progress
 progress.fileHandleForReading.readabilityHandler={handle in
 let data=handle.availableData
 guard !data.isEmpty else{handle.readabilityHandler=nil;return}
 let message=String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
 DispatchQueue.main.async{if self.child===proc{self.busy=message}}
 }
 busy="Scanning page \(replace ? index+1 : pages.count+1)…"
 child=proc
 proc.terminationHandler={ p in
 progress.fileHandleForReading.readabilityHandler=nil
 let msg=String(decoding:log.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
 DispatchQueue.main.async {
 self.busy="";self.child=nil
 guard p.terminationReason == .exit else {self.note="Scan cancelled.";return}
 guard p.terminationStatus==0,let url=(try? FileManager.default.contentsOfDirectory(at:self.temp,includingPropertiesForKeys:nil))?.first(where:{$0.deletingPathExtension().lastPathComponent==id}) else { self.note=msg.contains("4294967249") ? "Scanner busy. Close other scan apps or restart the Canon." : String(msg.split(separator:"\n").last ?? "Scan failed. Check the USB connection.");return }
 var page=Page(url:url,dpi:dpi,mode:mode)
 if proof {self.proofPage=page;self.note="Select regions before final scan.";return}
 if !regions.isEmpty{
    let additions=regions.map{$0.apply(page)}
    self.edit(self.pages+additions,focus:self.pages.count)
    self.note="Review the selected regions before saving."
    return
 }
 if self.landscape {page.turns=1}
 if replace { self.pages[self.index]=page } else {self.pages.append(page); self.index=self.pages.count-1}
 self.dirty=true
 self.note=self.target>0 && self.pages.count>=self.target ? "All pages scanned. Review and save." : "Change the sheet and scan page \(self.pages.count+1), or save now."
 if !replace {self.afterScan(dpi,size,mode)}
 }
 }
 do{try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true,attributes:[.posixPermissions:448]);try proc.run()}catch{busy="";child=nil;note=error.localizedDescription}
 }
 func save(_ format:Int,_ ocr:Bool,_ split:Bool,_ quality:Double,only:[Int]?=nil){
 let output=only?.map{pages[$0]} ?? pages
 let outputSettings=self.output
 guard busy.isEmpty else{return}
 let timestamp=stamp()
 let base=name.replacingOccurrences(of:"{date}",with:String(timestamp.dropFirst(5).prefix(10))).replacingOccurrences(of:"{time}",with:String(timestamp.suffix(8))).replacingOccurrences(of:"{pages}",with:String(output.count)).trimmingCharacters(in:.whitespacesAndNewlines)
 guard !base.isEmpty && !base.hasPrefix(".") && !base.contains("/") && !base.contains(":") else {note="Choose a valid filename.";return}
 let control=WorkControl();work=control
 busy=ocr && format==0 ? "Recognising text and saving…" : "Saving…"
 DispatchQueue.global(qos:.userInitiated).async { [folder] in
 do{
 let urls=try export(output,folder,base,format,ocr,split,quality,outputSettings,control)
 DispatchQueue.main.async {self.busy="";self.work=nil;if only==nil {self.dirty=false};self.note="Saved to \(folder.lastPathComponent). Start a new document or save another copy.";self.completed(urls)}
 }catch{DispatchQueue.main.async{self.busy="";self.work=nil;self.note=error.localizedDescription}}
 }
 }
}
struct Screen:View {
 @ObservedObject var s:Studio
 @AppStorage("dpi") var dpi=300
 @AppStorage("size") var size=0
 @AppStorage("mode") var mode=0
 @AppStorage("format") var format=0
 @AppStorage("ocr") var ocr=true
 @AppStorage("quality") var quality=0.88
 @AppStorage("profiles") var profiles=Data()
 @State var batching=false
 @State var selection=CGRect.zero
 @State var showLibrary=false
 @State var optionsOpen=false
 @State var reading=false
 @State var markOpen=false
 @State var regionsOpen=false
 @State var inspect=false
 @State var sidebar=true
 @State var adjusting=false
 @State var deleting=false
 var full:Bool {s.target>0 && s.pages.count>=s.target}
 func pick(_ label:String,_ value:Binding<Int>,_ names:[String])->some View{
 Picker(label,selection:value){ForEach(names.indices,id:\.self){i in Text(names[i]).tag(i)}}
 }
 var setup:some View {
 VStack(alignment:.leading,spacing:11){
 Group {
 HStack{profilesMenu;Button("Batch & area…"){batching=true}.sheet(isPresented:$batching){BatchSettings(s:s)}}
 ScannerBar(devices:s.devices,s:s)
 HStack {
 Button("Document"){mode=0;size=0;dpi=300;format=0;ocr=true}
 Button("Text"){mode=2;size=0;dpi=300;format=0;ocr=true}
 Button("Photo"){mode=0;size=3;dpi=600;format=1}
 }
 pick("Scan as",$mode,modes)
 pick("Paper",$size,sizes).disabled(s.custom)
 Picker("Resolution",selection:$dpi){ForEach(Set([150,200,300,400,600,dpi]).sorted(),id:\.self){Text("\($0) dpi").tag($0)}}
 HStack{
 Text("Pages")
 Spacer()
 if s.target>0 {
 TextField("",value:Binding(get:{s.target},set:{s.target=min(999,max(1,$0))}),formatter:NumberFormatter()).frame(width:48)
 Stepper("",value:$s.target,in:1...999).labelsHidden()
 }
 Toggle("Until done",isOn:Binding(get:{s.target==0},set:{s.target=$0 ? 0:max(1,s.pages.count)}))
 }
 HStack{
 Button("Preview"){s.finalDPI=dpi;s.finalSize=size;s.finalMode=mode;s.scan(100,size,0,proof:true)}
 .sheet(isPresented:Binding(get:{s.proofPage != nil},set:{if !$0{s.proofPage=nil}})){if let page=s.proofPage{RegionPanel(s:s,page:page,proof:true)}}
 Button{ if full{s.target=s.pages.count+1};s.scan(dpi,size,mode) } label:{
 Label(full ? "Add another page" : "Scan page \(s.pages.count+1)",systemImage:"scanner").frame(maxWidth:.infinity)
 }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut("r",modifiers:.command)
 }
 Divider()
 }
 Group {
 HStack{Button("Estimate size"){s.estimate()}.disabled(s.pages.isEmpty);Spacer();Button("Output…"){optionsOpen=true}.sheet(isPresented:$optionsOpen){OutputSheet(s:s)}}
 TextField("Filename",text:$s.name)
 pick("Format",$format,formats)
 if format==0{
 Toggle("Searchable PDF (on-device OCR)",isOn:$ocr)
 Toggle("Separate PDF for each page",isOn:$s.split)
 }else{Text("One image per page").foregroundColor(.secondary)}
 if format<2{HStack{Text("Quality");Slider(value:$quality,in:0.5...1);Text("\(Int(quality*100))%")}}
 HStack{Text(s.folder.lastPathComponent).lineLimit(1);Spacer();FolderMenu(s:s)}
 Spacer(minLength:0)
 Button{ s.save(format,ocr,s.split,quality) }label:{Label("Save \(s.pages.count) page"+(s.pages.count==1 ? "" : "s"),systemImage:"square.and.arrow.down").frame(maxWidth:.infinity)}
 .controlSize(.large).disabled(s.pages.isEmpty).keyboardShortcut("s")
 }
 }.padding(18).frame(width:327)
 }
 func change(_ f:(inout Page)->Void){guard s.pages.indices.contains(s.index) else{return};f(&s.pages[s.index]);s.dirty=true}
 func move(_ offset:Int){s.pages.swapAt(s.index,s.index+offset);s.index+=offset;s.dirty=true}
 func slider(_ label:String,_ key:WritableKeyPath<Page,Double>,_ range:ClosedRange<Double>)->some View{
 HStack{Text(label);Slider(value:Binding(get:{s.pages.indices.contains(s.index) ? s.pages[s.index][keyPath:key] : 0},set:{v in change{$0[keyPath:key]=v}}),in:range)}
 }
 func preview(_ page:Page)->some View{
 GeometryReader{geo in
 if let im=try? page.render(true){
 let scale=min(geo.size.width/CGFloat(im.width),geo.size.height/CGFloat(im.height))
 let w=CGFloat(im.width)*scale,h=CGFloat(im.height)*scale
 Image(decorative:im,scale:1).resizable().frame(width:w,height:h).shadow(radius:3)
 .overlay(alignment:.topLeading){Rectangle().stroke(Color.accentColor,lineWidth:2).frame(width:selection.width,height:selection.height).offset(x:selection.minX,y:selection.minY)}
 .gesture(DragGesture().onChanged{v in
 selection=CGRect(x:v.startLocation.x,y:v.startLocation.y,width:v.translation.width,height:v.translation.height).standardized.intersection(CGRect(x:0,y:0,width:w,height:h))
 }.onEnded{_ in
 defer{selection = .zero}
 guard selection.width>12 && selection.height>12 else{return}
 let c=page.crop
 let x=c.minX+c.width*selection.minX/w,y=c.minY+c.height*selection.minY/h
 change{$0.crop=CGRect(x:x,y:y,width:c.width*selection.width/w,height:c.height*selection.height/h)}
 }).position(x:geo.size.width/2,y:geo.size.height/2)
 }else{Text("Preview unavailable. Rescan this page.")}
 }
 }
 var review:some View{
 VStack(spacing:13){
 HStack{
 Button("Previous"){s.index-=1}.disabled(s.index==0)
 Text("Page \(s.index+1) of \(s.pages.count)").bold()
 Button("Next"){s.index+=1}.disabled(s.index+1>=s.pages.count)
 Spacer()
 Button("Move earlier"){move(-1)}.disabled(s.index==0)
 Button("Move later"){move(1)}.disabled(s.index+1>=s.pages.count)
 }
 HStack{
 Button("Adjust…"){adjusting=true}.sheet(isPresented:$adjusting){Adjust(s:s,values:s.pages[s.index].fx)}
 Button("Zoom"){inspect=true}.sheet(isPresented:$inspect){Inspect(page:s.pages[s.index],compare:s.chosen.first(where:{$0 != s.index}).map{s.pages[$0]})}
 Menu("Enhance"){
 Group {
 Button("Mark up…"){markOpen=true}
 Button("Exact regions…"){regionsOpen=true}
 Button("Deskew edges"){s.correctGeometry(false)}
 Button("Correct perspective"){s.correctGeometry(true)}
 Button("Auto crop"){s.detect(false)}
 }
 Button("Separate rectangular originals"){s.detect(true)}
 Button("Detect blanks and duplicates"){s.audit(false)}
 Button("Remove likely blanks"){s.audit(true)}
 Button("Auto colour or grey"){s.process{pages,i in var p=pages; p[i].mode=0;let m=try p[i].metrics();p[i].mode=m.colour ? 0 : 1;return (p,m.colour ? "Colour detected":"Greyscale detected")}}
 Button("Clean text"){change{$0.fx.adaptive=true;$0.fx.threshold=0.88;$0.fx.sharpness=0.5;$0.mode=2}}
 Button("Lighten paper"){change{$0.fx.white=0.78;$0.fx.black=0.1}}
 Button("Restore colour"){change{$0.mode=0;$0.fx.auto=true;$0.fx.saturation=1.18;$0.fx.denoise=true}}
 }
 Button("Read text…"){reading=true}.sheet(isPresented:$reading){TextReview(s:s)}
 Button("Copy image"){if let im=try? s.pages[s.index].render(){NSPasteboard.general.clearContents();NSPasteboard.general.writeObjects([NSImage(cgImage:im,size:.zero)])}}
 }
 preview(s.pages[s.index]).sheet(isPresented:$regionsOpen){RegionPanel(s:s,page:s.pages[s.index],proof:false)}
 .sheet(isPresented:$markOpen){Markup(s:s)}
 Text("Drag on the preview to crop. Reset restores the whole page.").font(.callout).foregroundColor(.secondary)
 HStack{
 pick("",Binding(get:{s.pages.indices.contains(s.index) ? s.pages[s.index].mode : 0},set:{v in change{$0.mode=v}}),modes).labelsHidden().frame(width:135)
 Button("Rotate"){change{$0.turns=($0.turns+1)%4;$0.crop=CGRect(x:0,y:0,width:1,height:1)}}
 Button("Reset"){change{$0=Page(url:$0.url,dpi:$0.dpi,mode:0)}}
 Button("Rescan"){s.scan(dpi,size,mode,true)}
 Button("Delete"){deleting=true}.alert("Delete this page?",isPresented:$deleting){Button("Delete",role:.destructive){s.pages.remove(at:s.index);s.index=max(0,min(s.index,s.pages.count-1));s.dirty = true;s.note="Page removed."};Button("Cancel",role:.cancel){}}
 }
 HStack{slider("Brightness",\.light,-0.4...0.4);slider("Contrast",\.contrast,0.5...2);slider("Tilt",\.angle,-6...6)}
 }
 }
 var body:some View {
 VStack(spacing:0){
 TabsBar(s:s).disabled(!s.busy.isEmpty)
 Divider()
 HStack(spacing:0){
 setup
 Divider()
 if sidebar{Pages(s:s)}
 Divider()
 VStack{
 HStack{Button{sidebar.toggle()}label:{Image(systemName:"sidebar.left")}.help("Show or hide pages");Button("History"){showLibrary=true}.sheet(isPresented:$showLibrary){LibraryView(s:s,library:s.library)};Spacer();Button("New document"){s.newTab()}}
 Divider()
 if s.pages.indices.contains(s.index){review}else{
 Spacer()
 Image(systemName:"doc.viewfinder").font(.system(size:60)).foregroundColor(.accentColor)
 Text("Ready for the first page").font(.title2.bold())
 Text("Choose your settings, then click Scan page 1.").foregroundColor(.secondary)
 Spacer()
 }
 }.padding(20).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color.primary.opacity(0.04))
 }.disabled(!s.busy.isEmpty)
 .dropDestination(for:URL.self){urls,_ in
     guard !urls.isEmpty,s.busy.isEmpty else{return false}
     s.loadFiles(urls);return true
 }
 Divider()
 HStack{
 if !s.busy.isEmpty{ProgressView().controlSize(.small);Text(s.busy);Spacer();if let job=s.work{WorkButtons(job:job)};if s.timer != nil {Button(s.paused ? "Resume":"Pause"){s.paused.toggle()};Button("Stop"){s.stopTimer()}};if s.child != nil{Button("Cancel scan"){s.child?.terminate()}}}
 else{Text(s.note).lineLimit(2);Spacer();Text("\(s.pages.count) / "+(s.target==0 ? "∞" : "\(s.target)")).monospacedDigit()}
 }.padding(.horizontal,18).frame(height:46)
 }.frame(minWidth:1090,minHeight:640)
 }
}
commandLine()
let app=NSApplication.shared
if CommandLine.arguments.contains("--verify"){
 do {try verify()} catch {print(error);exit(1)}
 exit(0)
}
let studio=Studio()
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--hardware-test",!CommandLine.arguments[2].isEmpty {hardwareTest(studio,CommandLine.arguments[2]);exit(1)}
app.setActivationPolicy(.regular)
app.delegate=studio
let menu=NSMenu()
for (name,items) in [("Scan",[("Quit ParrisScan","terminate:","q")]),("Edit",[("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")])] {
 let sub=NSMenu(title:name)
 for item in items {sub.addItem(withTitle:item.0,action:NSSelectorFromString(item.1),keyEquivalent:item.2)}
 menu.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu=sub
}
app.mainMenu=menu
app.run()

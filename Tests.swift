import SwiftUI
import AppKit
import PDFKit

func verify() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let c=try canvas(800,600)
    c.setFillColor(gray:0,alpha:1); c.fill(CGRect(x:10,y:10,width:120,height:60))
    let p=try storeImage(c.makeImage()!,dpi:150,in:root)
    var b=p;b.turns=1;b.mode=2
    let pdf=try export([p,b],root,"Example",0,true,false,0.9)[0]
    precondition(PDFDocument(url:pdf)?.pageCount==2)
    for i in 1...3{let images=try export([p,b],root,"Example",i,false,false,0.9);precondition(images.count==2)}
    let pages=try readPages([pdf,pdf,p.url],into:root)
    precondition(pages.count==5)
    let st=Studio();st.temp=root
    st.edit([p,b,p,b]);st.duplex(reverse:true)
    precondition(st.pages.map{$0.turns} == [0,1,1,0])
    st.splitSpread()
    precondition(st.pages.count==5 && st.pages[1].crop.minX==0.5)
    st.history(false);precondition(st.pages.count==4)
    st.history(true);precondition(st.pages.count==5)
    st.edit([]);st.history(false);precondition(st.pages.count==5)
    st.selection=[1,3];st.selected{$0.mode=1}
    let recovered=try Session.load(root)
    precondition(recovered.pages.count==5 && recovered.pages[3].mode==1)
    var fx=p;fx.fx.auto=true;fx.fx.adaptive=true;fx.fx.median=true;fx.fx.denoise=true;fx.fx.sharpness=1;fx.fx.invert=true;fx.fx.gamma=1.2;fx.fx.hue=0.5;fx.fx.kelvin=5000;fx.fx.shadows=0.2;fx.fx.red=1.2;fx.fx.descreen=true;fx.fx.dropout=2;_ = try fx.render()
    let m=try p.metrics();precondition(!m.blank && !m.colour)
    let blank=try storeImage(try canvas(200,200).makeImage()!,dpi:150,in:root);let white=try blank.metrics();precondition(white.blank)
    let sample="Tax invoice #875\nInvoice date 12/03/2025\nDue date 12/04/2025\nTotal $345.60 incl GST\nABN 12 345 678 901\nhello@example.com"
    let fields=Fields(text:sample)
    precondition(fields.kind=="Invoice" && fields.csv.contains("345.60") && fields.suggested.contains("875"))
    for ext in ["docx","txt","rtf","csv","html","md"] {
        let bytes=try encodedText(sample,ext)
        precondition(!bytes.isEmpty)
    }
    _ = try Recognition.perform(p,languages:["en-US"],automatic:true)
    let presets=try JSONDecoder().decode([Profile].self,from:JSONEncoder().encode(Profile.builtins));precondition(presets.allSatisfy{$0.valid})
    st.target=12;st.between=2;st.afterScan(150,0,0);precondition(st.timer != nil);st.stopTimer();st.target=st.pages.count;st.afterScan(150,0,0);precondition(st.timer==nil)
    var opts=OutputOptions()
    opts.password="synthetic";opts.title="Document";opts.number=true;opts.header="Example";opts.bookmarks=true;opts.lossless=true
    let locked=try export([p,b],root,"Protected",0,false,false,0.9,opts)[0]
    let check=PDFDocument(url:locked)!
    precondition(check.isLocked && check.unlock(withPassword:opts.password) && check.pageCount==2)
    opts.password="";opts.width=400;opts.dpi=200
    for fmt in 4...6{
        let files=try export([p,b],root,"Photos",fmt,false,false,0.9,opts)
        precondition(files.count==(fmt==6 ? 1:2))
    }
    opts.chunk=1;opts.sequence=true
    let split=try export([p,b],root,"Split",0,false,false,0.9,opts)
    precondition(split.count==2)
    let discovery=Discovery();let previous=discovery.selection;discovery.selection="test";discovery.update([DeviceInfo(id:"test",name:"Example",transport:"USB",driver:"",capabilities:"")]);precondition(discovery.selected?.name=="Example");discovery.update([]);precondition(discovery.selected==nil);discovery.selection=previous
    let library=Library(root:root);library.items=[Record(pdf),Record(pdf)]
    precondition(library.filtered("",3).count==2)
    library.items[0].tags="important";library.items[1].deleted=true;library.commit()
    let restored=Library(root:root)
    precondition(restored.filtered("important",0)==[0] && restored.filtered("",4)==[1])
    let card=try layout([p,b],as:.card,in:root)
    let composite=try card.render()
    precondition(composite.width==2480 && composite.height==3508)
    let job=Job(sources:[p.url.path,blank.url.path,b.url.path],output:root.path,name:"Programmatic",formats:["pdf","jpeg"],ocr:false,split:"blank",originals:true)
    let files=try job.execute()
    precondition(files.count==6)
    let region=Region(CGRect(x:0.25,y:0.1,width:0.5,height:0.5))
    let part=try region.apply(p).render()
    precondition(part.width==400 && part.height==300)
    let marks=Mark.Tool.allCases.map{Mark(tool:$0,points:[CGPoint(x:0.25,y:0.25),CGPoint(x:0.5,y:0.5)],text:"Proof",width:2)}
    let markedImage=try marked(p.render(),marks)
    precondition(markedImage.width==800)
    st.selection=[1,3];st.splitSelected()
    precondition(st.tabs.count==2 && st.pages.count==1)
    let desk=try Session.desk(root)
    precondition(desk.others.count==2)
    let id=st.tabs[0].id;st.moveSelection(id);st.activate(id)
    precondition(st.pages.count==3)
    let dest=root.appendingPathComponent("appended.pdf")
    try appended(pdf,pages:[p],to:dest,root:root)
    precondition(PDFDocument(url:dest)?.pageCount==3)
    let cancel=WorkControl();cancel.pause();cancel.cancel()
    do{_ = try export([p,b],root,"Cancelled",2,false,false,1,OutputOptions(),cancel);preconditionFailure("Unexpected publication")}catch is Problem{}
    let broken=Page(url:root.appendingPathComponent("absent.png"),dpi:150,mode:0)
    do{_ = try export([p,broken],root,"Incomplete",2,false,false,1);preconditionFailure("Export should fail")}catch is Problem{}
    let remaining=try FileManager.default.contentsOfDirectory(atPath:root.path)
    precondition(!remaining.contains{$0.hasPrefix("Cancelled") || $0.hasPrefix("Incomplete") || $0.hasPrefix(".ParrisScan-")})
    let host=NSHostingView(rootView:Screen(s:st))
    host.frame=NSRect(x:0,y:0,width:1140,height:740)
    host.layoutSubtreeIfNeeded()
    print("Workspace minimum",host.fittingSize)
    precondition(host.fittingSize.width<1300 && host.fittingSize.height<850)
    print("Synthetic document tests passed")
}

// Explicit hardware test. No source image, serial number or OCR content is logged.
func hardwareTest(_ studio:Studio,_ model:String){
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    studio.temp=dir
    studio.restoring=true
    studio.target=2
    studio.devices.refresh()
    var phase=0
    let limit=Date().addingTimeInterval(270)
    func finish(_ message:String,_ status:Int32){
        print(message)
        try? FileManager.default.removeItem(at:dir)
        exit(status)
    }
    let preferred=studio.devices.selection
    func end(_ message:String,_ status:Int32){
        studio.devices.selection=preferred
        finish(message,status)
    }
    var last=""
    _=Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){_ in
        if Date()>limit {studio.child?.terminate();end("Hardware timeout",1);return}
        if studio.busy != last {last=studio.busy;print(last);fflush(stdout)}
        if !studio.busy.isEmpty{return}
        switch phase {
        case 0:
            guard let device=studio.devices.list.first(where:{$0.name.contains(model)}) else{return}
            print(device.name,device.transport,device.driver)
            studio.devices.selection=device.id
            phase=1
            studio.scan(100,0,0,proof:true)
        case 1:
            guard let p=studio.proofPage,let im=try? p.render() else{end(studio.note,1);return}
            print("Preview",im.width,im.height)
            guard abs(im.width-827)<10,abs(im.height-1169)<10 else{end("Preview dimensions wrong",1);return}
            phase=2
            studio.pendingRegions=[Region(CGRect(x:0.1,y:0.1,width:0.8,height:0.8))]
            studio.scan(200,0,1)
        case 2:
            guard let p=studio.pages.first,let im=try? p.render() else{end(studio.note,1);return}
            print("Region",im.width,im.height)
            guard abs(im.width-1323)<10,abs(im.height-1871)<10 else{end("Crop dimensions wrong",1);return}
            phase=3
            studio.scan(300,1,0)
        default:
            guard studio.pages.count==2,let im=try? studio.pages[1].render() else{end(studio.note,1);return}
            print("A5",im.width,im.height)
            guard abs(im.width-1748)<10,abs(im.height-2480)<10 else{end("A5 dimensions wrong",1);return}
            do{
                let pdf=try export(studio.pages,dir,"Result",0,false,false,0.9)[0]
                guard PDFDocument(url:pdf)?.pageCount==2 else{end("Invalid PDF",1);return}
                end("Hardware test passed",0)
            }catch{end(error.localizedDescription,1)}
        }
    }
    app.run()
}

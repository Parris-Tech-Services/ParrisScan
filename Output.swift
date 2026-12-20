import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct OutputOptions {
    var title="",author="",keywords="",header="",footer="",stamp="",password=""
    var number=false,time=false,lossless=false,bookmarks=false,strip=false
    var chunk=0, dpi=0, width=0
    var open=0
    var sequence=false,dated=false
    func mark(_ c:CGContext,_ rect:CGRect,_ n:Int){
        func draw(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ alpha:CGFloat=1){
            guard !text.isEmpty else{return}
            let f=CTFontCreateWithName("Helvetica" as CFString,size,nil)
            let color=CGColor(gray:0.1,alpha:alpha)
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[.font:f,.foregroundColor:color]))
            c.saveGState()
            c.textMatrix = .identity
            c.setTextDrawingMode(.fill)
            c.textPosition=CGPoint(x:x,y:y)
            CTLineDraw(line,c)
            c.restoreGState()
        }
        draw(header,12,rect.height-16,10)
        draw(footer+(time ? "  "+Date().formatted() : ""),12,10,10)
        if number {draw("\(n)",rect.width-36,10,10)}
        draw(stamp,rect.width*0.15,rect.midY,min(40,rect.width/CGFloat(max(1,stamp.count))),0.4)
    }
    func finalPDF(_ data:Data, count:Int)throws->Data{
        guard let doc=PDFDocument(data:data),doc.pageCount==count else {throw Problem("Incomplete PDF. Pages retained.")}
        if strip{doc.documentAttributes=[:]}
        else if !title.isEmpty || !author.isEmpty || !keywords.isEmpty{
            doc.documentAttributes=[PDFDocumentAttribute.titleAttribute:title,PDFDocumentAttribute.authorAttribute:author,PDFDocumentAttribute.keywordsAttribute:keywords.components(separatedBy:",")]
        }
        if bookmarks {
            let root=PDFOutline()
            for i in 0..<count {
                if let page=doc.page(at:i){
                    let b=PDFOutline();b.label="Page \(i+1)"
                    b.destination=PDFDestination(page:page,at:CGPoint(x:0,y:page.bounds(for:.mediaBox).height))
                    root.insertChild(b,at:i)
                }
            }
            doc.outlineRoot=root
        }
        var options=[PDFDocumentWriteOption:Any]()
        if !password.isEmpty {
            guard password.utf8.count<=32, password.utf8.allSatisfy({$0>=32 && $0<127}) else {throw Problem("Use at most 32 printable ASCII bytes for the PDF password.")}
            options[.ownerPasswordOption]=UUID().uuidString.replacingOccurrences(of:"-",with:"")
            options[.userPasswordOption]=password
        }
        if options.isEmpty && !bookmarks && !strip && title.isEmpty && author.isEmpty && keywords.isEmpty{return data}
        guard let final=doc.dataRepresentation(options:options),let check=PDFDocument(data:final),
              password.isEmpty || (check.isLocked && check.unlock(withPassword:password)),
              check.pageCount==count else{throw Problem("PDF verification failed. Try a different password or settings.")}
        return final
    }
    func scaled(_ im:CGImage)throws->CGImage {
        guard width>0 else{return im}
        let c=try canvas(width,max(1,Int(Double(im.height)*Double(width)/Double(im.width))))
        c.interpolationQuality = .high
        c.draw(im,in:CGRect(x:0,y:0,width:c.width,height:c.height))
        guard let result=c.makeImage() else{throw Problem("Could not resize image")}
        return result
    }
}

func writeOutput(_ bytes:Data, _ folder:URL, _ base:String, _ ext:String, _ sequence:Bool)throws->URL{
    guard !base.hasPrefix("."),!base.contains("/"),!base.isEmpty else{throw Problem("Invalid output name")}
    let stage=folder.appendingPathComponent(".parrisscan-"+UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:stage)}
    try bytes.write(to:stage,options:.withoutOverwriting)
    guard try Data(contentsOf:stage,options:.mappedIfSafe)==bytes else{throw Problem("Saved data could not be verified.")}
    for n in 1...99999 {
        let suffix=sequence ? String(format:"-%04d",n) : (n==1 ? "" : " (\(n))")
        let url=folder.appendingPathComponent(base+suffix).appendingPathExtension(ext)
        do{try FileManager.default.moveItem(at:stage,to:url);return url}
        catch CocoaError.fileWriteFileExists {continue}
    }
    throw Problem("Choose a new file name.")
}

struct OutputSheet:View{
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    var body:some View{
        VStack(alignment:.leading){
            Text("Output options").font(.title2.bold())
            TabView{
                Form{
                    SecureField("PDF password (optional)",text:$s.output.password)
                    Text("Applies to PDFs only. Keep a copy of your password.").font(.caption)
                    TextField("Title",text:$s.output.title)
                    TextField("Author",text:$s.output.author)
                    TextField("Keywords",text:$s.output.keywords)
                    Toggle("Clear document information",isOn:$s.output.strip)
                    Toggle("Bookmark every page",isOn:$s.output.bookmarks)
                    Toggle("Avoid additional JPEG compression",isOn:$s.output.lossless)
                    Stepper("Split every \(s.output.chunk) pages (0 combines)",value:$s.output.chunk,in:0...999)
                }.padding().tabItem{Text("PDF")}
                Form{
                    TextField("Header",text:$s.output.header)
                    TextField("Footer",text:$s.output.footer)
                    TextField("Watermark",text:$s.output.stamp)
                    Toggle("Page numbers",isOn:$s.output.number)
                    Toggle("Date and time",isOn:$s.output.time)
                    Text("Marks print over the page image. Leave space in the original.").font(.caption)
                }.padding().tabItem{Text("Marks")}
                Form{
                    TextField("Width in pixels (0 keeps original)",value:$s.output.width,format:.number)
                    TextField("Output dpi (0 keeps original)",value:$s.output.dpi,format:.number)
                    Toggle("Sequential filenames",isOn:$s.output.sequence)
                    Toggle("Create daily subfolder",isOn:$s.output.dated)
                    Picker("After saving",selection:$s.output.open){
                        Text("Reveal in Finder").tag(0);Text("Open default app").tag(1);Text("Open Preview").tag(2);Text("Share…").tag(3);Text("Stay here").tag(4)
                        Text("Compose email").tag(5);Text("AirDrop…").tag(6)
                        Text("Print first file…").tag(7);Text("Choose application…").tag(8)
                    }
                    Text("Filename tokens   {date}   {time}   {pages}").font(.caption)
                }.padding().tabItem{Text("Files")}
            }
            HStack{Button("Reset"){s.output=OutputOptions()};Spacer();Button("Done"){dismiss()}.keyboardShortcut(.defaultAction)}
        }.padding().frame(width:525,height:440)
    }
}

extension Studio{
    func completed(_ urls:[URL]){
        guard !urls.isEmpty else{return}
        library.add(urls)
        switch output.open{
        case 1: urls.forEach{NSWorkspace.shared.open($0)}
        case 2: NSWorkspace.shared.open(urls,withApplicationAt:URL(fileURLWithPath:"/System/Applications/Preview.app"),configuration:.init()){_,_ in}
        case 3:
            if let v=window.contentView{
                share=NSSharingServicePicker(items:urls)
                share?.show(relativeTo:v.bounds,of:v,preferredEdge:.maxY)
            }
        case 4:break
        case 5,6:
            let service=NSSharingService(named:output.open==5 ? .composeEmail:.sendViaAirDrop)
            if service?.canPerform(withItems:urls)==true {service?.perform(withItems:urls)}else{note="Sharing service unavailable. Files saved."}
        case 7:
            let url=urls[0]
            if let doc=PDFDocument(url:url),!doc.isLocked,let op=doc.printOperation(for:NSPrintInfo.shared,scalingMode:.pageScaleToFit,autoRotate:true){
                op.run()
            }else if let image=NSImage(contentsOf:url),url.pathExtension.lowercased() != "pdf"{
                let view=NSImageView(frame:NSPrintInfo.shared.imageablePageBounds)
                view.imageScaling = .scaleProportionallyUpOrDown;view.image=image
                NSPrintOperation(view:view).run()
            }else{note="Open the saved file to print it."}
        case 8:
            let p=NSOpenPanel();p.allowedContentTypes=[.applicationBundle];p.directoryURL=URL(fileURLWithPath:"/Applications")
            if p.runModal() == .OK,let app=p.url{NSWorkspace.shared.open(urls,withApplicationAt:app,configuration:.init()){_,_ in}}
        default:NSWorkspace.shared.activateFileViewerSelecting(urls)
        }
    }
}

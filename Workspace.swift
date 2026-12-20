import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct Session: Codable {
    var pages: [Page]
    var index: Int
    var name: String
    var target: Int
    var folder: URL

    func persist(in root: URL,others:[Parked]=[]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(Desk(active:self,others:others)).write(to: root.appendingPathComponent("session.json"), options: .atomic)
    }

    static func load(_ root:URL)throws->Session{try desk(root).active}
    static func desk(_ root:URL)throws->Desk{
        let data=try Data(contentsOf:root.appendingPathComponent("session.json"))
        let decoded:Desk
        if let d=try? JSONDecoder().decode(Desk.self,from:data){decoded=d}
        else{decoded=Desk(active:try JSONDecoder().decode(Session.self,from:data),others:[])}
        for state in [decoded.active]+decoded.others.map({$0.state}) {
        guard state.pages.allSatisfy({ $0.dpi > 0 && (0...3).contains($0.turns) && FileManager.default.fileExists(atPath: $0.url.path) }) else {
            throw Problem("A source page is missing. The recovery folder was preserved.")
        }
        }
        return decoded
    }
}

extension Studio {
    var snapshot: Session { Session(pages: pages, index: index, name: name, target: target, folder: folder) }
    func checkpoint(){
        guard !restoring, dirty || !tabs.isEmpty || !pages.isEmpty else {return}
        do {try snapshot.persist(in: temp,others:tabs)}
        catch {note = "Recovery save failed: \(error.localizedDescription)"}
    }
    func recover(){
        guard FileManager.default.fileExists(atPath:temp.appendingPathComponent("session.json").path) else{return}
        do {
            let desk=try Session.desk(temp)
            tabs=desk.others
            let state=desk.active
            restoring = true
            pages = state.pages
            index = pages.indices.contains(state.index) ? state.index : 0
            name = state.name
            target = state.target
            folder = state.folder
            dirty = true
            restoring = false
            prune()
            note = "Recovered \(pages.count) pages. Review before continuing."
        } catch {
            note = error.localizedDescription
            temp = temp.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        }
    }
    func history(_ forward:Bool){
        guard busy.isEmpty, let value = forward ? future.popLast() : past.popLast() else{return}
        if forward {past.append(snapshot)} else {future.append(snapshot)}
        restoring = true
        pages = value.pages
        index = pages.indices.contains(value.index) ? value.index : 0
        restoring = false
        dirty = true
        note = forward ? "Redone" : "Undone"
    }
    func resetDocument(){
        guard tabs.isEmpty,canClear(activeOnly:true) else{return}
        restoring = true
        dirty = false
        pages = []; index = 0; name = stamp()
        past = []; future = []
        try? FileManager.default.removeItem(at:temp)
        restoring = false
        note = "Place page 1 face down on the glass."
    }
    func edit(_ updated:[Page], focus:Int = 0){
        pages = updated
        index = max(0,min(updated.count-1,focus))
        dirty = true
    }
    func selected(_ operation:(inout Page)->Void){
        var copy = pages
        for i in chosen {operation(&copy[i])}
        edit(copy,focus:index)
    }
    var chosen:[Int] {
        let valid = selection.filter {pages.indices.contains($0)}
        return valid.isEmpty ? (pages.indices.contains(index) ? [index] : []) : valid.sorted()
    }
    func arrange(_ order:[Int]){
        edit(order.map{pages[$0]})
    }
    func duplex(reverse:Bool){
        let mid = pages.count/2
        guard pages.count.isMultiple(of:2) else {note = "Provide equal numbers of fronts and backs.";return}
        arrange((0..<mid).flatMap{[$0,reverse ? pages.count-1-$0 : mid+$0]})
    }
    func splitSpread(){
        let p = pages[index]
        var left = p, right = p
        left.crop.size.width /= 2
        right.crop = left.crop.offsetBy(dx:left.crop.width,dy:0)
        var copy = pages
        copy.replaceSubrange(index...index,with:[left,right])
        edit(copy,focus:index)
    }
    func pickFiles(){
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf,.image]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {loadFiles(panel.urls)}
    }
    func loadFiles(_ urls:[URL]){
        guard busy.isEmpty else{return}
        busy = "Importing pages…"
        DispatchQueue.global(qos:.utility).async { [temp] in
            do {
                let imported = try readPages(urls,into:temp)
                DispatchQueue.main.async {
                    self.busy = ""
                    self.edit(self.pages+imported,focus:self.pages.count)
                    self.note = "Imported \(imported.count) pages as images. Save a new copy to preserve originals."
                }
            }catch{DispatchQueue.main.async{self.busy="";self.note=error.localizedDescription}}
        }
    }
}

func storeImage(_ image:CGImage, dpi:Int, in dir:URL) throws -> Page {
    let url = dir.appendingPathComponent(UUID().uuidString+".png")
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil) else {throw Problem("Cannot create page")}
    CGImageDestinationAddImage(dest,image,nil)
    guard CGImageDestinationFinalize(dest) else {throw Problem("Cannot write page")}
    return Page(url:url,dpi:dpi,mode:0)
}

func canvas(_ width:Int,_ height:Int) throws -> CGContext {
    guard width > 0, height > 0, width <= 16000, height <= 16000, width*height <= 50000000,
          let c = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
    else {throw Problem("Unsupported page dimensions.")}
    c.setFillColor(gray:1,alpha:1)
    c.fill(CGRect(x:0,y:0,width:width,height:height))
    return c
}

func readPages(_ urls:[URL],into dir:URL) throws -> [Page] {
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    var pages = [Page]()
    for url in urls {
        if url.pathExtension.lowercased()=="pdf" {
            guard let doc = CGPDFDocument(url as CFURL),doc.isUnlocked,doc.allowsCopying,doc.numberOfPages>0 else {throw Problem("Cannot import locked, restricted or empty PDF.")}
            for i in 1...doc.numberOfPages {
                try autoreleasepool {
                    guard let p = doc.page(at:i) else {throw Problem("Unreadable PDF page")}
                    let box = p.getBoxRect(.cropBox)
                    let rotated = p.rotationAngle % 180 != 0
                    let w = rotated ? box.height : box.width, h = rotated ? box.width : box.height
                    guard w.isFinite,h.isFinite,w>0,h>0,max(w,h)<100000 else {throw Problem("Invalid page size")}
                    let dpi = min(300,Int(430000/max(1,max(w,h))))
                    let c = try canvas(Int(w*Double(dpi)/72),Int(h*Double(dpi)/72))
                    c.concatenate(p.getDrawingTransform(.cropBox,rect:CGRect(x:0,y:0,width:c.width,height:c.height),rotate:0,preserveAspectRatio:true))
                    c.drawPDFPage(p)
                    guard let image = c.makeImage() else {throw Problem("PDF rendering failed")}
                    pages.append(try storeImage(image,dpi:dpi,in:dir))
                }
            }
        } else {
            guard let src = CGImageSourceCreateWithURL(url as CFURL,nil) else {throw Problem("Unsupported image")}
            for i in 0..<CGImageSourceGetCount(src){
                try autoreleasepool {
                    let opts:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:8000]
                    guard let im = CGImageSourceCreateThumbnailAtIndex(src,i,opts as CFDictionary) else {throw Problem("Unreadable image")}
                    let info = CGImageSourceCopyPropertiesAtIndex(src,i,nil) as? [CFString:Any]
                    let dpi = min(2400,max(1,info?[kCGImagePropertyDPIWidth] as? Int ?? 300))
                    pages.append(try storeImage(im,dpi:dpi,in:dir))
                }
            }
        }
    }
    guard !pages.isEmpty else {throw Problem("No pages to import")}
    return pages
}

import Foundation
import Vision

struct Job:Decodable {
    var sources:[String]
    var output:String
    var name:String
    var formats:[String]
    var ocr:Bool?
    var split:String?
    var chunk:Int?
    var originals:Bool?
    var autoEnhance:Bool?
    var barcodeNames:Bool?

    func groups(_ pages:[Page])throws->[(String,[Page])]{
        if let split=split,!["blank","barcode","qr"].contains(split){throw Problem("Invalid separator")}
        var result=[(String,[Page])](),current=[Page](),label=name
        func flush(){
            guard !current.isEmpty else{return}
            result.append((label,current))
            current=[]
        }
        for page in pages{
            let separator=try autoreleasepool{()->Bool in
                if split=="blank" {return try page.metrics().blank}
                guard split=="barcode" || split=="qr" else{return false}
                let r=VNDetectBarcodesRequest()
                if split=="qr"{r.symbologies=[.qr]}
                try VNImageRequestHandler(cgImage:page.render()).perform([r])
                if let payload=r.results?.first?.payloadStringValue {
                    flush()
                    let tag=payload.prefix(48).map{ $0.isLetter || $0.isNumber ? $0 : "_" }
                    if barcodeNames==true {label=name+"-"+String(tag)}
                    return true
                }
                return false
            }
            if separator{flush()}else{current.append(page)}
        }
        flush()
        return result
    }

    func execute()throws->[URL]{
        guard !sources.isEmpty,!name.isEmpty,!name.contains("/"),!name.hasPrefix("."),!formats.isEmpty else{throw Problem("Invalid input list, filename or formats.")}
        let indices=try formats.map{value->Int in
            guard let n=["pdf","jpeg","png","tiff","heic","bmp","multipage-tiff"].firstIndex(of:value) else{throw Problem("Unknown format "+value)}
            return n
        }
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let dir=URL(fileURLWithPath:output,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let input=try readPages(sources.map{URL(fileURLWithPath:$0)},into:root)
        var options=OutputOptions()
        options.chunk=max(0,chunk ?? 0)
        var files=[URL]()
        for (i,group) in try groups(input).enumerated(){
            let base=group.0+(split==nil ? "" : String(format:"-%03d",i+1))
            if originals==true {
                files += try export(group.1,dir,base+"-original",2,false,true,1)
            }
            var pages=group.1
            if autoEnhance==true {for j in pages.indices{pages[j].fx.auto=true}}
            for n in indices{files += try export(pages,dir,base,n,ocr ?? true,false,0.9,options)}
        }
        guard !files.isEmpty else{throw Problem("All pages matched separators. Original files are unchanged.")}
        return files
    }
}
func commandLine(){
    let args=CommandLine.arguments
    if args.count==1 || args[1] != "--job"{return}
    do {
        guard args.count==3 else{throw Problem("Use --job path/to/job.json")}
        let job=try JSONDecoder().decode(Job.self,from:Data(contentsOf:URL(fileURLWithPath:args[2])))
        let urls=try job.execute()
        FileHandle.standardOutput.write(try JSONEncoder().encode(urls.map{$0.path}))
        exit(0)
    }catch{
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

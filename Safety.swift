import SwiftUI


final class WorkControl:ObservableObject {
    private let lock=NSCondition()
    private var stopped=false
    private var waiting=false
    @Published var paused=false
    func pause(){
        lock.lock()
        waiting.toggle()
        paused=waiting
        lock.broadcast()
        lock.unlock()
    }
    func cancel(){
        lock.lock()
        stopped=true
        lock.broadcast()
        lock.unlock()
    }
    func check()throws{
        lock.lock()
        defer{lock.unlock()}
        while waiting && !stopped{lock.wait()}
        if stopped{throw Problem("Export cancelled. Source pages retained.")}
    }
}

struct StagedFiles {
    let folder:URL
    let stage:URL
    private(set) var staged=[(URL,URL)]()
    init(_ folder:URL)throws{
        self.folder=folder
        stage=folder.appendingPathComponent(".ParrisScan-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    }
    func clean(){try? FileManager.default.removeItem(at:stage)}
    mutating func add(_ data:Data,_ base:String,_ ext:String,_ sequence:Bool)throws{
        guard !base.isEmpty,!base.hasPrefix("."),!base.contains("/") else{throw Problem("Invalid output name.")}
        let url=stage.appendingPathComponent(UUID().uuidString)
        try data.write(to:url,options:.withoutOverwriting)
        guard try Data(contentsOf:url,options:.mappedIfSafe)==data else{throw Problem("Cannot verify output.")}
        for i in 1...99999{
            let suffix=sequence ? String(format:"-%04d",i) : (i==1 ? "" : " (\(i))")
            let dest=folder.appendingPathComponent(base+suffix).appendingPathExtension(ext)
            if !FileManager.default.fileExists(atPath:dest.path) && !staged.contains(where:{$0.1==dest}){
                staged.append((url,dest))
                return
            }
        }
        throw Problem("Select a different filename.")
    }
    func publish()throws->[URL]{
        let manager=FileManager.default
        for pair in staged where manager.fileExists(atPath:pair.1.path){throw Problem("The destination changed. Choose another name and retry.")}
        var saved=[URL]()
        do{
            for pair in staged{
                try manager.moveItem(at:pair.0,to:pair.1)
                saved.append(pair.1)
            }
        }catch{
            throw Problem("Publication stopped after \(saved.count) files. Sources retained. \(error.localizedDescription)")
        }
        return saved
    }
}

extension Studio {
    func prune(){
        let referenced=Set(([snapshot]+past+future+tabs.map{$0.state}).flatMap{$0.pages.map{$0.url.lastPathComponent}})
        guard let files=try? FileManager.default.contentsOfDirectory(at:temp,includingPropertiesForKeys:nil) else{return}
        for url in files where !referenced.contains(url.lastPathComponent) && UUID(uuidString:url.deletingPathExtension().lastPathComponent) != nil && ["jpeg","jpg","png","pdf"].contains(url.pathExtension.lowercased()){
            try? FileManager.default.removeItem(at:url)
        }
    }
    func estimate(){
        guard busy.isEmpty,!pages.isEmpty else{return}
        let d=UserDefaults.standard
        let fmt=d.integer(forKey:"format")
        let quality=d.object(forKey:"quality") as? Double ?? 0.88
        let ocr=d.object(forKey:"ocr") as? Bool ?? true
        let scratch=temp.appendingPathComponent(UUID().uuidString)
        busy="Measuring output…"
        let job=WorkControl()
        work=job
        DispatchQueue.global(qos:.utility).async{[pages,output,split] in
            defer{try? FileManager.default.removeItem(at:scratch)}
            do{
                try FileManager.default.createDirectory(at:scratch,withIntermediateDirectories:true)
                let files=try export(pages,scratch,"Estimate",fmt,ocr,split,quality,output,job)
                let size=files.reduce(Int64(0)){$0+Int64((try? $1.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)}
                DispatchQueue.main.async{self.note="Estimated output "+ByteCountFormatter.string(fromByteCount:size,countStyle:.file);self.busy="";self.work=nil}
            }catch{DispatchQueue.main.async{self.busy="";self.note=error.localizedDescription;self.work=nil}}
        }
    }
}

struct WorkButtons:View {
    @ObservedObject var job:WorkControl
    var body:some View{
        HStack{
            Button(job.paused ? "Resume":"Pause"){job.pause()}
            Button("Cancel export"){job.cancel()}
        }
    }
}

import SwiftUI
import PDFKit
import CryptoKit

struct Record:Identifiable,Codable {
    var id=UUID()
    var path:String
    var date=Date()
    var tags="",category="",notes=""
    var favourite=false, archived=false, deleted=false
    var digest:String=""
    var bytes:Int64=0
    var url:URL{URL(fileURLWithPath:path)}
    init(_ file:URL){
        path=file.path
        bytes=Int64((try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)
        if let data=try? Data(contentsOf:file,options:.mappedIfSafe){
            digest=Data(SHA256.hash(data:data)).base64EncodedString()
        }
    }
    func matches(_ term:String)->Bool{
        term.isEmpty || [path,category,tags,notes,date.formatted()].joined(separator:" ").localizedCaseInsensitiveContains(term)
    }
}

final class Library:ObservableObject {
    let file:URL
    @Published var items:[Record]=[]
    @Published var error=""
    @Published var enabled=UserDefaults.standard.bool(forKey:"keepHistory"){
        didSet{UserDefaults.standard.set(enabled,forKey:"keepHistory")}
    }
    init(root:URL=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("ParrisScan")){
        file=root.appendingPathComponent("Library.json")
        if FileManager.default.fileExists(atPath:file.path){
            do{items=try JSONDecoder().decode([Record].self,from:Data(contentsOf:file))}
            catch{self.error="Library unavailable. Existing data preserved.";enabled=false}
        }
    }
    func commit(){
        guard error.isEmpty else{return}
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(items).write(to:file,options:.atomic)
        }catch{self.error=error.localizedDescription}
    }
    func add(_ urls:[URL]){
        guard enabled else{return}
        let newItems=urls.map{Record($0)}
        items.insert(contentsOf:newItems,at:0)
        commit()
    }
    func filtered(_ query:String,_ scope:Int)->[Int]{
        var count=[String:Int]()
        for i in items where !i.digest.isEmpty && !i.deleted {count[i.digest,default:0]+=1}
        return items.indices.filter{idx in
            let r=items[idx]
            guard r.matches(query) else{return false}
            if scope==4{return r.deleted}
            guard !r.deleted else{return false}
            switch scope{
            case 1:return r.favourite
            case 2:return r.archived
            case 3:return (count[r.digest] ?? 0)>1
            case 5:return Calendar.current.isDateInToday(r.date)
            default:return !r.archived
            }
        }
    }
}

struct LibraryView:View {
    @ObservedObject var s:Studio
    @ObservedObject var library:Library
    @Environment(\.dismiss) var dismiss
    @State var query=""
    @State var scope=0
    @State var hits:Set<UUID>?
    @State var searching=false
    @State var clear=false
    func search(){
        let term=query,items=library.items
        searching=true
        DispatchQueue.global(qos:.utility).async{
            var results=Set<UUID>()
            for item in items where item.url.pathExtension.lowercased()=="pdf" && !item.deleted{
                autoreleasepool{
                    if let doc=PDFDocument(url:item.url),!doc.isLocked,doc.string?.localizedCaseInsensitiveContains(term)==true{results.insert(item.id)}
                }
            }
            DispatchQueue.main.async{if query==term{hits=results};searching=false}
        }
    }
    var body:some View{
        VStack(alignment:.leading){
            HStack{
                Toggle("Keep local history",isOn:$library.enabled)
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount:library.items.reduce(0){$0+$1.bytes},countStyle:.file)+" recorded")
                Button("Clear history…"){clear=true}.alert("Forget all records and notes? Saved files stay in place.",isPresented:$clear){
                    Button("Clear",role:.destructive){library.items=[];library.commit()}
                    Button("Cancel",role:.cancel){}
                }
                Button("Done"){dismiss()}
            }
            Text("History stores paths, dates, fingerprints and notes locally. Archive and trash affect the catalogue only.").font(.caption)
            if !library.error.isEmpty{Text(library.error).foregroundColor(.red)}
            HStack{
                TextField("Search names, tags, dates or notes",text:$query).onChange(of:query){_ in hits=nil}
                Button(searching ? "Searching…":"Search PDF text"){search()}.disabled(query.isEmpty || searching)
                if hits != nil{Button("Clear text filter"){hits=nil}}
            }
            Picker("Collection",selection:$scope){
                Text("Recent").tag(0);Text("Favourites").tag(1);Text("Archived").tag(2);Text("Duplicates").tag(3);Text("Trash").tag(4);Text("Today").tag(5)
            }.pickerStyle(.segmented)
            List(library.filtered(hits==nil ? query:"",scope),id:\.self){i in
                if library.items.indices.contains(i),hits?.contains(library.items[i].id) ?? true{
                    HStack{
                        Thumb(url:library.items[i].url).id(library.items[i].id)
                        VStack(alignment:.leading){
                            let record=library.items[i]
                            Text(record.url.lastPathComponent).bold()
                            Text(record.date.formatted()+" • "+record.path).lineLimit(1).font(.caption)
                            HStack{TextField("Category",text:$library.items[i].category);TextField("Tags",text:$library.items[i].tags);TextField("Notes",text:$library.items[i].notes)}
                            HStack{
                                Toggle("Favourite",isOn:$library.items[i].favourite)
                                Toggle("Archive",isOn:$library.items[i].archived)
                                Button("Open"){NSWorkspace.shared.open(record.url)}
                                Button("Import"){library.commit();dismiss();s.loadFiles([record.url])}
                                Button(record.deleted ? "Restore":"Trash record"){library.items[i].deleted.toggle();library.commit()}
                            }.buttonStyle(.bordered)
                        }
                    }
                }
            }
        }.padding().frame(width:780,height:550).onDisappear{library.commit()}
    }
}

struct Thumb:View {
    let url:URL
    @State var image:NSImage?
    var body:some View{
        Group{
            if let image=image{Image(nsImage:image).resizable().scaledToFit()}
            else{Image(systemName:"doc")}
        }.frame(width:70,height:82).onAppear{
            if url.pathExtension.lowercased()=="pdf"{
                image=PDFDocument(url:url)?.page(at:0)?.thumbnail(of:NSSize(width:100,height:135),for:.mediaBox)
            }else if let source=CGImageSourceCreateWithURL(url as CFURL,nil){
                let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:135]
                if let cg=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary){image=NSImage(cgImage:cg,size:.zero)}
            }
        }
    }
}

struct FolderMenu:View {
    @ObservedObject var s:Studio
    @AppStorage("favouritePaths") var favourites=Data()
    @AppStorage("recentPaths") var recent=Data()
    func paths(_ d:Data)->[String]{(try? JSONDecoder().decode([String].self,from:d)) ?? []}
    var body:some View{
        Menu("Folder"){
            Button("Choose folder…"){
                let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.canCreateDirectories=true
                if p.runModal() == .OK,let url=p.url{s.folder=url}
            }
            Button("Desktop"){s.folder=FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]}
            Button("iCloud Drive"){
                let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
                if FileManager.default.fileExists(atPath:root.path){s.folder=root}else{s.note="iCloud Drive is not available."}
            }
            Button("Add or remove favourite"){
                var list=paths(favourites)
                if list.contains(s.folder.path){list.removeAll{$0==s.folder.path}}else{list.append(s.folder.path)}
                favourites=(try? JSONEncoder().encode(list)) ?? favourites
            }
            Section("Favourites"){ForEach(paths(favourites),id:\.self){path in Button(path){s.folder=URL(fileURLWithPath:path)}}}
            Section("Recent"){ForEach(paths(recent),id:\.self){path in Button(path){s.folder=URL(fileURLWithPath:path)}}}
        }.onChange(of:s.folder){url in
            let list=[url.path]+paths(recent).filter{$0 != url.path}.prefix(7)
            recent=(try? JSONEncoder().encode(list)) ?? recent
        }
    }
}

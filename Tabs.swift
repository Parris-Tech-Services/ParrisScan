import SwiftUI
import PDFKit

struct Parked:Codable,Identifiable {
    let id:UUID
    var state:Session
    var dirty:Bool
}
struct Desk:Codable {
    let active:Session
    let others:[Parked]
}
extension Studio {
    var hasUnsaved:Bool{dirty || tabs.contains{$0.dirty}}
    func display(_ state:Session,_ unsaved:Bool){
        restoring=true
        past=[];future=[]
        pages=state.pages
        name=state.name
        target=state.target
        folder=state.folder
        index=pages.indices.contains(state.index) ? state.index : 0
        dirty=unsaved
        output=OutputOptions()
        autoSave=false;between=0;split=false
        restoring=false
        checkpoint()
    }
    func newTab(){
        guard busy.isEmpty else{return}
        tabs.append(Parked(id:UUID(),state:snapshot,dirty:dirty))
        display(Session(pages:[],index:0,name:stamp(),target:1,folder:folder),false)
        note="New document. Export settings reset."
    }
    func activate(_ id:UUID){
        guard let i=tabs.firstIndex(where:{$0.id==id}),busy.isEmpty else{return}
        let parked=tabs[i]
        tabs[i]=Parked(id:UUID(),state:snapshot,dirty:dirty)
        display(parked.state,parked.dirty)
        note="Switched document. Check export settings before saving."
    }
    func moveSelection(_ id:UUID){
        guard let i=tabs.firstIndex(where:{$0.id==id}) else{return}
        let picked=Set(chosen)
        tabs[i].state.pages += chosen.map{pages[$0]}
        tabs[i].dirty=true
        edit(pages.indices.filter{!picked.contains($0)}.map{pages[$0]})
    }
    func closeTab(){
        guard canClear(activeOnly:true) else{return}
        if let other=tabs.popLast(){display(other.state,other.dirty)}
        else{dirty=false;resetDocument()}
    }
    func splitSelected(){
        let cuts=Set(chosen.filter{$0>0})
        guard !cuts.isEmpty else{note="Select the first page of each new section, starting after page one.";return}
        let offsets=[0]+cuts.sorted()+[pages.count]
        for i in 1..<(offsets.count-1) {
            let part=Array(pages[offsets[i]..<offsets[i+1]])
            let state=Session(pages:part,index:0,name:name+" part \(i+1)",target:part.count,folder:folder)
            tabs.append(Parked(id:UUID(),state:state,dirty:true))
        }
        edit(Array(pages[0..<offsets[1]]))
    }
    func appendCopy(){
        let p=NSOpenPanel();p.allowedContentTypes=[.pdf]
        guard p.runModal() == .OK,let input=p.url else{return}
        let save=NSSavePanel();save.allowedContentTypes=[.pdf];save.nameFieldStringValue=input.deletingPathExtension().lastPathComponent+" appended.pdf"
        guard save.runModal() == .OK,let destination=save.url,destination != input else{return}
        busy="Appending pages…"
        DispatchQueue.global(qos:.utility).async{ [pages,temp] in
            do{
                try appended(input,pages:pages,to:destination,root:temp)
                DispatchQueue.main.async{self.busy="";self.note="Saved appended copy.";NSWorkspace.shared.activateFileViewerSelecting([destination])}
            }catch{DispatchQueue.main.async{self.busy="";self.note=error.localizedDescription}}
        }
    }
}

func appended(_ input:URL,pages:[Page],to destination:URL,root:URL)throws{
    guard !FileManager.default.fileExists(atPath:destination.path),let doc=PDFDocument(url:input),!doc.isEncrypted,doc.allowsDocumentAssembly else{throw Problem("Choose an unrestricted source and an unused output name.")}
    let count=doc.pageCount+pages.count
    let url=try export(pages,root,UUID().uuidString,0,true,false,0.9)[0]
    defer{try? FileManager.default.removeItem(at:url)}
    guard let extra=PDFDocument(url:url) else{throw Problem("Cannot open scanned PDF")}
    for i in 0..<extra.pageCount{
        if let page=extra.page(at:i)?.copy() as? PDFPage{doc.insert(page,at:doc.pageCount)}
    }
    guard let data=doc.dataRepresentation(),PDFDocument(data:data)?.pageCount==count else{throw Problem("Could not assemble PDF")}
    try data.write(to:destination,options:.withoutOverwriting)
}

struct TabsBar:View{
    @ObservedObject var s:Studio
    var body:some View{
        HStack{
            Button("New tab"){s.newTab()}.keyboardShortcut("t")
            if !s.tabs.isEmpty{
                ScrollView(.horizontal){
                    HStack{
                        Text(s.name+(s.dirty ? " •":"")).bold()
                        ForEach(s.tabs){tab in Button(tab.state.name+(tab.dirty ? " •":"")){s.activate(tab.id)}}
                    }
                }
                Button("Close tab"){s.closeTab()}
            }else{
                Text("ParrisScan").font(.headline);Spacer()
            }
        }.padding(.horizontal,12).frame(height:34)
    }
}

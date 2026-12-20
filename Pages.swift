import SwiftUI

struct Pages:View {
    @ObservedObject var s:Studio
    @State var range = ""
    var body:some View {
        VStack {
            HStack {
                Button("Import…"){s.pickFiles()}.keyboardShortcut("o")
                Menu("Pages"){
                    Button("Undo page change"){s.history(false)}.disabled(s.past.isEmpty)
                    Button("Redo page change"){s.history(true)}.disabled(s.future.isEmpty)
                    Divider()
                    if !s.pages.isEmpty {
                        operations
                        ordering
                        Button("Append to PDF as new copy…"){s.appendCopy()}
                        Button("Split before selected pages"){s.splitSelected()}
                        if !s.tabs.isEmpty{
                            Menu("Move selection to"){ForEach(s.tabs){tab in Button(tab.state.name){s.moveSelection(tab.id)}}}
                        }
                        Menu("Combine selected or all"){
                            Button("ID or Medicare • front and back"){s.compose(.card)}
                            Button("Side by side"){s.compose(.pair)}
                            Button("A3 • left then right"){s.compose(.horizontal)}
                            Button("A3 • top then bottom"){s.compose(.vertical)}
                            Button("Stack receipt sections"){s.compose(.receipt)}
                            Button("Contact sheet"){s.compose(.sheet)}
                        }
                    }
                }
            }
            if !s.pages.isEmpty {
                TextField("Select e.g. 1,3-5",text:$range).onSubmit{
                    var picked = Set<Int>()
                    for part in range.split(separator:","){
                        let bounds = part.split(separator:"-",omittingEmptySubsequences:false)
                        guard bounds.count<=2,let a=Int(bounds.first ?? ""),let b=Int(bounds.last ?? ""),a>=1,b>=a,b<=s.pages.count else{s.note="Invalid page range";return}
                        picked.formUnion((a-1)..<b)
                    }
                    s.selection=picked
                }
                ScrollViewReader { proxy in
                    List(selection:$s.selection){
                        ForEach(s.pages.indices,id:\.self){ i in
                            if s.pages.indices.contains(i) {
                                HStack {
                                    Text("\(i+1)")
                                    if let im = try? s.pages[i].render(true) {
                                        Image(decorative:im,scale:1).resizable().scaledToFit().frame(width:85,height:98)
                                    }
                                }.tag(i).contextMenu{
                                    Button("Duplicate page"){var p=s.pages;p.insert(p[i],at:i);s.edit(p,focus:i)}
                                    Button("Split spread"){s.index=i;s.splitSpread()}
                                }
                            }
                        }.onMove { offsets,destination in
                            var list=s.pages;list.move(fromOffsets:offsets,toOffset:destination)
                            s.edit(list,focus:destination == list.count ? destination-1 : destination)
                        }
                    }.onChange(of:s.selection){ids in if ids.count==1, let i=ids.first,s.pages.indices.contains(i){s.index=i}}
                    .onChange(of:s.index){proxy.scrollTo($0)}
                }
            }
            Spacer(minLength:0)
        }.padding(8).frame(width:178)
    }
    @ViewBuilder var operations:some View{
        Button("Select all"){s.selection=Set(s.pages.indices)}
        Button("Save selection as PDF…"){s.save(0,UserDefaults.standard.object(forKey:"ocr") as? Bool ?? true,false,0.9,only:s.chosen)}
        Button("Duplicate selection"){var p=s.pages;p.insert(contentsOf:s.chosen.map{s.pages[$0]},at:s.index+1);s.edit(p,focus:s.index+1)}
        Button("Delete selection"){let indices=Set(s.chosen);s.arrange(s.pages.indices.filter{!indices.contains($0)})}
        Button("Rotate selection"){s.selected{$0.turns=($0.turns+1)%4;$0.crop=CGRect(x:0,y:0,width:1,height:1)}}
        Button("Copy current crop to selection"){let c=s.pages[s.index].crop;s.selected{$0.crop=c}}
        Button("Split spread"){s.splitSpread()}
        Button("Insert blank page before current"){
            do {
                let c=try canvas(1240,1754)
                guard let im=c.makeImage() else{return}
                var p=s.pages;p.insert(try storeImage(im,dpi:150,in:s.temp),at:s.index);s.edit(p,focus:s.index)
            }catch{s.note=error.localizedDescription}
        }
    }
    @ViewBuilder var ordering:some View{
        Divider()
        Button("Reverse pages"){s.arrange(Array(s.pages.indices.reversed()))}
        Button("Odd pages then even"){s.arrange(s.pages.indices.filter{$0%2==0}+s.pages.indices.filter{$0%2==1})}
        Button("Manual duplex • interleave halves"){s.duplex(reverse:false)}
        Button("Manual duplex • reverse backs first"){s.duplex(reverse:true)}
    }
}

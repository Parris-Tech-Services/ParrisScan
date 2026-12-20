import SwiftUI
import UniformTypeIdentifiers

struct Profile:Codable,Identifiable {
    var name:String
    var dpi:Int
    var size:Int
    var mode:Int
    var format:Int
    var ocr:Bool
    var quality:Double
    var id:String{name}
    var valid:Bool{!name.isEmpty && (75...600).contains(dpi) && dims.indices.contains(size) && modes.indices.contains(mode) && formats.indices.contains(format) && (0.5...1).contains(quality)}
    init(_ label:String,_ res:Int=300,_ paper:Int=0,_ colour:Int=0,_ kind:Int=0,_ read:Bool=true,_ compression:Double=0.88){
        name=label;dpi=res;size=paper;mode=colour;format=kind;ocr=read;quality=compression
    }
    static let builtins = [
        Profile("Receipt",300,4,1),Profile("ID card",600,8),Profile("Invoice",300,0,1),
        Profile("Passport",400,9),Profile("Business card",600,10),Profile("Handwritten notes",400),
        Profile("Newspaper",400,4,1),Profile("Quick proof",150,0,1,1,false,0.7),
        Profile("Small PDF",150,0,1,0,true,0.52),Profile("Email PDF",200,0,0,0,true,0.65),
        Profile("Print PDF",400,0,0,0,true,0.98),Profile("Archive PNG",600,0,0,2,false,1)
    ]
}

extension Screen {
    var customProfiles:[Profile] {((try? JSONDecoder().decode([Profile].self,from:profiles)) ?? []).filter{$0.valid}}
    func use(_ p:Profile){dpi=p.dpi;size=p.size;mode=p.mode;format=p.format;ocr=p.ocr;quality=p.quality}
    var profilesMenu:some View{
        Menu("Profiles"){
            ForEach(customProfiles){p in Button(p.name){use(p)}}
            Divider()
            ForEach(Profile.builtins){p in Button(p.name){use(p)}}
            Divider()
            Button("Save current profile…"){
                let a=NSAlert(),field=NSTextField(frame:NSRect(x:0,y:0,width:260,height:24))
                a.messageText="Profile name";a.accessoryView=field;a.addButton(withTitle:"Save");a.addButton(withTitle:"Cancel")
                if a.runModal() == .alertFirstButtonReturn,!field.stringValue.isEmpty{
                    let p=Profile(field.stringValue,dpi,size,mode,format,ocr,quality)
                    profiles=(try? JSONEncoder().encode(customProfiles.filter{$0.name != p.name}+[p])) ?? profiles
                }
            }
            Button("Export profiles…"){
                let p=NSSavePanel();p.nameFieldStringValue="Profiles.json"
                if p.runModal() == .OK,let url=p.url{do{try JSONEncoder().encode(customProfiles).write(to:url,options:.atomic)}catch{s.note=error.localizedDescription}}
            }
            Button("Import profiles…"){
                let p=NSOpenPanel();p.allowedContentTypes=[.json]
                if p.runModal() == .OK,let url=p.url{
                    do {
                        let list=try JSONDecoder().decode([Profile].self,from:Data(contentsOf:url))
                        guard list.allSatisfy({$0.valid}) else{throw Problem("Invalid profile")}
                        var merged=customProfiles
                        for item in list {merged.removeAll{$0.name==item.name};merged.append(item)}
                        profiles=try JSONEncoder().encode(merged)
                    }catch{s.note=error.localizedDescription}
                }
            }
        }
    }
}

struct BatchSettings:View {
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @AppStorage("dpi") var resolution=300
    var body:some View {
        Form{
            Stepper("Custom resolution  \(resolution) dpi",value:$resolution,in:75...600)
            Toggle("Use custom scan area from glass corner",isOn:$s.custom)
            if s.custom{
                Stepper("Width  \(s.mmWidth) mm",value:$s.mmWidth,in:10...216)
                Stepper("Height  \(s.mmHeight) mm",value:$s.mmHeight,in:10...297)
            }
            Toggle("Rotate new pages to landscape",isOn:$s.landscape)
            Picker("Between sheets",selection:$s.between){
                Text("Wait for Scan").tag(0)
                Text("Ask before scanning").tag(1)
                Text("Timed countdown").tag(2)
            }
            Stepper("Change sheet delay  \(s.delay) seconds",value:$s.delay,in:3...180)
            Toggle("Play a sound after each scan",isOn:$s.sound)
            Toggle("Save at requested page count",isOn:$s.autoSave)
            Text("Timed scanning requires a fixed page count. Pause between pages to stop the timer. Automatic save uses the current file and folder settings.").fixedSize(horizontal:false,vertical:true)
            Button("Done"){dismiss()}.keyboardShortcut(.defaultAction)
        }.padding().frame(width:490)
    }
}

extension Studio {
    func afterScan(_ dpi:Int,_ size:Int,_ mode:Int){
        if sound {NSSound(named:"Glass")?.play()}
        if target>0 && pages.count>=target {
            if autoSave {
                let d=UserDefaults.standard
                save(d.integer(forKey:"format"),d.object(forKey:"ocr") as? Bool ?? true,split,d.object(forKey:"quality") as? Double ?? 0.88)
            }
            return
        }
        if between==1 {
            let a=NSAlert()
            a.messageText="Replace the sheet for page \(pages.count+1)"
            a.addButton(withTitle:"Scan next");a.addButton(withTitle:"Stop and review")
            if a.runModal() == .alertFirstButtonReturn {scan(dpi,size,mode)}
        } else if between==2 && target>0 {
            remaining=delay
            paused=false
            busy="Replace the sheet • \(remaining) seconds"
            timer=Timer.scheduledTimer(withTimeInterval:1,repeats:true){ [weak self] timer in
                guard let self=self else{timer.invalidate();return}
                if self.paused{return}
                self.remaining-=1
                self.busy="Next page in \(self.remaining) seconds"
                if self.remaining<=0 {
                    self.stopTimer()
                    self.scan(dpi,size,mode)
                }
            }
        }
    }
    func stopTimer(){timer?.invalidate();timer=nil;busy="";note="Ready to review."}
}

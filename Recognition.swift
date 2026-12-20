import SwiftUI
import Vision
import UniformTypeIdentifiers

struct Recognition {
    var lines = [String]()
    var scores = [Float]()
    var codes = [String]()
    var text:String {lines.joined(separator:"\n")}
    static var languages:[String] { (try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? [] }
    static func perform(_ page:Page, languages:[String], automatic:Bool) throws -> Recognition {
        let request=VNRecognizeTextRequest(), codes=VNDetectBarcodesRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage=automatic
        if !languages.isEmpty {request.recognitionLanguages=languages}
        try VNImageRequestHandler(cgImage:page.render()).perform([request,codes])
        var output=Recognition()
        for box in request.results ?? [] {
            guard let c=box.topCandidates(1).first else {continue}
            output.lines.append(c.string)
            output.scores.append(c.confidence)
        }
        output.codes=(codes.results ?? []).compactMap{$0.payloadStringValue}
        return output
    }
}

struct Fields {
    let text:String
    func matches(_ pattern:String)->[String]{
        guard let regex=try? NSRegularExpression(pattern:pattern,options:[.caseInsensitive,.anchorsMatchLines]) else{return []}
        return regex.matches(in:text,range:NSRange(text.startIndex...,in:text)).compactMap{m in
            guard let r=Range(m.range,in:text) else{return nil}
            return String(text[r])
        }
    }
    var kind:String {
        for (name,words) in [("Bank statement","opening balance|closing balance|account statement"),("ID","passport|driver.s licen[cs]e|medicare card"),("Invoice","invoice"),("Receipt","receipt|eftpos|change due"),("Letter","dear |yours sincerely|kind regards")]{
            if !matches(words).isEmpty{return name}
        }
        return "Document"
    }
    var entries:[(String,String)] {
        var output=[("Type",kind)]
        let patterns = [
          ("ABN",#"\b\d{2} ?\d{3} ?\d{3} ?\d{3}\b"#),
          ("Invoice",#"\binvoice[ \t]*(?:no\.?|number|#|id)?[ \t:#-]*[a-z_-]*\d[\w-]*"#),
          ("Invoice date",#"^.*invoice date.*$"#),
          ("Due",#"^.*due date.*$"#),
          ("Total",#"^.*\b(?:total|gst|amount due)\b.*$"#),
          ("Amount",#"(?:AUD|USD|[$£€])[ \t]*\d[\d,]*(?:\.\d{2})?"#),
          ("Sensitive?",#"\b(?:\d[ -]?){13,19}\b|^.*(?:tax file number|passport no|medicare no|bsb).*$"#)]
        for (key,pattern) in patterns {output += matches(pattern).map{(key,$0)}}
        let types:NSTextCheckingResult.CheckingType=[.phoneNumber,.link,.date]
        if let d=try? NSDataDetector(types:types.rawValue){
            for result in d.matches(in:text,range:NSRange(text.startIndex...,in:text)){
                guard let r=Range(result.range,in:text) else{continue}
                let key=result.resultType == .phoneNumber ? "Phone" : result.resultType == .date ? "Date" : result.url?.scheme=="mailto" ? "Email" : "Link"
                output.append((key,String(text[r])))
            }
        }
        return output
    }
    var suggested:String{
        let key=entries.first{$0.0=="Invoice"}?.1 ?? String(text.split(separator:"\n").first ?? "").prefix(52).description
        return ([kind,key].joined(separator:" - ")).components(separatedBy:CharacterSet(charactersIn:"/:\n")).joined(separator:" ")
    }
    var csv:String{
        func quote(_ s:String)->String{
            let safe = "=+-@".contains(s.trimmingCharacters(in:.whitespacesAndNewlines).first ?? " ") ? "'"+s : s
            return "\""+safe.replacingOccurrences(of:"\"",with:"\"\"")+"\""
        }
        return "Field,Value\r\n"+entries.map{quote($0.0)+","+quote($0.1)}.joined(separator:"\r\n")
    }
}

func encodedText(_ text:String,_ ext:String) throws -> Data{
    let rich=NSAttributedString(string:text)
    let formats:[String:NSAttributedString.DocumentType]=["docx":.officeOpenXML,"rtf":.rtf,"html":.html]
    if let type=formats[ext]{return try rich.data(from:NSRange(location:0,length:rich.length),documentAttributes:[.documentType:type])}
    if ext=="csv"{return Data(Fields(text:text).csv.utf8)}
    return Data(text.utf8)
}

struct TextReview:View{
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @AppStorage("languages") var languages=""
    @AppStorage("autoLanguage") var auto=true
    @State var output=[Recognition]()
    @State var text=""
    @State var query=""
    @State var message="Read the current crop or the whole document."
    @State var running=false
    @State var tab=0
    @State var first=0
    func run(_ all:Bool){
        running=true
        let pages=all ? s.pages : [s.pages[s.index]]
        first=all ? 0 : s.index
        let langs=languages.split(separator:",").map(String.init),automatic=auto
        DispatchQueue.global(qos:.utility).async{
            do{
                let results=try pages.map{p in try autoreleasepool{try Recognition.perform(p,languages:langs,automatic:automatic)}}
                DispatchQueue.main.async{
                    output=results
                    text=results.map{$0.text}.joined(separator:"\n\n")
                    tab=0;running=false;message="Text edits apply to text exports only. Check detected fields before use."
                }
            }catch{DispatchQueue.main.async{running=false;message=error.localizedDescription}}
        }
    }
    func save(_ ext:String){
        let p=NSSavePanel()
        p.nameFieldStringValue=s.name+"."+ext
        if p.runModal() == .OK,let url=p.url {
            do{try encodedText(text,ext).write(to:url,options:.atomic);message="Saved "+url.lastPathComponent}
            catch{message=error.localizedDescription}
        }
    }
    var body:some View{
        VStack(alignment:.leading){
            HStack{
                Button("Read current crop"){run(false)}
                Button("Read all pages"){run(true)}
                Toggle("Auto language",isOn:$auto)
                Menu(languages.isEmpty ? "Languages" : languages){
                    ForEach(Recognition.languages,id:\.self){code in
                        Toggle(code,isOn:Binding(get:{languages.split(separator:",").contains(Substring(code))},set:{yes in
                            var list=languages.split(separator:",").map(String.init).filter{$0 != code}
                            if yes {list.append(code)}
                            languages=list.joined(separator:",")
                        }))
                    }
                }
            }
            Picker("Review",selection:$tab){
                Text("Edit text").tag(0);Text("Search original OCR").tag(1);Text("Fields and codes").tag(2)
            }.pickerStyle(.segmented)
            if tab==0 {TextEditor(text:$text)}
            if tab==1{
                TextField("Search all recognised lines",text:$query)
                List{
                    ForEach(output.indices,id:\.self){i in
                        ForEach(output[i].lines.indices,id:\.self){j in
                            let line=output[i].lines[j],score=output[i].scores[j]
                            if query.isEmpty || line.localizedCaseInsensitiveContains(query) {
                                Text("p. \(first+i+1)  \(Int(score*100))%   \(line)").foregroundColor(score<0.8 ? .orange:.primary)
                            }
                        }
                    }
                }
            }
            if tab==2 {
                ScrollView{Text((Fields(text:text).entries.map{$0.0+"  "+$0.1}+output.flatMap{$0.codes}).joined(separator:"\n")).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:.infinity)
            }
            if running {ProgressView().controlSize(.small)}
            Text(message).font(.callout)
            HStack{
                Button("Copy"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string)}
                Button("Use suggested filename"){s.name=Fields(text:text).suggested}
                Menu("Export…"){ForEach(["docx","txt","rtf","csv","html","md"],id:\.self){ext in Button(ext=="csv" ? "Fields CSV":ext.uppercased()){save(ext)}}}
                Button("Done"){dismiss()}
            }
        }.disabled(running).padding().frame(width:720,height:530)
    }
}

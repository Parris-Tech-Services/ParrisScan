import SwiftUI
import CoreText

struct Mark {
    enum Tool:String,CaseIterable {case pen="Pen",signature="Sign",highlighter="Highlight",text="Text",mask="Black out",erase="White out"}
    var tool:Tool
    var points:[CGPoint]
    var text:String
    var width:Double
    func draw(_ c:CGContext,_ size:CGSize){
        guard let a=points.first,let b=points.last else{return}
        func point(_ p:CGPoint)->CGPoint{CGPoint(x:p.x*size.width,y:(1-p.y)*size.height)}
        let start=point(a),end=point(b)
        let rect=CGRect(x:start.x,y:start.y,width:end.x-start.x,height:end.y-start.y).standardized.integral
        c.saveGState()
        defer{c.restoreGState()}
        switch tool{
        case .pen,.signature:
            c.setLineWidth(width*size.width/600)
            c.setStrokeColor(red:0.03,green:0.1,blue:0.45,alpha:1)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.addLines(between:points.map(point));c.strokePath()
        case .text:
            let f=CTFontCreateWithName("Helvetica" as CFString,size.width*width/130,nil)
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[.font:f]))
            c.textMatrix = .identity
            c.textPosition=start
            c.setTextDrawingMode(.fill)
            CTLineDraw(line,c)
        case .highlighter,.mask,.erase:
            if tool == .highlighter {c.setFillColor(red:1,green:0.88,blue:0,alpha:0.45)}
            else{c.setShouldAntialias(false);c.setFillColor(gray:tool == .mask ? 0:1,alpha:1)}
            c.fill(rect)
        }
    }
}

func marked(_ im:CGImage,_ marks:[Mark])throws->CGImage{
    let c=try canvas(im.width,im.height)
    let size=CGSize(width:im.width,height:im.height)
    c.draw(im,in:CGRect(origin:.zero,size:size))
    for mark in marks{mark.draw(c,size)}
    guard let result=c.makeImage() else{throw Problem("Cannot draw on this page")}
    return result
}

struct Markup:View{
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @State var tool=Mark.Tool.pen
    @State var text=""
    @State var width=3.0
    @State var marks=[Mark]()
    @State var line=[CGPoint]()
    @State var image:CGImage?
    @State var message="Apply flattens marks on a new page image. Undo and recovery may retain originals."
    var draft:[Mark]{line.isEmpty ? marks:marks+[Mark(tool:tool,points:line,text:text,width:width)]}
    var body:some View{
        VStack{
            Picker("Tool",selection:$tool){ForEach(Mark.Tool.allCases,id:\.self){t in Text(t.rawValue).tag(t)}}.pickerStyle(.segmented)
            HStack{
                TextField("Text to place",text:$text).disabled(tool != .text)
                Text("Size");Slider(value:$width,in:1...12)
                Button("Undo"){marks.removeLast()}.disabled(marks.isEmpty)
            }
            if let source=image,let im=try? marked(source,draft){
                let factor=min(750/CGFloat(im.width),450/CGFloat(im.height))
                let w=CGFloat(im.width)*factor,h=CGFloat(im.height)*factor
                Image(decorative:im,scale:1).resizable().frame(width:w,height:h)
                    .gesture(DragGesture(minimumDistance:0).onChanged{v in
                        line.append(CGPoint(x:min(1,max(0,v.location.x/w)),y:min(1,max(0,v.location.y/h))))
                    }.onEnded{_ in marks=draft;line=[]})
            }
            Text(message).font(.caption)
            HStack{
                Button("Cancel"){dismiss()}
                Button("Apply to page"){
                    do{
                        let p=s.pages[s.index]
                        let result=try marked(p.render(),marks)
                        s.pages[s.index]=try storeImage(result,dpi:p.dpi,in:s.temp)
                        dismiss()
                    }catch{message=error.localizedDescription}
                }.disabled(marks.isEmpty)
            }
        }.padding().frame(width:810,height:615).onAppear{image=try? s.pages[s.index].render(true)}
    }
}

import SwiftUI

struct Region:Codable,Hashable {
    var x=0.0,y=0.0,w=1.0,h=1.0
    init(){}
    init(_ r:CGRect){x=r.minX;y=r.minY;w=r.width;h=r.height}
    var rect:CGRect{CGRect(x:x,y:y,width:w,height:h)}
    var valid:Bool{x>=0 && y>=0 && w>=0.005 && h>=0.005 && x+w<=1.0001 && y+h<=1.0001}
    func apply(_ p:Page)->Page{
        var page=p
        page.crop=CGRect(x:p.crop.minX+x*p.crop.width,y:p.crop.minY+y*p.crop.height,width:w*p.crop.width,height:h*p.crop.height)
        return page
    }
}

struct RegionPanel:View {
    @ObservedObject var s:Studio
    let page:Page
    let proof:Bool
    @Environment(\.dismiss) var dismiss
    @State var current=Region()
    @State var areas=[Region]()
    @State var start:CGPoint?
    @State var image:CGImage?
    @AppStorage("lastRegions") var last=Data()
    @State var message="Drag a rectangle, or enter millimetres."
    func field(_ label:String,_ binding:Binding<Double>,_ span:Double)->some View{
        let value=Binding<Double>(get:{binding.wrappedValue*span},set:{binding.wrappedValue=min(1,max(0,$0/span))})
        return HStack{Text(label);Spacer();TextField("",value:value,format:.number.precision(.fractionLength(1))).frame(width:85)}
    }
    func handles(_ w:CGFloat,_ h:CGFloat)->some View{
        ZStack(alignment:.topLeading){
            ForEach(0..<4,id:\.self){n in
                let left=n%2==0,top=n<2
                let r=current.rect
                Circle().fill(.blue).frame(width:12,height:12)
                    .position(x:w*(left ? r.minX:r.maxX),y:h*(top ? r.minY:r.maxY))
                    .gesture(DragGesture(coordinateSpace:.named("regions")).onChanged{v in
                        let px=min(1,max(0,v.location.x/w)),py=min(1,max(0,v.location.y/h))
                        let x=left ? min(px,r.maxX-0.01) : r.minX
                        let y=top ? min(py,r.maxY-0.01) : r.minY
                        current=Region(CGRect(x:x,y:y,width:(left ? r.maxX:max(px,x+0.01))-x,height:(top ? r.maxY:max(py,y+0.01))-y))
                    })
            }
        }.frame(width:w,height:h)
    }
    func outline(_ r:Region,_ w:CGFloat,_ h:CGFloat,_ colour:Color)->some View{
        Rectangle().stroke(colour,lineWidth:2).frame(width:r.w*w,height:r.h*h).offset(x:r.x*w,y:r.y*h).allowsHitTesting(false)
    }
    func stage(_ im:CGImage)->some View{
        let scale=min(516/Double(im.width),505/Double(im.height))
        let w=Double(im.width)*scale,h=Double(im.height)*scale
        return ZStack(alignment:.topLeading){
            Image(decorative:im,scale:1).resizable().frame(width:w,height:h)
                .gesture(DragGesture().onChanged{v in
                    let a=v.startLocation,b=v.location
                    let rect=CGRect(x:a.x/w,y:a.y/h,width:(b.x-a.x)/w,height:(b.y-a.y)/h).standardized.intersection(CGRect(x:0,y:0,width:1,height:1))
                    if !rect.isNull {current=Region(rect)}
                })
            ForEach(areas.indices,id:\.self){i in outline(areas[i],w,h,.green)}
            outline(current,w,h,.blue)
            handles(w,h)
        }.coordinateSpace(name:"regions")
    }
    var body:some View{
        HStack{
            if let im=image {
                let width=Double(im.width)*25.4/Double(page.dpi),height=Double(im.height)*25.4/Double(page.dpi)
                VStack{
                    Text(String(format:"%.1f × %.1f mm",width,height))
                    stage(im)
                }.frame(width:535)
                VStack(alignment:.leading,spacing:12){
                    Text(proof ? "Scan area":"Extract regions").font(.title2.bold())
                    Text(message).font(.caption)
                    Group{
                        field("Left",$current.x,width)
                        field("Top",$current.y,height)
                        field("Width",$current.w,width)
                        field("Height",$current.h,height)
                    }
                    Button("Add region (\(areas.count))"){areas.append(current);current=Region()}.disabled(!current.valid)
                    Button("Recall last"){areas=(try? JSONDecoder().decode([Region].self,from:last))?.filter{$0.valid} ?? []}
                    Button("Clear"){areas=[];current=Region()}
                    Text("If areas were added, only green rectangles are used. Otherwise use blue.").font(.caption)
                    Button(proof ? "Scan final":"Apply"){
                        let regions=areas.isEmpty ? [current]:areas
                        last=(try? JSONEncoder().encode(regions)) ?? last
                        if proof{
                            s.pendingRegions=regions
                            s.proofPage=nil
                            dismiss()
                            DispatchQueue.main.async{s.scan(s.finalDPI,s.finalSize,s.finalMode)}
                        }else{
                            var updated=s.pages
                            updated.replaceSubrange(s.index...s.index,with:regions.map{$0.apply(page)})
                            s.edit(updated,focus:s.index)
                            dismiss()
                        }
                    }.disabled(areas.isEmpty && !current.valid).keyboardShortcut(.defaultAction)
                    Button("Cancel"){dismiss()}
                }.frame(width:220)
            }else{Text(message);Button("Close"){dismiss()}}
        }.padding().frame(width:820,height:590).onAppear{
            do{image=try page.render()}catch{message=error.localizedDescription}
        }
    }
}

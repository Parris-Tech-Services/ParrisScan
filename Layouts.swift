import SwiftUI
import Vision

enum Layout {
    case sheet, card, pair, horizontal, vertical, receipt
}

func layout(_ pages:[Page],as kind:Layout,in root:URL)throws->Page {
    guard pages.count>=2 else{throw Problem("Select at least two pages.")}
    let sheet=kind == .sheet, vertical=kind == .vertical || kind == .receipt || kind == .card
    let count=sheet || kind == .receipt ? pages.count : 2
    let columns=sheet ? Int(ceil(sqrt(Double(count)))) : vertical ? 1 : 2
    let rows=(count+columns-1)/columns
    let width=kind == .horizontal ? 4960:2480
    let height=kind == .vertical ? 7016:kind == .receipt ? min(15000,3508*count):3508
    let c=try canvas(width,height)
    let cellWidth=CGFloat(width)/CGFloat(columns),cellHeight=CGFloat(height)/CGFloat(rows)
    for i in 0..<count{
        try autoreleasepool {
            let image=try pages[i].render()
            let w=CGFloat(image.width),h=CGFloat(image.height)
            let gap:CGFloat=sheet ? 35:0
            var factor=min((cellWidth-gap)/w,(cellHeight-gap)/h)
            if kind == .card{factor=min(factor,300/Double(pages[i].dpi))}
            let x=CGFloat(i%columns)*cellWidth+(cellWidth-w*factor)/2
            let y=CGFloat(rows-1-i/columns)*cellHeight+(cellHeight-h*factor)/2
            c.draw(image,in:CGRect(x:x,y:y,width:w*factor,height:h*factor))
        }
    }
    guard let result=c.makeImage() else{throw Problem("Composition failed")}
    return try storeImage(result,dpi:300,in:root)
}

extension Studio{
    func compose(_ kind:Layout){
        let indices=chosen.count>1 ? chosen : Array(pages.indices)
        let root=temp
        process{pages,_ in
            let page=try layout(indices.map{pages[$0]},as:kind,in:root)
            return ([page]+pages,"Combined page inserted first. Save selection to export just this page.")
        }
    }
    func correctGeometry(_ perspective:Bool){
        let folder=temp
        process{pages,i in
            var result=pages
            let image=try pages[i].render()
            let request=VNDetectRectanglesRequest()
            request.maximumObservations=1
            request.minimumAspectRatio=0.15
            request.minimumConfidence=0.6
            try VNImageRequestHandler(cgImage:image).perform([request])
            guard let box=request.results?.first else{throw Problem("No clear edges detected. Try manual tilt.")}
            let src=CIImage(cgImage:image)
            func point(_ p:CGPoint)->CIVector{CIVector(x:p.x*src.extent.width,y:p.y*src.extent.height)}
            let output:CIImage
            if perspective{
                output=src.applyingFilter("CIPerspectiveCorrection",parameters:["inputTopLeft":point(box.topLeft),"inputTopRight":point(box.topRight),"inputBottomRight":point(box.bottomRight),"inputBottomLeft":point(box.bottomLeft)])
            }else{
                let left=point(box.topLeft),right=point(box.topRight)
                let angle=atan2(right.y-left.y,right.x-left.x)
                output=src.applyingFilter("CIStraightenFilter",parameters:["inputAngle":-angle])
            }
            guard output.extent.width<=12000,output.extent.height<=12000,let final=context.createCGImage(output,from:output.extent) else{throw Problem("Invalid perspective.")}
            result[i]=try storeImage(final,dpi:pages[i].dpi,in:folder)
            return (result,"Review the detected edges. Undo with Pages if needed.")
        }
    }
}

struct Inspect:View{
    let page:Page
    let compare:Page?
    @State var zoom=1.0
    @State var grid=false
    @State var image:CGImage?
    @State var other:CGImage?
    @State var histogram=[Double]()
    @Environment(\.dismiss) var dismiss
    var body:some View{
        VStack{
            HStack{
                Button("Fit"){zoom=0}
                Button("Actual pixels"){zoom=1}
                Button("Magnify"){zoom=3}
                Slider(value:$zoom,in:0...5)
                Toggle("Grid",isOn:$grid)
                Button("Done"){dismiss()}
            }
            if let im=image{
                Text("\(im.width) × \(im.height) px • \(page.dpi) dpi • \(Int(Double(im.width)*25.4/Double(page.dpi))) × \(Int(Double(im.height)*25.4/Double(page.dpi))) mm")
                GeometryReader{geo in
                    ScrollView([.vertical,.horizontal]){
                        HStack{
                            panel(im,geo.size)
                            if let second=other{panel(second,geo.size)}
                        }
                    }
                }
                HStack(alignment:.bottom,spacing:1){
                    ForEach(histogram.indices,id:\.self){i in Rectangle().fill(Color(white:Double(i)/64)).frame(height:histogram[i]*50)}
                }.frame(height:50)
            }else{ProgressView()}
        }.padding().frame(width:840,height:590).onAppear{
            image=try? page.render()
            other=try? compare?.render()
            if let im=image,let c=try? canvas(256,256){
                c.draw(im,in:CGRect(x:0,y:0,width:256,height:256))
                let d=c.data!.assumingMemoryBound(to:UInt8.self)
                var bins=Array(repeating:0.0,count:64)
                for y in 0..<256{for x in 0..<256{
                    let k=y*c.bytesPerRow+4*x
                    bins[(Int(d[k])+Int(d[k+1])+Int(d[k+2]))/12]+=1
                }}
                histogram=bins.map{log(1+$0)/log(1+(bins.max() ?? 1))}
            }
        }
    }
    func panel(_ im:CGImage,_ size:CGSize)->some View{
        let scale=zoom==0 ? min((size.width/(other==nil ? 1:2)-8)/CGFloat(im.width),size.height/CGFloat(im.height)) : zoom/(NSScreen.main?.backingScaleFactor ?? 1)
        return Image(decorative:im,scale:1).resizable().frame(width:CGFloat(im.width)*scale,height:CGFloat(im.height)*scale)
            .overlay{if grid{Canvas{context,size in
                var path=Path()
                for n in 1..<10{
                    let x=size.width*CGFloat(n)/10,y=size.height*CGFloat(n)/10
                    path.move(to:CGPoint(x:x,y:0));path.addLine(to:CGPoint(x:x,y:size.height))
                    path.move(to:CGPoint(x:0,y:y));path.addLine(to:CGPoint(x:size.width,y:y))
                }
                context.stroke(path,with:.color(.blue.opacity(0.5)),lineWidth:1)
            }}}
    }
}

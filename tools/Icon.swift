import AppKit

let target=URL(fileURLWithPath:CommandLine.arguments[1])
for length in [16,32,128,256,512] {
    for factor in [1,2] {
        let size=length*factor
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(size)/100,y:CGFloat(size)/100)
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat)->NSBezierPath{
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
        }
        let navy=NSColor(srgbRed:0.04,green:0.10,blue:0.29,alpha:1)
        let sky=NSColor(srgbRed:0.12,green:0.54,blue:0.97,alpha:1)
        NSGradient(starting:navy,ending:sky)!.draw(in:rect(6,6,88,88,21),angle:65)
        NSColor.white.setFill()
        rect(30,24,40,54,5).fill()
        navy.setFill()
        for y in [65,58,51]{rect(36,CGFloat(y),y==51 ? 17:28,2.6,1).fill()}
        rect(19,22,62,18,6).fill()
        NSColor(srgbRed:0.18,green:1,blue:0.82,alpha:1).setFill()
        rect(17,39,66,4,2).fill()
        rect(68,28,5,5,2.5).fill()
        NSGraphicsContext.current=nil
        let filename="icon_\(length)x\(length)"+(factor==2 ? "@2x":"")+".png"
        try rep.representation(using:.png,properties:[:])!.write(to:target.appendingPathComponent(filename))
    }
}

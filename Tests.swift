import AppKit
import PDFKit

func verify() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let c=try canvas(800,600)
    c.setFillColor(gray:0,alpha:1); c.fill(CGRect(x:10,y:10,width:120,height:60))
    let p=try storeImage(c.makeImage()!,dpi:150,in:root)
    var b=p;b.turns=1;b.mode=2
    let pdf=try export([p,b],root,"Example",0,true,false,0.9)[0]
    precondition(PDFDocument(url:pdf)?.pageCount==2)
    for i in 1...3{let images=try export([p,b],root,"Example",i,false,false,0.9);precondition(images.count==2)}
    let pages=try readPages([pdf,pdf,p.url],into:root)
    precondition(pages.count==5)
    let st=Studio();st.temp=root
    st.edit([p,b,p,b]);st.duplex(reverse:true)
    precondition(st.pages.map{$0.turns} == [0,1,1,0])
    st.splitSpread()
    precondition(st.pages.count==5 && st.pages[1].crop.minX==0.5)
    st.history(false);precondition(st.pages.count==4)
    st.history(true);precondition(st.pages.count==5)
    st.edit([]);st.history(false);precondition(st.pages.count==5)
    st.selection=[1,3];st.selected{$0.mode=1}
    let recovered=try Session.load(root)
    precondition(recovered.pages.count==5 && recovered.pages[3].mode==1)
    print("Synthetic document tests passed")
}

import SwiftUI
import ImageCaptureCore

struct DeviceInfo:Identifiable,Hashable {
    let id:String
    let name:String
    let transport:String
    let driver:String
    let capabilities:String
}

final class Discovery:NSObject,ObservableObject,ICDeviceBrowserDelegate {
    @Published var list=[DeviceInfo]()
    @Published var selection=UserDefaults.standard.string(forKey:"preferredDevice") ?? "" {
        didSet{UserDefaults.standard.set(selection,forKey:"preferredDevice")}
    }
    private var browser:ICDeviceBrowser?
    var selected:DeviceInfo?{list.first{$0.id==selection}}
    func refresh(){
        browser?.delegate=nil
        browser?.stop()
        list=[]
        let b=ICDeviceBrowser()
        b.delegate=self
        let locations = ICDeviceLocationTypeMask.local.rawValue | ICDeviceLocationTypeMask.remote.rawValue
        b.browsedDeviceTypeMask = ICDeviceTypeMask(rawValue:ICDeviceTypeMask.scanner.rawValue | locations)!
        browser=b
        b.start()
    }
    func update(_ items:[DeviceInfo]){
        list=items
        if selection.isEmpty {
            selection=items.first{$0.name.contains("MG30")}?.id ?? (items.count==1 ? items[0].id:"")
        }
    }
    func deviceBrowser(_ browser:ICDeviceBrowser,didAdd device:ICDevice,moreComing:Bool){
        guard let d=device as? ICScannerDevice,let id=d.uuidString ?? d.name else{return}
        let item=DeviceInfo(id:id,name:d.name ?? "Scanner",transport:d.transportType ?? "Unknown",
                            driver:(d.modulePath as NSString).lastPathComponent+" "+(d.moduleVersion ?? ""),
                            capabilities:d.capabilities.map{String(describing:$0)}.joined(separator:", "))
        update(list.filter{$0.id != id}+[item])
    }
    func deviceBrowser(_ browser:ICDeviceBrowser,didRemove device:ICDevice,moreGoing:Bool){
        if let id=device.uuidString ?? device.name {list.removeAll{$0.id==id}}
    }
}

struct ScannerBar:View {
    @ObservedObject var devices:Discovery
    @ObservedObject var s:Studio
    @State var details=false
    var body:some View{
        VStack(alignment:.leading){
            HStack{
                Circle().fill(devices.selected==nil ? Color.orange:Color.green).frame(width:9,height:9)
                Picker("Scanner",selection:$devices.selection){
                    if devices.selected==nil{Text("Offline • select scanner").tag(devices.selection)}
                    ForEach(devices.list){d in Text(d.name).tag(d.id)}
                }.labelsHidden()
                Button{devices.refresh()}label:{Image(systemName:"arrow.clockwise")}.help("Refresh scanners")
                Button{details=true}label:{Image(systemName:"info.circle")}.help("Scanner details")
            }
            Text(devices.selected == nil ? "Check power and USB or network access." : "Flatbed • "+(devices.selected?.transport ?? "")).font(.caption)
        }.sheet(isPresented:$details){
            VStack(alignment:.leading,spacing:12){
                Text(devices.selected?.name ?? "Scanner offline").font(.title2.bold())
                Text(devices.selected?.driver ?? "No driver reported")
                Text(devices.selected?.capabilities ?? "").lineLimit(5)
                Text("For busy scanners, finish the other scan and close its session. Check USB or the local network, then refresh. Restart the scanner only when idle. A green indicator means discovered, not necessarily ready.")
                Stepper("Scan timeout  \(s.timeout) seconds",value:$s.timeout,in:60...900,step:30)
                Toggle("Retry a busy connection once before capture",isOn:$s.retry)
                HStack{Button("Refresh"){devices.refresh()};Button("Done"){details=false}}
            }.padding().frame(width:435)
        }
    }
}

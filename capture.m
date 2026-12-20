#import <Cocoa/Cocoa.h>
#import <ImageCaptureCore/ImageCaptureCore.h>
@interface Scan:NSObject<ICDeviceBrowserDelegate,ICScannerDeviceDelegate>{
 ICDeviceBrowser *browser;
 ICScannerDevice *scanner;
 NSURL *file;
 BOOL started,done,retried; int result; dispatch_source_t stop;
 NSWindow *window;
}
@end
@implementation Scan
-(void)finish:(NSString*)error {
 if(done)return;
 done=YES;
 result=error?1:0;
 if(error)fprintf(stderr,"%s\n",error.UTF8String);
 if(!scanner.hasOpenSession)exit(result);
 [scanner requestCloseSession];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{exit(self->result);});
}
-(void)run{
 NSArray *args=NSProcessInfo.processInfo.arguments;
 if(args.count!=9)exit(2);
 browser=[ICDeviceBrowser new];browser.delegate=self;
 browser.browsedDeviceTypeMask=ICDeviceTypeMaskScanner|ICDeviceLocationTypeMaskLocal|ICDeviceLocationTypeMaskRemote;
 signal(SIGTERM,SIG_IGN);
 stop=dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL,SIGTERM,0,dispatch_get_main_queue());
 dispatch_source_set_event_handler(stop,^{if(self->started)[self->scanner cancelScan]; [self finish:@"Scan cancelled."];});
 dispatch_resume(stop);
 [browser start];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,45*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!self->started)[self finish:@"Check scanner power, connection and availability. Close any other scanning app and try again."];});
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,[args[7] integerValue]*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!self->done){[self->scanner cancelScan];[self finish:@"Scan timed out. Check the scanner and try again."];}});
}
-(void)deviceBrowser:(ICDeviceBrowser*)b didAddDevice:(ICDevice*)d moreComing:(BOOL)m{
 if(scanner || ![(d.UUIDString ?: d.name) isEqual:NSProcessInfo.processInfo.arguments[6]])return;
 NSLog(@"found");scanner=(ICScannerDevice*)d;scanner.delegate=self;[scanner requestOpenSession];
}
-(void)deviceBrowser:(ICDeviceBrowser*)b didRemoveDevice:(ICDevice*)d moreGoing:(BOOL)m{[self didRemoveDevice:d];}
-(void)didRemoveDevice:(ICDevice*)d{if(d==scanner)[self finish:@"Scanner disconnected."];}
-(void)device:(ICDevice*)d didCloseSessionWithError:(NSError*)e{if(done)exit(result);}
-(void)device:(ICDevice*)d didOpenSessionWithError:(NSError*)e{if(!e)return;
 if((uint32_t)e.code==(uint32_t)-47 && !retried && [NSProcessInfo.processInfo.arguments[8] boolValue]){
    retried=YES;
    puts("Scanner busy. Retrying in 4 seconds…");fflush(stdout);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!self->done && !self->started)[self->scanner requestOpenSession];});
 }else [self finish:e.localizedDescription];}
-(void)device:(ICDevice*)d didEncounterError:(NSError*)e{[self finish:e.localizedDescription];}
-(void)device:(ICDevice*)d didReceiveStatusInformation:(NSDictionary*)info{}
-(void)scannerDevice:(ICScannerDevice*)s didSelectFunctionalUnit:(ICScannerFunctionalUnit*)u error:(NSError*)e{
 if(e)[self finish:e.localizedDescription];else [self deviceDidBecomeReady:s];
}
-(void)report {
 if(done)return;
 ICScannerFunctionalUnit *u=scanner.selectedFunctionalUnit;
 if(u.scanInProgress){printf("Scanning %.0f%%\n",u.scanProgressPercentDone);fflush(stdout);}
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{[self report];});
}
-(void)deviceDidBecomeReady:(ICDevice*)d{
 if(started||done)return;
 ICScannerFunctionalUnit *u=scanner.selectedFunctionalUnit;
 if(!u)return;
 if(u.type!=ICScannerFunctionalUnitTypeFlatbed){
    if([scanner.availableFunctionalUnitTypes containsObject:@(ICScannerFunctionalUnitTypeFlatbed)]) [scanner requestSelectFunctionalUnit:ICScannerFunctionalUnitTypeFlatbed];
    else [self finish:@"Select a scanner with a flatbed."];
    return;
 }
 started=YES;
 u.measurementUnit=ICScannerMeasurementUnitInches;
 u.pixelDataType=ICScannerPixelDataTypeRGB;u.bitDepth=ICScannerBitDepth8Bits;
 NSArray *a=NSProcessInfo.processInfo.arguments;
 NSUInteger dpi=[a[2] integerValue];
 NSLog(@"Units %@ resolutions %@",scanner.availableFunctionalUnitTypes,u.supportedResolutions);
 if(![u.supportedResolutions containsIndex:dpi]){[self finish:@"Unsupported resolution. Try 300 dpi."];return;}
 u.resolution=dpi;
 u.scanArea=(ICRect){{0,0},{MIN([a[3] doubleValue]/25.4,u.physicalSize.width),MIN([a[4] doubleValue]/25.4,u.physicalSize.height)}};
 scanner.transferMode=ICScannerTransferModeFileBased;
 scanner.downloadsDirectory=[NSURL fileURLWithPath:a[1] isDirectory:YES];
 scanner.documentName=a[5];
 scanner.documentUTI=@"public.jpeg";
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!self->done){[self->scanner requestScan];[self report];}});
}
-(void)scannerDevice:(ICScannerDevice*)s didScanToURL:(NSURL*)url{file=url;}
-(void)scannerDevice:(ICScannerDevice*)s didCompleteScanWithError:(NSError*)e{
 [self finish:e.localizedDescription?:([NSFileManager.defaultManager fileExistsAtPath:file.path]?nil:@"No file received. Check Desktop access and try again.")];
}
@end
int main(){@autoreleasepool{[NSApplication sharedApplication];Scan * __attribute__((objc_precise_lifetime)) app=[Scan new];[app run];[NSApp run];}return 0;}

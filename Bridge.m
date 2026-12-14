#import "Bridge.h"
// Private CoreGraphics SPI. Resolve dynamically so external display previews
// can still run if Apple removes the virtual display classes.
@protocol DisplayAPI
- (id)initWithWidth:(NSUInteger)w height:(NSUInteger)h refreshRate:(CGFloat)hz;
- (id)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
- (CGDirectDisplayID)displayID;
@end
@implementation PeekSurface {
    id<DisplayAPI> _surface;
}
- (void)disconnect { _surface = nil; }
- (CGDirectDisplayID)number { return _surface.displayID; }
- (instancetype)initWithName:(NSString *)name width:(int)w height:(int)h serial:(int)serial {
    if (!(self = [super init])) return nil;
    @try {
        id desc = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
        id settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
        if (!desc || !settings) return nil;
        [desc setValuesForKeysWithDictionary:@{
            @"name": name, @"vendorID": @0x504B, @"productID": @0x4450, @"serialNum": @(serial),
            @"sizeInMillimeters": [NSValue valueWithSize:NSMakeSize(w/4.,h/4.)],
            @"maxPixelsWide": @(w*2), @"maxPixelsHigh": @(h*2),
            @"queue": dispatch_get_main_queue()
        }];
        id mode = [(id<DisplayAPI>)[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:w height:h refreshRate:60.0];
        if (!mode) return nil;
        [settings setValue:@1 forKey:@"hiDPI"];
        [settings setValue:@[mode] forKey:@"modes"];
        _surface = [(id<DisplayAPI>)[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:desc];
        if (![_surface applySettings:settings] || !_surface.displayID) return nil;
    } @catch (NSException *exception) {
        NSLog(@"Virtual display creation failed: %@", exception.reason);
        return nil;
    }
    return self;
}
@end

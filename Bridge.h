#import <Cocoa/Cocoa.h>
@interface PeekSurface : NSObject
@property(nonatomic,readonly) CGDirectDisplayID number;
- (nullable instancetype)initWithName:(NSString * _Nonnull)name width:(int)width height:(int)height serial:(int)serial;
- (void)disconnect;
@end

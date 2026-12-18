#import "OpenBrowserCEF.h"

@interface EaselColorObserver : NSObject <OpenBrowserPageDelegate>
@property (nonatomic, copy) NSString *background;
@property (nonatomic, copy) NSString *theme;
@end

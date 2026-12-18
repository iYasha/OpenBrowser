#import "include/OpenBrowserCEF.h"

@implementation OpenBrowserPage (OpenBrowserCommands)

- (void)sendOpenBrowserMethod:(NSString *)method params:(NSString *)params
                   completion:(void (^)(NSString *, NSString *))completion {
    static BOOL upstream;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *bundle = [NSBundle bundleForClass:OpenBrowserPage.class].bundlePath;
        upstream = [bundle.lastPathComponent isEqualToString:@"Cra Framework.framework"];
    });
    NSString *domain = @"OpenBrowser.";
    if (upstream && [method hasPrefix:domain]) {
        method = [@"Cra." stringByAppendingString:[method substringFromIndex:domain.length]];
    }
    [self sendDevToolsMethod:method params:params completion:completion];
}

@end

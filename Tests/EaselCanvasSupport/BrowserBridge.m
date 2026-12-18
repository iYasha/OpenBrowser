#import "BrowserBridge.h"

@implementation OpenBrowserPage
@synthesize delegate = _delegate;
@end

@implementation EaselColorObserver
- (instancetype)init {
    if ((self = [super init])) { _background = @""; _theme = @""; }
    return self;
}
- (void)browser:(OpenBrowserPage *)browser didReportBackgroundColor:(NSString *)hex { self.background = hex; }
- (void)browser:(OpenBrowserPage *)browser didReportThemeColor:(NSString *)hex { self.theme = hex; }
- (void)browser:(OpenBrowserPage *)browser didChangeTitle:(NSString *)title {}
- (void)browser:(OpenBrowserPage *)browser didChangeURL:(NSString *)url {}
- (void)browser:(OpenBrowserPage *)browser didChangeLoading:(BOOL)loading canGoBack:(BOOL)back canGoForward:(BOOL)forward {}
- (void)browser:(OpenBrowserPage *)browser didFinishLoadingURL:(NSString *)url title:(NSString *)title statusCode:(NSInteger)code {}
- (void)browserDidClose:(OpenBrowserPage *)browser {}
@end

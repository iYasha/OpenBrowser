// cover: another app's window over a test copy of OpenBrowser's browser window, for scenarios about what OpenBrowser raises (#607).
//   cover <pid>     waits for that process's largest normal window, puts one of its own over it (same frame) and
//                   right above it in the window order, so it stays behind every window that was over OpenBrowser's;
//                   prints "covering <window number>", then waits until killed
//   cover <pid> front
//                   right above the front one of its normal windows instead, so every one of them is behind it (#1411)
//   cover <pid> fullscreen <url> <data directory>
//                   take that display full screen, open the fixture URL on SIGUSR1 and report any Space switch
//   cover <pid> <x,y,w,h>
//                   its window at that frame instead (points from the top left of the visible frame of that
//                   window's display, as openbrowser://debug?littleFrame=), clear of OpenBrowser's window: Slack beside it (#659)
// It is the app a link is clicked in (Slack): once OpenBrowser hands it the front (openbrowser://debug?yieldTo=<its pid>), SIGUSR1
// hands the front back to OpenBrowser, as LaunchServices brings OpenBrowser forward for a link clicked in Slack, before the link
// arrives. macOS lets only the app in front do that. Built by scripts/scenario.sh's `cover` lines.
#import <AppKit/AppKit.h>

@interface CoverDelegate : NSObject <NSWindowDelegate>
@property BOOL quitting;
@property BOOL retriedExit;
@end
@implementation CoverDelegate
- (void)windowDidFailToEnterFullScreen:(NSWindow*)window { [NSApp terminate:nil]; }
- (void)windowDidFailToExitFullScreen:(NSWindow*)window {
  if (self.retriedExit) {
    self.quitting = NO;  // Accept a later SIGTERM once the blocking animation is over.
  } else {
    self.retriedExit = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (window.styleMask & NSWindowStyleMaskFullScreen) [window toggleFullScreen:nil];
    });
  }
  fprintf(stderr, "cover failed to exit full screen\n");
}
- (void)windowDidExitFullScreen:(NSNotification*)note {
  puts("cover exited full screen");
  [NSApp terminate:nil];
}
@end

// The first normal window in the window server's list (front to back).
static NSDictionary* FrontWindow(pid_t pid) {
  NSArray* list = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
  for (NSDictionary* w in list) {
    if ([w[(id)kCGWindowOwnerPID] intValue] == pid && [w[(id)kCGWindowLayer] intValue] == 0) return w;
  }
  return nil;
}

static NSDictionary* LargestWindow(pid_t pid) {
  NSArray* list = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
  NSDictionary* best = nil;
  double bestArea = 0;
  CGRect inFront = CGRectNull;
  for (NSDictionary* w in list) {
    if ([w[(id)kCGWindowOwnerPID] intValue] != pid || [w[(id)kCGWindowLayer] intValue] != 0) continue;
    CGRect r;
    if (!CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)w[(id)kCGWindowBounds], &r)) continue;
    // The drawn shadow (#1068) is a larger window right behind the browser window, round it, and on its own since
    // #1693: the cover goes over the browser window, not between it and its shadow.
    // Its sides reach out alike (CG's y grows down, so the bottom is maxY); a Little Window in front sits anywhere.
    double left = CGRectGetMinX(inFront) - CGRectGetMinX(r), right = CGRectGetMaxX(r) - CGRectGetMaxX(inFront);
    double bottom = CGRectGetMaxY(r) - CGRectGetMaxY(inFront);
    BOOL shadow = !CGRectIsNull(inFront) && CGRectContainsRect(r, inFront) && fabs(left - right) <= 1
        && left >= 20 && left <= 100 && bottom >= 20 && bottom <= 100;
    inFront = r;
    if (shadow) continue;
    if (r.size.width * r.size.height > bestArea) { bestArea = r.size.width * r.size.height; best = w; }
  }
  return best;
}

int main(int argc, const char* argv[]) {
  @autoreleasepool {
    if (argc < 2) { fprintf(stderr, "usage: cover <pid> [front | fullscreen <url> <data directory> | x,y,w,h]\n"); return 2; }
    pid_t pid = atoi(argv[1]);
    BOOL fullscreen = argc > 2 && strcmp(argv[2], "fullscreen") == 0;
    NSURL* url = fullscreen && argc == 5 ? [NSURL URLWithString:@(argv[3])] : nil;
    NSString* data = fullscreen && argc == 5 ? @(argv[4]) : nil;
    if (fullscreen && (!data.length || ![url.host isEqual:@"127.0.0.1"])) return 2;
    NSApplication* app = [NSApplication sharedApplication];
    [app setActivationPolicy:fullscreen ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory];
    NSDictionary* target = nil;
    for (int i = 0; i < 150 && !(target = LargestWindow(pid)); i++) [NSThread sleepForTimeInterval:0.2];
    if (!target) { fprintf(stderr, "cover: no window of pid %d in 30 s\n", pid); return 1; }
    CGRect r;
    CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)target[(id)kCGWindowBounds], &r);
    // Window-server bounds are from the top left of the main display; AppKit's from its bottom left.
    CGFloat mainHeight = NSScreen.screens.firstObject.frame.size.height;
    NSRect frame = NSMakeRect(r.origin.x, mainHeight - r.origin.y - r.size.height, r.size.width, r.size.height);
    BOOL placed = NO;
    BOOL overAll = argc > 2 && strcmp(argv[2], "front") == 0;
    if (argc > 2 && !overAll && !fullscreen) {
      NSArray<NSString*>* n = [@(argv[2]) componentsSeparatedByString:@","];
      if (n.count != 4) { fprintf(stderr, "cover: frame is x,y,w,h\n"); return 2; }
      NSScreen* screen = NSScreen.screens.firstObject;
      for (NSScreen* s in NSScreen.screens) if (NSIntersectsRect(s.frame, frame)) { screen = s; break; }
      NSRect v = screen.visibleFrame;
      frame = NSMakeRect(v.origin.x + n[0].doubleValue, NSMaxY(v) - n[1].doubleValue - n[3].doubleValue,
                         n[2].doubleValue, n[3].doubleValue);
      placed = YES;
    }
    NSWindow* w = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskTitled
                                                backing:NSBackingStoreBuffered defer:NO];
    w.title = @"OpenBrowser Test Cover";
    w.releasedWhenClosed = NO;
    w.backgroundColor = NSColor.windowBackgroundColor;
    [w setFrame:frame display:YES];
    NSInteger number = [(overAll ? FrontWindow(pid) : target)[(id)kCGWindowNumber] integerValue];
    if (placed) [w orderFront:nil];
    else if (!fullscreen) [w orderWindow:NSWindowAbove relativeTo:number];
    signal(SIGUSR1, SIG_IGN);
    dispatch_source_t link = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(link, ^{
      NSRunningApplication* openbrowser = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
      printf("link: active=%d\n", NSApp.isActive ? 1 : 0);
      fflush(stdout);
      if (url) {
        NSURL* bundle = openbrowser.bundleURL;
        if (!NSApp.isActive || !bundle) { fprintf(stderr, "link missed the test copy\n"); return; }
        // A key non-activating panel makes its own NSApp.isActive true too. Observe the front
        // application at the workspace, where only one app has it.
        [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification
            object:nil queue:nil usingBlock:^(NSNotification* change) {
          NSRunningApplication* front = change.userInfo[NSWorkspaceApplicationKey];
          if (front.processIdentifier == getpid()) { puts("cover back in front for the link"); fflush(stdout); }
        }];
        NSWorkspaceOpenConfiguration* config = NSWorkspaceOpenConfiguration.configuration;
        // Only a newly launched copy gets this environment. Exit before AppKit can restore a full-screen window.
        NSMutableDictionary* environment = [@{@"OPENBROWSER_PREWARM": @"1", @"OPENBROWSER_DATA_DIR": data,
                                               @"OPENBROWSER_TEST_BACKGROUND": @"1"} mutableCopy];
        NSString* screen = NSProcessInfo.processInfo.environment[@"OPENBROWSER_TEST_SCREEN"];
        if (screen.length) environment[@"OPENBROWSER_TEST_SCREEN"] = screen;
        config.environment = environment;
        config.activates = YES;
        config.allowsRunningApplicationSubstitution = NO;
        config.promptsUserIfNeeded = NO;
        config.addsToRecentItems = NO;
        [NSWorkspace.sharedWorkspace openURLs:@[url] withApplicationAtURL:bundle configuration:config
            completionHandler:^(NSRunningApplication* target, NSError* error) {
          if (error || target.processIdentifier != pid) {
            fprintf(stderr, "link missed the test copy\n");
          } else {
            puts("link opened in the test copy");
            fflush(stdout);
          }
        }];
        return;
      }
      if (@available(macOS 14.0, *)) {
        [NSApp yieldActivationToApplication:openbrowser];
        [openbrowser activateFromApplication:NSRunningApplication.currentApplication options:0];
      } else {
        [openbrowser activateWithOptions:0];
      }
    });
    dispatch_resume(link);
    if (fullscreen) {
      w.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
      // Closing a window still in full screen can leave its Space behind on macOS 27 (#1238).
      signal(SIGTERM, SIG_IGN);
      dispatch_source_t quit = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
      CoverDelegate* delegate = [CoverDelegate new];
      w.delegate = delegate;
      __block BOOL entered = NO;
      dispatch_source_set_event_handler(quit, ^{
        if (delegate.quitting) return;
        delegate.quitting = YES;
        if (entered) [w toggleFullScreen:nil];
      });
      dispatch_resume(quit);
      [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidEnterFullScreenNotification object:w
                                                       queue:nil usingBlock:^(NSNotification* note) {
        entered = YES;
        if (delegate.quitting) { [w toggleFullScreen:nil]; return; }
        [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification
            object:nil queue:nil usingBlock:^(NSNotification* change) {
          if (!w.isOnActiveSpace) { puts("left the cover's full-screen Space"); fflush(stdout); }
        }];
        printf("covering %ld in full screen\n", (long)number);
        fflush(stdout);
      }];
      [w makeKeyAndOrderFront:nil];
      [w toggleFullScreen:nil];
      [app run];
      return 0;
    }
    printf("covering %ld\n", (long)number);
    fflush(stdout);
    [app run];
  }
  return 0;
}

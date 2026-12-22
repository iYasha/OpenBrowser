#import "CatchException.h"

NSString *OpenBrowserTestCatchException(void (^block)(void)) {
  @try {
    block();
    return nil;
  } @catch (NSException *exception) {
    return [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason];
  }
}

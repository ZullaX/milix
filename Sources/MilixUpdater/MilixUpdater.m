#import "MilixUpdater.h"

// Sparkle is embedded only in update-enabled application bundles.
@interface NSObject (MilixSparkleController)
- (instancetype)initWithUpdaterDelegate:(nullable id)delegate
                     userDriverDelegate:(nullable id)userDriverDelegate;
- (void)checkForUpdates:(nullable id)sender;
@end

NSMenuItem *MilixMakeUpdateMenuItem(NSString *title)
{
    static id controller;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *app = NSBundle.mainBundle;
        if (![app objectForInfoDictionaryKey:@"SUFeedURL"]) {
            return;
        }
        NSURL *url = [app.privateFrameworksURL URLByAppendingPathComponent:@"Sparkle.framework"];
        NSBundle *framework = [NSBundle bundleWithURL:url];
        NSError *error = nil;
        if (![framework loadAndReturnError:&error]) {
            NSLog(@"Milix could not load Sparkle: %@", error);
            return;
        }
        Class controllerClass = NSClassFromString(@"SPUStandardUpdaterController");
        controller = [[controllerClass alloc] initWithUpdaterDelegate:nil userDriverDelegate:nil];
    });
    if (!controller) {
        return nil;
    }
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                action:@selector(checkForUpdates:)
                                         keyEquivalent:@""];
    item.target = controller;
#if __has_feature(objc_arc)
    return item;
#else
    return [item autorelease];
#endif
}

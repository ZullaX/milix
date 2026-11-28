#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

// Returns nil for builds without an embedded updater.
NSMenuItem * _Nullable MilixMakeUpdateMenuItem(NSString *title)
    NS_SWIFT_UI_ACTOR;

NS_ASSUME_NONNULL_END

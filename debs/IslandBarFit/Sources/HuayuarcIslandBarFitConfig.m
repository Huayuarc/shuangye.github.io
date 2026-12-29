#import "HuayuarcIslandBarFitConfig.h"
#import "HuayuarcIslandBarFitPreferences.h"

@interface HuayuarcIslandBarFitConfig ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
@end

static void huayuarc_islandbarfit_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                          CFStringRef name, const void *object, CFDictionaryRef info) {
    HuayuarcIslandBarFitConfig *config = (__bridge HuayuarcIslandBarFitConfig *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config huayuarc_islandbarfit_reload];
    });
}

@implementation HuayuarcIslandBarFitConfig

+ (instancetype)huayuarc_islandbarfit_shared {
    static HuayuarcIslandBarFitConfig *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.huayuarc.islandbarfit.preferences", DISPATCH_QUEUE_SERIAL);
        [self huayuarc_islandbarfit_reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, huayuarc_islandbarfit_preferencesDidChange,
            (__bridge CFStringRef)HuayuarcIslandBarFitPreferencesChanged, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        // Close the window between the first read and observer registration.
        dispatch_async(_reloadQueue, ^{ [self huayuarc_islandbarfit_reload]; });
    }
    return self;
}

- (void)huayuarc_islandbarfit_reload {
    self.snapshot = huayuarc_islandbarfit_readPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:HuayuarcIslandBarFitPreferencesChanged object:self];
    });
}

- (id)huayuarc_islandbarfit_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    return self.snapshot[key] ?: defaultValue;
}

- (BOOL)huayuarc_islandbarfit_isEnabled {
    id value = [self huayuarc_islandbarfit_valueForKey:@"enabled" defaultValue:@(YES)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : YES;
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end

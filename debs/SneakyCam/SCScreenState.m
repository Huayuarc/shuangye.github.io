#import "SCScreenState.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>

static int32_t SCScreenOnToken = NOTIFY_TOKEN_INVALID;
static int32_t SCLockStateToken = NOTIFY_TOKEN_INVALID;
static volatile BOOL SCScreenOnCache = YES;
static volatile BOOL SCLockedCache = NO;

static NSString *(*SCOrigScreenOn)(id, SEL) = NULL;
static BOOL (*SCOrigScreenIsOn)(id, SEL) = NULL;
static void (*SCOrigScreenSetOn)(id, SEL, BOOL) = NULL;
static void (*SCOrigBacklightSetOn)(id, SEL, BOOL) = NULL;
static BOOL (*SCOrigBacklightIsOn)(id, SEL) = NULL;
static void (*SCOrigLockSetLocked)(id, SEL, BOOL) = NULL;

__attribute__((unused)) static void SCScreenOnHook(id self, SEL cmd) {
    if (SCOrigScreenOn) SCOrigScreenOn(self, cmd);
    SCScreenOnCache = YES;
}
__attribute__((unused)) static void SCScreenOffHook(id self, SEL cmd) {
    if (SCOrigScreenOn) SCOrigScreenOn(self, cmd);
    SCScreenOnCache = NO;
}
static BOOL SCScreenIsOnHook(id self, SEL cmd) {
    BOOL v = SCOrigScreenIsOn ? SCOrigScreenIsOn(self, cmd) : SCScreenOnCache;
    SCScreenOnCache = v;
    return v;
}
static void SCScreenSetOnHook(id self, SEL cmd, BOOL on) {
    if (SCOrigScreenSetOn) SCOrigScreenSetOn(self, cmd, on);
    SCScreenOnCache = on;
}
static void SCBacklightSetOnHook(id self, SEL cmd, BOOL on) {
    if (SCOrigBacklightSetOn) SCOrigBacklightSetOn(self, cmd, on);
    // 背光关闭就是“息屏”，此时相机仍要在后台出图
    SCScreenOnCache = on;
}
static BOOL SCBacklightIsOnHook(id self, SEL cmd) {
    BOOL v = SCOrigBacklightIsOn ? SCOrigBacklightIsOn(self, cmd) : SCScreenOnCache;
    SCScreenOnCache = v;
    return v;
}
__attribute__((unused)) static void SCLockSetLockedHook(id self, SEL cmd, BOOL locked) {
    if (SCOrigLockSetLocked) SCOrigLockSetLocked(self, cmd, locked);
    SCLockedCache = locked;
}

static BOOL SCHookClassMethod(Class cls, SEL sel, IMP imp, IMP *orig) {
    if (!cls) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    if (orig) *orig = method_setImplementation(m, imp);
    return YES;
}

// 安装期防递归：初始化 hook 内部禁止再问系统状态
static volatile int SCDepth = 0;
static BOOL SCInsideInstall(void) { return SCDepth > 0; }

static void SCScreenNotify(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) {
    NSString *name = (__bridge NSString *)n;
    if ([name containsString:@"screenOn"] || [name containsString:@"display"]) {
        uint64_t state = 0;
        // 通知不带 payload，用公共 notify 状态兜底；无状态时保持缓存不变
        if (notify_get_state(SCScreenOnToken, &state) == NOTIFY_STATUS_OK && SCScreenOnToken != NOTIFY_TOKEN_INVALID) SCScreenOnCache = (state != 0);
    }
    if ([name containsString:@"lockstate"]) {
        uint64_t state = 0;
        if (notify_get_state(SCLockStateToken, &state) == NOTIFY_STATUS_OK && SCLockStateToken != NOTIFY_TOKEN_INVALID) SCLockedCache = (state != 0);
    }
}

void SCScreenStateInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SCDepth = 1;
        // iOS 15/16 的 SBScreenController，iOS 17 部分设备合并进 SBBacklightController
        NSArray *screenClasses = @[@"SBScreenController", @"SBScreenManager", @"SBLocalScreenController"];
        for (NSString *name in screenClasses) {
            Class cls = NSClassFromString(name);
            if (!cls) continue;
            SCHookClassMethod(cls, NSSelectorFromString(@"_setScreenOn:"), (IMP)SCScreenSetOnHook, (IMP *)&SCOrigScreenSetOn);
            SCHookClassMethod(cls, NSSelectorFromString(@"setScreenOn:"), (IMP)SCScreenSetOnHook, (IMP *)&SCOrigScreenSetOn);
            SCHookClassMethod(cls, NSSelectorFromString(@"screenIsOn"), (IMP)SCScreenIsOnHook, (IMP *)&SCOrigScreenIsOn);
            SCHookClassMethod(cls, NSSelectorFromString(@"isScreenOn"), (IMP)SCScreenIsOnHook, (IMP *)&SCOrigScreenIsOn);
        }
        Class backlight = NSClassFromString(@"SBBacklightController");
        if (backlight) {
            SCHookClassMethod(backlight, NSSelectorFromString(@"_setBacklightState:animated:"), (IMP)SCBacklightSetOnHook, (IMP *)&SCOrigBacklightSetOn);
            SCHookClassMethod(backlight, NSSelectorFromString(@"screenIsOn"), (IMP)SCBacklightIsOnHook, (IMP *)&SCOrigBacklightIsOn);
        }
        // 锁屏状态只走 Darwin 通知：SBLockScreenManager 在 Backlight 初始化链里会被创建，
        // 此时 hook _setUILocked: 会间接调用我们自己的安装路径 → EXC_BREAKPOINT。

        notify_register_check("com.apple.springboard.hasBlankedScreen", &SCScreenOnToken);
        notify_register_check("com.apple.springboard.lockstate", &SCLockStateToken);
        SCDepth = 0;
        CFNotificationCenterRef dc = CFNotificationCenterGetDarwinNotifyCenter();
        for (NSString *n in @[@"com.apple.springboard.hasBlankedScreen", @"com.apple.backboard.screenOn", @"com.apple.springboard.lockstate", @"com.apple.springboard.screenchanged"]) {
            CFNotificationCenterAddObserver(dc, NULL, SCScreenNotify, (__bridge CFStringRef)n, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        }
    });
}

BOOL SCScreenIsLocked(void) {
    if (SCInsideInstall()) return SCLockedCache;
    // 只读 Darwin 通知 + 已缓存值；不再对 SBLockScreenManager 取 sharedInstance，
    // 避免在 SpringBoard 初始化链（Backlight/BackBoard）里触发懒加载递归崩溃。
    if (SCLockStateToken != NOTIFY_TOKEN_INVALID) {
        uint64_t s = 0;
        if (notify_get_state(SCLockStateToken, &s) == NOTIFY_STATUS_OK) SCLockedCache = (s != 0);
    }
    return SCLockedCache;
}

BOOL SCScreenIsOn(void) {
    if (SCInsideInstall()) return SCScreenOnCache;
    // hasBlankedScreen 是公共 notify 状态，无需触碰 SpringBoard 类，最安全。
    if (SCScreenOnToken != NOTIFY_TOKEN_INVALID) {
        uint64_t s = 0;
        if (notify_get_state(SCScreenOnToken, &s) == NOTIFY_STATUS_OK) {
            SCScreenOnCache = (s == 0);
            return SCScreenOnCache;
        }
    }
    return SCScreenOnCache;
}

BOOL SCScreenIsBlanked(void) {
    return !SCScreenIsOn();
}

NSString *SCScreenStateDescription(void) {
    return [NSString stringWithFormat:@"screenOn=%@ blanked=%@ locked=%@", SCScreenIsOn() ? @"1" : @"0", SCScreenIsBlanked() ? @"1" : @"0", SCScreenIsLocked() ? @"1" : @"0"];
}
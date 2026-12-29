#import "HuayuarcIslandBarFitPrivate.h"
#import "HuayuarcIslandBarFitGate.h"
#import <objc/runtime.h>
#import <os/log.h>
#import <sys/sysctl.h>
#import <string.h>

static HuayuarcIslandBarFitGate huayuarc_islandbarfit_gate;
static os_log_t huayuarc_islandbarfit_log;
static Class huayuarc_islandbarfit_homeWindow, huayuarc_islandbarfit_statusWindow, huayuarc_islandbarfit_wrapper;

static BOOL huayuarc_islandbarfit_isSupported(void) {
    char hardware[64] = {0};
    size_t length = sizeof hardware;
    if (sysctlbyname("hw.machine", hardware, &length, NULL, 0) != 0 ||
        length == 0 || length >= sizeof hardware || hardware[length - 1] != '\0') return NO;
    long major = NSProcessInfo.processInfo.operatingSystemVersion.majorVersion;
    // Managed Preferences locations vary. Verify the running logical canvas instead of reading
    // or modifying a system plist. A missing/mismatched override leaves layout untouched.
    return huayuarc_islandbarfit_matchesDevice(hardware, major);
}

static BOOL huayuarc_islandbarfit_visibleHome(UIViewController *home) {
    if (!home || ![home respondsToSelector:@selector(isIconContentHidden)] || home.isIconContentHidden ||
        ![home respondsToSelector:@selector(isRotating)] || home.isRotating || home.presentedViewController) return NO;
    UIView *view = home.viewIfLoaded;
    UIWindow *window = view.window;
    if (!view || view.hidden || view.alpha <= 0.01 || ![window isKindOfClass:huayuarc_islandbarfit_homeWindow] ||
        window.hidden || window.alpha <= 0.01 || ![window respondsToSelector:@selector(isContentHidden)] || window.isContentHidden) return NO;
    UIWindowScene *scene = window.windowScene;
    if (![scene respondsToSelector:@selector(isMainDisplayWindowScene)] || !scene.isMainDisplayWindowScene ||
        scene.activationState != UISceneActivationStateForegroundActive ||
        scene.interfaceOrientation != UIInterfaceOrientationPortrait) return NO;
    CGSize size = scene.coordinateSpace.bounds.size;
    if (!huayuarc_islandbarfit_matchesCanvas(size.width, size.height, scene.screen.scale)) return NO;
    id provider = [scene respondsToSelector:@selector(layoutStateProvider)] ? [scene layoutStateProvider] : nil;
    id layout = [provider respondsToSelector:@selector(layoutState)] ? [provider layoutState] : nil;
    if (![layout respondsToSelector:@selector(effectivelyRepresentsHomeScreen)] ||
        ![layout effectivelyRepresentsHomeScreen]) return NO;
    UIApplication *app = UIApplication.sharedApplication;
    if (![app respondsToSelector:@selector(_accessibilityFrontMostApplication)] || [app _accessibilityFrontMostApplication]) return NO;
    if (![scene respondsToSelector:@selector(lockScreenManager)] ||
        ![scene respondsToSelector:@selector(coverSheetPresentationManager)] ||
        ![scene respondsToSelector:@selector(controlCenterController)] ||
        ![scene respondsToSelector:@selector(switcherController)]) return NO;
    id lock = [scene lockScreenManager], cover = [scene coverSheetPresentationManager];
    id control = [scene controlCenterController], switcher = [scene switcherController];
    return [lock respondsToSelector:@selector(isUILocked)] && ![lock isUILocked] &&
           [cover respondsToSelector:@selector(isVisible)] && ![cover isVisible] &&
           [control respondsToSelector:@selector(isVisible)] && ![control isVisible] &&
           [switcher respondsToSelector:@selector(isAnySwitcherVisible)] && ![switcher isAnySwitcherVisible];
}

static void huayuarc_islandbarfit_refresh(UIViewController *home) {
    UIApplication *app = UIApplication.sharedApplication;
    if (![app respondsToSelector:@selector(statusBarWindowForEmbeddedDisplay)]) return;
    UIWindow *window = [app statusBarWindowForEmbeddedDisplay];
    if (![window isKindOfClass:huayuarc_islandbarfit_statusWindow] || window.hidden ||
        window.alpha <= 0.01 || window.screen != home.viewIfLoaded.window.screen ||
        ![window respondsToSelector:@selector(statusBar)]) return;
    UIView *bar = [window statusBar];
    if (![bar isKindOfClass:huayuarc_islandbarfit_wrapper] || bar.window != window || bar.hidden ||
        bar.alpha <= 0.01 || ![bar respondsToSelector:@selector(statusBar)]) return;
    UIView *core = [bar statusBar];
    if (![core isKindOfClass:UIView.class] || core == bar || ![core isDescendantOfView:bar]) return;
    [UIView performWithoutAnimation:^{
        [bar setNeedsUpdateConstraints];
        [core setNeedsUpdateConstraints];
        [bar setNeedsLayout];
        [core setNeedsLayout];
        [bar layoutIfNeeded];
        [core layoutIfNeeded];
    }];
    os_log_info(huayuarc_islandbarfit_log, "Home status bar refreshed");
}

static UIViewController *huayuarc_islandbarfit_liveHome(void) {
    UIViewController *candidate = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            ![(UIWindowScene *)scene respondsToSelector:@selector(isMainDisplayWindowScene)] ||
            ![(UIWindowScene *)scene isMainDisplayWindowScene]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (![window isKindOfClass:huayuarc_islandbarfit_homeWindow] ||
                ![window respondsToSelector:@selector(homeScreenViewController)]) continue;
            UIViewController *home = [window homeScreenViewController];
            if (!huayuarc_islandbarfit_visibleHome(home)) continue;
            if (candidate && candidate != home) return nil;
            candidate = home;
        }
    }
    return candidate;
}

static BOOL huayuarc_islandbarfit_isAppReturn(id context) {
    if (![context respondsToSelector:@selector(isComplete)] || ![context isComplete] ||
        ![context respondsToSelector:@selector(isInterrupted)] || [context isInterrupted] ||
        ![context respondsToSelector:@selector(error)] || [context error] ||
        ![context respondsToSelector:@selector(fromLayoutState)] ||
        ![context respondsToSelector:@selector(toLayoutState)]) return NO;
    id from = [context fromLayoutState], to = [context toLayoutState];
    return [from respondsToSelector:@selector(isDisplayExternal)] && ![from isDisplayExternal] &&
           [to respondsToSelector:@selector(isDisplayExternal)] && ![to isDisplayExternal] &&
           [from respondsToSelector:@selector(effectivelyRepresentsHomeScreen)] && ![from effectivelyRepresentsHomeScreen] &&
           [from respondsToSelector:@selector(isFullScreen)] && [from isFullScreen] &&
           [from respondsToSelector:@selector(appLayout)] && [from appLayout] != nil &&
           [to respondsToSelector:@selector(effectivelyRepresentsHomeScreen)] && [to effectivelyRepresentsHomeScreen];
}

%group HuayuarcIslandBarFit
%hook SBMainSwitcherControllerCoordinator

- (void)layoutStateTransitionCoordinator:(id)coordinator transitionDidEndWithTransitionContext:(id)context {
    %orig;
    if (![NSThread isMainThread]) return;
    if (!huayuarc_islandbarfit_isAppReturn(context)) {
        huayuarc_islandbarfit_cancelGate(&huayuarc_islandbarfit_gate);
        return;
    }
    uint64_t ticket = huayuarc_islandbarfit_scheduleGate(&huayuarc_islandbarfit_gate);
    if (!ticket) return;
    // The completed transition is the trigger. Next turn, revalidate live scene and bar.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!huayuarc_islandbarfit_consumeGate(&huayuarc_islandbarfit_gate, ticket)) return;
        UIViewController *home = huayuarc_islandbarfit_liveHome();
        if (home) huayuarc_islandbarfit_refresh(home);
        else os_log_info(huayuarc_islandbarfit_log, "App return observed; no eligible Home scene");
    });
}

%end
%end

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
            !huayuarc_islandbarfit_isSupported()) return;
        Class switcher = NSClassFromString(@"SBMainSwitcherControllerCoordinator");
        huayuarc_islandbarfit_homeWindow = NSClassFromString(@"SBHomeScreenWindow");
        huayuarc_islandbarfit_statusWindow = NSClassFromString(@"SBStatusBarWindow");
        huayuarc_islandbarfit_wrapper = NSClassFromString(@"STUIStatusBar_Wrapper");
        SEL callback = NSSelectorFromString(@"layoutStateTransitionCoordinator:transitionDidEndWithTransitionContext:");
        Method method = switcher ? class_getInstanceMethod(switcher, callback) : NULL;
        if (!method || method_getNumberOfArguments(method) != 4 ||
            !huayuarc_islandbarfit_homeWindow || !huayuarc_islandbarfit_statusWindow ||
            !huayuarc_islandbarfit_wrapper) return;
        char returnType[8] = {0}, arg2[8] = {0}, arg3[8] = {0};
        method_getReturnType(method, returnType, sizeof returnType);
        method_getArgumentType(method, 2, arg2, sizeof arg2);
        method_getArgumentType(method, 3, arg3, sizeof arg3);
        if (returnType[0] != 'v' || arg2[0] != '@' || arg3[0] != '@') return;
        huayuarc_islandbarfit_log = os_log_create("com.huayuarc.islandbarfit", "home");
        os_log_info(huayuarc_islandbarfit_log, "Home transition hook enabled for iPhone 15 Pro");
        %init(HuayuarcIslandBarFit, SBMainSwitcherControllerCoordinator=switcher);
    }
}

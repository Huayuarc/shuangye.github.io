#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <AVFoundation/AVFoundation.h>
#import <notify.h>
#include <sys/stat.h>
#include <unistd.h>
#import <unistd.h>
#import "SCPaths.h"

// ============================================================================
// 后台/息屏相机授权补丁（融合 SneakyCam 原实现 + ysxj 的 applicationStateMonitor 兼容层）
// iOS 15/16: FigCaptureClientSessionMonitorClient.hasBackgroundCameraAccess
// iOS 17.x : FigCaptureClientApplicationStateMonitorClient.hasBackgroundCameraAccess
//            + FigCaptureClientSessionMonitor 的 _updateClientStateCondition:newValue:
// 目标：mediaserverd / cameracaptured 里识别 SpringBoard 客户端并放行，即使屏幕已熄灭。
// ============================================================================

static NSString *SCMonitorApplicationID(id object) {
    for (NSString *name in @[@"applicationID", @"clientApplicationID", @"bundleID", @"bundleIdentifier"]) {
        SEL sel = NSSelectorFromString(name);
        if ([object respondsToSelector:sel]) {
            id value = ((id (*)(id, SEL))objc_msgSend)(object, sel);
            if ([value isKindOfClass:NSString.class] && [value length]) return value;
        }
    }
    // 有些 iOS 17 客户端把 id 藏在 context 对象里
    for (NSString *ctxName in @[@"context", @"_context", @"clientAuditToken", @"auditToken"]) {
        SEL sel = NSSelectorFromString(ctxName);
        if (![object respondsToSelector:sel]) continue;
        id ctx = ((id (*)(id, SEL))objc_msgSend)(object, sel);
        if (![ctx isKindOfClass:NSObject.class]) continue;
        for (NSString *name in @[@"applicationID", @"bundleID", @"clientApplicationID"]) {
            SEL s2 = NSSelectorFromString(name);
            if ([ctx respondsToSelector:s2]) {
                id v = ((id (*)(id, SEL))objc_msgSend)(ctx, s2);
                if ([v isKindOfClass:NSString.class] && [v length]) return v;
            }
        }
    }
    return nil;
}

static BOOL SCIsSpringBoardCaptureClient(id object) {
    NSString *app = SCMonitorApplicationID(object);
    if ([app isEqualToString:@"com.apple.springboard"] || [app caseInsensitiveCompare:@"SpringBoard"] == NSOrderedSame) return YES;
    NSString *proc = NSProcessInfo.processInfo.processName;
    // iOS 16/17 部分客户端对象不再公开 applicationID：在 SpringBoard 注入实例中按宿主兜底
    if (!app.length && ([proc caseInsensitiveCompare:@"SpringBoard"] == NSOrderedSame)) return YES;
    // 通过 audit token / 进程标识判定：SpringBoard 的 pid=1 之外的自身进程
    if (!app.length && [proc isEqualToString:@"SpringBoard"]) return YES;
    return NO;
}

static BOOL SCBackgroundCaptureEnabled(void) {
    NSDictionary *p = SCReadPreferences();
    id v = p[@"Enabled"];
    return v ? [v boolValue] : NO;
}

// iOS 17 预写状态：SpringBoard 在 startRunning 前把 video=YES 落到状态文件，
// cameracaptured 侧读这个文件决定是否放行后台采集（ysxj 的 CompatPrewriteState）。
static NSString *const SCCompatStateFilePath = @"/var/mobile/Library/YinCamera.state.plist";
static BOOL SCStatePrewriteEnabled(void) {
    return NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 17;
}
static void SCCompatPrewriteState(void) {
    if (!SCStatePrewriteEnabled()) return;
    @try {
        NSMutableDictionary *state = [[NSDictionary dictionaryWithContentsOfFile:SCCompatStateFilePath] mutableCopy];
        if (!state) state = [NSMutableDictionary dictionary];
        state[@"video"] = @YES;
        state[@"videoOwner"] = @(getpid());
        [state writeToFile:SCCompatStateFilePath atomically:YES];
        chmod(SCCompatStateFilePath.fileSystemRepresentation, 0666);
    } @catch (NSException *e) {}
}
__attribute__((unused)) static void SCCompatClearPrewrittenState(void) {
    if (!SCStatePrewriteEnabled()) return;
    @try {
        NSMutableDictionary *state = [[NSDictionary dictionaryWithContentsOfFile:SCCompatStateFilePath] mutableCopy];
        if (state && [state[@"videoOwner"] intValue] == getpid()) {
            state[@"video"] = @NO;
            state[@"videoOwner"] = @0;
            [state writeToFile:SCCompatStateFilePath atomically:YES];
            chmod(SCCompatStateFilePath.fileSystemRepresentation, 0666);
        }
    } @catch (NSException *e) {}
}
static BOOL SCCompatStateAllowsVideo(void) {
    if (!SCStatePrewriteEnabled()) return YES;
    NSDictionary *state = [NSDictionary dictionaryWithContentsOfFile:SCCompatStateFilePath];
    return [state[@"video"] boolValue];
}

@interface NSObject (SneakyCapturePrivate)
- (NSString *)applicationID;
@end

// iOS 15 / 16：监视客户端
%hook FigCaptureClientSessionMonitorClient
- (BOOL)hasBackgroundCameraAccess {
    if (SCIsSpringBoardCaptureClient(self) && SCBackgroundCaptureEnabled()) return YES;
    return %orig;
}
%end

// iOS 17：应用状态监视客户端
%hook FigCaptureClientApplicationStateMonitorClient
- (BOOL)hasBackgroundCameraAccess {
    if (SCIsSpringBoardCaptureClient(self) && SCBackgroundCaptureEnabled()) return YES;
    if (SCIsSpringBoardCaptureClient(self) && SCCompatStateAllowsVideo()) return YES;
    return %orig;
}
%end

// 客户端状态条件更新：SpringBoard 在息屏/锁屏后会收到“前台状态失效”，
// 这里直接吞掉，避免 capture session 被降级。
%hook FigCaptureClientSessionMonitor
- (void)_updateClientStateCondition:(id)condition newValue:(id)value {
    if (SCIsSpringBoardCaptureClient(self)) return;
    %orig;
}
- (void)updateClientStateCondition:(id)condition newValue:(id)value {
    if (SCIsSpringBoardCaptureClient(self)) return;
    %orig;
}
%end

// iOS 17.2+ 新类名（部分机型）
%hook FigCaptureClientApplicationStateMonitor
- (void)_updateClientStateForCondition:(id)condition newValue:(id)value {
    if (SCIsSpringBoardCaptureClient(self)) return;
    %orig;
}
%end

%ctor {
    %init;
    @autoreleasepool {
        NSString *proc = NSProcessInfo.processInfo.processName;
        if ([proc caseInsensitiveCompare:@"SpringBoard"] == NSOrderedSame) SCCompatPrewriteState();
    }
}
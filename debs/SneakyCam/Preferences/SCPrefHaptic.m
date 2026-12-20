// 设置面板专用震动测试：完全自包含，不链接主 tweak 的 SCHaptic，
// 避免 bundle 与 dylib 之间出现 undefined symbol（设置面板空白/加载失败的常见原因）。
#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreHaptics/CoreHaptics.h>

static CHHapticEngine *SCPrefEngine = nil;
static BOOL SCPrefEngineReady = NO;

static NSString *const SCPPrefRel = @"/var/jb/var/mobile/Library/Preferences/com.spark.SneakyCam.plist";
static NSString *const SCPPrefAbs = @"/var/mobile/Library/Preferences/com.spark.SneakyCam.plist";

static NSDictionary *SCPrefDomain(void) {
    for (NSString *p in @[SCPPrefRel, SCPPrefAbs]) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
        if ([d isKindOfClass:[NSDictionary class]] && d.count) return d;
    }
    NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:@"com.spark.SneakyCam"];
    return [ud persistentDomainForName:@"com.spark.SneakyCam"] ?: @{};
}

static double SCPrefIntensity(void) {
    id v = SCPrefDomain()[@"HapticStrength"];
    if (!v) return 0.7;
    double d = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0.7;
    if (d > 1.0) d = d / 3.0;
    if (d <= 0.0) d = 0.7;
    return MIN(MAX(d, 0.15), 1.0);
}

void SCPrefTestHaptic(void) {
    double intensity = SCPrefIntensity();

    dispatch_async(dispatch_get_main_queue(), ^{
        // 1) UIImpactFeedbackGenerator（量级随强度）
        @try {
            UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
            [g prepare];
            if ([g respondsToSelector:@selector(impactOccurredWithIntensity:)]) {
                [g impactOccurredWithIntensity:intensity];
            } else {
                [g impactOccurred];
            }
        } @catch (NSException *e) {}

        // 2) CoreHaptics 瞬态，强度/锐度随设置
        @try {
            if (!SCPrefEngineReady) {
                if (@available(iOS 13.0, *)) {
                    NSError *err = nil;
                    SCPrefEngine = [[CHHapticEngine alloc] initAndReturnError:&err];
                    if (SCPrefEngine) {
                        SCPrefEngine.playsHapticsOnly = YES;
                        SCPrefEngine.stoppedHandler = ^(CHHapticEngineStoppedReason r) { SCPrefEngineReady = NO; };
                        SCPrefEngine.resetHandler = ^{
                            SCPrefEngineReady = NO;
                            [SCPrefEngine startAndReturnError:nil];
                        };
                        [SCPrefEngine startAndReturnError:nil];
                        SCPrefEngineReady = YES;
                    }
                }
            }
            if (@available(iOS 13.0, *)) if (SCPrefEngineReady) {
                CHHapticEventParameter *i = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:(float)intensity];
                CHHapticEventParameter *s = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.6f];
                CHHapticEvent *ev = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticTransient parameters:@[i, s] relativeTime:0 duration:0.06];
                CHHapticPattern *pat = [[CHHapticPattern alloc] initWithEvents:@[ev] parameters:@[] error:nil];
                id<CHHapticPatternPlayer> player = [SCPrefEngine createPlayerWithPattern:pat error:nil];
                if (player) [player startAtTime:0 error:nil];
            }
        } @catch (NSException *e) {}

        // 3) 系统音 1519（兜底，锁屏/静音/录音时也常被压制）
        AudioServicesPlaySystemSound(1519);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            AudioServicesPlaySystemSound(1519);
        });
    });
}
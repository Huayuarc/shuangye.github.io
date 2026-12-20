#import "SCHaptic.h"
#import "SCPaths.h"
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreHaptics/CoreHaptics.h>

static CHHapticEngine *SCHapticEngine = nil;
static BOOL SCHapticEngineReady = NO;
static dispatch_once_t SCHapticOnce;
static NSString *SCHapticLastError = @"";

static UIImpactFeedbackGenerator *SCGenLight = nil;
static UIImpactFeedbackGenerator *SCGenMedium = nil;
static UIImpactFeedbackGenerator *SCGenHeavy = nil;

static BOOL SCHapticEnabled(void) {
    id v = SCReadPreferences()[@"HapticFeedback"];
    return v ? [v boolValue] : YES;
}
// 震动强度档：0 弱 / 1 中 / 2 强（设置面板可选）
static NSInteger SCHapticStrength(void) {
    id v = SCReadPreferences()[@"HapticStrength"];
    if (!v) return 2;
    return [v integerValue];
}
static double SCHapticScale(void) {
    NSInteger s = SCHapticStrength();
    if (s <= 1) return 0.45;
    if (s == 2) return 0.75;
    return 1.0;
}

// 视频/音频录制期间系统默认静音所有触感，iOS 15+ 允许显式打开。
static void SCHapticAllowDuringRecording(void) {
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        if ([s respondsToSelector:@selector(setAllowHapticsAndSystemSoundsDuringRecording:error:)]) {
            [s setAllowHapticsAndSystemSoundsDuringRecording:YES error:nil];
        }
    } @catch (NSException *e) {}
}

static void SCHapticPlayCoreHaptic(double intensity, double sharpness, double duration) {
    @try {
        if (!SCHapticEngine) {
            NSError *err = nil;
            SCHapticEngine = [[CHHapticEngine alloc] initWithAudioSession:[AVAudioSession sharedInstance] error:&err];
            if (!SCHapticEngine || err) { SCHapticEngine = nil; return; }
            SCHapticEngine.playsHapticsOnly = YES;
            SCHapticEngine.resetHandler = ^{ SCHapticEngineReady = NO; };
            SCHapticEngine.stoppedHandler = ^(CHHapticEngineStoppedReason r) { SCHapticEngineReady = NO; };
        }
        if (!SCHapticEngineReady) {
            NSError *err = nil;
            if (![SCHapticEngine startAndReturnError:&err] || err) return;
            SCHapticEngineReady = YES;
        }
        CHHapticEventParameter *pI = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:(float)intensity];
        CHHapticEventParameter *pS = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:(float)sharpness];
        CHHapticEvent *ev = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous parameters:@[pI, pS] relativeTime:0 duration:MAX(duration, 0.05)];
        NSError *perr = nil;
        CHHapticPattern *pattern = [[CHHapticPattern alloc] initWithEvents:@[ev] parameters:@[] error:&perr];
        if (!pattern || perr) return;
        id<CHHapticPatternPlayer> player = [SCHapticEngine createPlayerWithPattern:pattern error:nil];
        if (player) [player startAtTime:0 error:nil];
    } @catch (NSException *e) {}
}

static void SCHapticPlayUIKit(double intensity) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIImpactFeedbackStyle style = UIImpactFeedbackStyleHeavy;
            if (intensity < 0.4) style = UIImpactFeedbackStyleLight;
            else if (intensity < 0.75) style = UIImpactFeedbackStyleMedium;
            UIImpactFeedbackGenerator *g = (style == UIImpactFeedbackStyleLight) ? SCGenLight : (style == UIImpactFeedbackStyleMedium ? SCGenMedium : SCGenHeavy);
            if (!g) g = [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
            if (style == UIImpactFeedbackStyleLight) SCGenLight = g; else if (style == UIImpactFeedbackStyleMedium) SCGenMedium = g; else SCGenHeavy = g;
            [g prepare];
            if ([g respondsToSelector:@selector(impactOccurredWithIntensity:)]) [g impactOccurredWithIntensity:MIN(MAX(intensity, 0.05), 1.0)];
            else [g impactOccurred];
        } @catch (NSException *e) {}
    });
}

// 1519 在 SpringBoard 主队列即可发声，锁屏/息屏时是始终可用的兜底通道。
static void SCHapticPlaySystemSound(NSInteger repeats, double gap) {
    for (NSInteger i = 0; i < MAX(repeats, (NSInteger)1); i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * gap * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            AudioServicesPlaySystemSound(1519);
        });
    }
}

void SCHapticPrime(void) {
    dispatch_once(&SCHapticOnce, ^{
        SCHapticAllowDuringRecording();
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
            // 预热一次，避免第一次按键时 CHHapticEngine 初始化吃掉 200ms 抖动
            SCHapticPlayCoreHaptic(0.05, 0.3, 0.05);
        });
        // 音频会话被重建后（例如录像开始/结束、相机切换）重新解锁震动
        [[NSNotificationCenter defaultCenter] addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:nil usingBlock:^(NSNotification *n) { SCHapticAllowDuringRecording(); }];
        [[NSNotificationCenter defaultCenter] addObserverForName:AVAudioSessionMediaServicesWereResetNotification object:nil queue:nil usingBlock:^(NSNotification *n) { SCHapticEngineReady = NO; SCHapticAllowDuringRecording(); }];
        [[NSNotificationCenter defaultCenter] addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:nil usingBlock:^(NSNotification *n) { SCHapticAllowDuringRecording(); }];
    });
}

void SCHapticReset(void) {
    SCHapticEngineReady = NO;
    SCGenLight = SCGenMedium = SCGenHeavy = nil;
    SCHapticAllowDuringRecording();
}

void SCHapticFireRaw(int intensity, NSInteger repeats) {
    if (!SCHapticEnabled()) return;
    if (intensity < 0) intensity = 0;
    if (intensity > 3) intensity = 3;
    double scale = SCHapticScale();
    double base = intensity == 0 ? 0.3 : (intensity == 1 ? 0.55 : (intensity == 2 ? 0.8 : 1.0));
    double final = MIN(base * scale, 1.0);
    NSInteger reps = MAX(repeats, (NSInteger)1);

    SCHapticAllowDuringRecording();
    // 三通道并行：CHHaptic 提供细腻质感，UIKit 提供点击，1519 兜底锁屏
    SCHapticPlayCoreHaptic(final, 0.3 + 0.4 * final, 0.12 + 0.06 * final);
    SCHapticPlayUIKit(final);
    SCHapticPlaySystemSound(reps, 0.18);
}

void SCHapticFireEvent(NSString *event) {
    if (!event) event = @"";
    int intensity = 2;
    NSInteger repeats = 1;
    if ([event isEqualToString:@"photo"]) { intensity = 3; repeats = 1; }
    else if ([event isEqualToString:@"videoStart"]) { intensity = 3; repeats = 2; }
    else if ([event isEqualToString:@"videoStop"]) { intensity = 2; repeats = 1; }
    else if ([event isEqualToString:@"front"]) { intensity = 2; repeats = 1; }
    else if ([event isEqualToString:@"back"]) { intensity = 3; repeats = 1; }
    else if ([event isEqualToString:@"error"]) { intensity = 0; repeats = 1; }
    else if ([event isEqualToString:@"toggle"]) { intensity = 3; repeats = 1; }
    SCHapticFireRaw(intensity, repeats);
}
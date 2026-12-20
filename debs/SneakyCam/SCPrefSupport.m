#import "SCPaths.h"
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

// 设置面板测试震动用：轻量版，不依赖 CoreHaptics 引擎状态
static BOOL SCHapticPrefEnabled(void) {
    id v = SCReadPreferences()[@"HapticFeedback"];
    return v ? [v boolValue] : YES;
}

__attribute__((visibility("default"))) void SCPrefTestHaptic(void) {
    if (!SCHapticPrefEnabled()) return;
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        if ([s respondsToSelector:@selector(setAllowHapticsAndSystemSoundsDuringRecording:error:)]) {
            [s setAllowHapticsAndSystemSoundsDuringRecording:YES error:nil];
        }
    } @catch (NSException *e) {}
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_main_queue(), ^{
        UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
        [g prepare];
        [g impactOccurred];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            AudioServicesPlaySystemSound(1519);
        });
    });
}
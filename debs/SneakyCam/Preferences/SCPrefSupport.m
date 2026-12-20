#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 设置面板（SneakyCam.bundle）自身读偏好：不依赖有任何符号导出的 tweak 模块，
// 这样 bundle 保持 leaf 链接，不会因为找不到 SCReadPreferences 之类的外部符号而整包失效。
static NSDictionary *SCPrefRead(void) {
    NSArray *paths = @[@"/var/jb/var/mobile/Library/Preferences/com.spark.SneakyCam.plist",
                       @"/var/mobile/Library/Preferences/com.spark.SneakyCam.plist"];
    for (NSString *p in paths) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
        if ([d isKindOfClass:[NSDictionary class]]) return d;
    }
    NSUserDefaults *def = [[NSUserDefaults alloc] initWithSuiteName:@"com.spark.SneakyCam"];
    [def synchronize];
    return [def persistentDomainForName:@"com.spark.SneakyCam"] ?: @{};
}

void SCPrefTestHaptic(void) {
    @try {
        id on = SCPrefRead()[@"HapticFeedback"];
        if (on && ![on boolValue]) return;
    } @catch (NSException *e) {}
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        if ([s respondsToSelector:@selector(setAllowHapticsAndSystemSoundsDuringRecording:error:)]) {
            [s setAllowHapticsAndSystemSoundsDuringRecording:YES error:nil];
        }
    } @catch (NSException *e) {}
    void (^fire)(void) = ^{
        @try {
            UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
            [g prepare];
            [g impactOccurred];
            AudioServicesPlaySystemSound(1519);
        } @catch (NSException *e) {}
    };
    if ([NSThread isMainThread]) fire();
    else dispatch_async(dispatch_get_main_queue(), fire);
}
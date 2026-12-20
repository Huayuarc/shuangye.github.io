#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>

extern void SCPrefTestHaptic(void);

@interface SCRootListController : PSListController {
    NSArray *_scSpecifiers;
    BOOL _scLoaded;
}
@end

@implementation SCRootListController

// 关键：specifier 加载必须容错。Root.plist 里出现未知 cell/detail 类时 PSListController 会抛异常，
// 表现为“设置面板全白”。这里先做一次安全全量加载，失败即降级到最小可用面板。
- (NSArray *)specifiers {
    if (!_scLoaded) {
        _scLoaded = YES;
        @try {
            _scSpecifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        } @catch (NSException *e) {
            _scSpecifiers = nil;
        }
        if (!_scSpecifiers || _scSpecifiers.count == 0) {
            _scSpecifiers = [self sc_fallbackSpecifiers];
        }
    }
    return _scSpecifiers;
}

- (NSArray *)sc_fallbackSpecifiers {
    NSMutableArray *result = [NSMutableArray array];
    void (^group)(NSString *) = ^(NSString *title) {
        PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:title target:nil set:nil get:nil detail:nil cell:PSGroupCell edit:nil];
        [result addObject:s];
    };
    void (^toggle)(NSString *, NSString *) = ^(NSString *title, NSString *key) {
        PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:title target:self set:@selector(setPreferenceValue:specifier:) get:@selector(readPreferenceValue:) detail:nil cell:PSSwitchCell edit:nil];
        [s setProperty:key forKey:@"key"];
        [s setProperty:@"com.spark.SneakyCam" forKey:@"defaults"];
        [s setProperty:@NO forKey:@"default"];
        [result addObject:s];
    };
    group(@"Settings");
    toggle(@"Enabled", @"Enabled");
    toggle(@"Photo", @"PhotoEnabled");
    toggle(@"Video", @"VideoEnabled");
    toggle(@"Haptic Feedback", @"HapticFeedback");
    group(nil);
    PSSpecifier *btn = [PSSpecifier preferenceSpecifierNamed:@"Test Haptic" target:self set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
    [btn setButtonAction:@selector(testHaptic)];
    [result addObject:btn];
    return result;
}

static NSString *const SCPrefPathRel = @"/var/jb/var/mobile/Library/Preferences/com.spark.SneakyCam.plist";
static NSString *const SCPrefPathAbs = @"/var/mobile/Library/Preferences/com.spark.SneakyCam.plist";

static NSDictionary *SCPrefRead(void) {
    for (NSString *p in @[SCPrefPathRel, SCPrefPathAbs]) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
        if ([d isKindOfClass:[NSDictionary class]]) return d;
    }
    NSUserDefaults *def = [[NSUserDefaults alloc] initWithSuiteName:@"com.spark.SneakyCam"];
    [def synchronize];
    return [def persistentDomainForName:@"com.spark.SneakyCam"] ?: @{};
}

static void SCPrefWrite(NSString *key, id value) {
    if (!key) return;
    NSMutableDictionary *d = [SCPrefRead() mutableCopy] ?: [NSMutableDictionary dictionary];
    if (value) d[key] = value; else [d removeObjectForKey:key];
    NSString *target = SCPrefPathRel;
    NSString *dir = [target stringByDeletingLastPathComponent];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:dir]) target = SCPrefPathAbs;
    [fm createDirectoryAtPath:[target stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
    [d writeToFile:target atomically:YES];
    NSUserDefaults *def = [[NSUserDefaults alloc] initWithSuiteName:@"com.spark.SneakyCam"];
    [def setPersistentDomain:d forName:@"com.spark.SneakyCam"];
    [def synchronize];
}

- (id)readPreferenceValue:(PSSpecifier *)s {
    @try {
        NSString *key = s.properties[@"key"];
        id v = key ? SCPrefRead()[key] : nil;
        return v ?: s.properties[@"default"];
    } @catch (NSException *e) { return nil; }
}

- (void)setPreferenceValue:(id)v specifier:(PSSpecifier *)s {
    NSString *key = s.properties[@"key"];
    if (!key) return;
    SCPrefWrite(key, v);
    NSString *n = s.properties[@"PostNotification"] ?: @"com.spark.SneakyCam";
    CFNotificationCenterRef dc = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterPostNotification(dc, (__bridge CFStringRef)n, NULL, NULL, YES);
    if ([key isEqualToString:@"Enabled"]) CFNotificationCenterPostNotification(dc, CFSTR("com.spark.SneakyCam.enabledchanged"), NULL, NULL, YES);
    if ([key isEqualToString:@"HapticFeedback"] || [key isEqualToString:@"HapticStrength"]) SCPrefTestHaptic();
}

- (void)takePhoto { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.spark.SneakyCam.takephoto"), NULL, NULL, YES); }
- (void)toggleVideo { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.spark.SneakyCam.startstopvideo"), NULL, NULL, YES); }
- (void)switchCamera { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.spark.SneakyCam.switchcamera"), NULL, NULL, YES); }
- (void)testHaptic {
    SCPrefTestHaptic();
    NSDictionary *p = SCPrefRead();
    NSString *msg = [NSString stringWithFormat:@"总开关：%@\n按键钩子：%@\n最后动作：%@ %@",
                     [p[@"Enabled"] boolValue] ? @"开" : @"关",
                     p[@"ButtonHookStatus"] ?: @"未检测到",
                     p[@"LastActionDate"] ?: @"—",
                     p[@"LastActionStatus"] ?: @"—"];
    [self presentStatus:msg];
}
- (void)presentStatus:(NSString *)text {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"SneakyCam 状态" message:text preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)showDiagnostics { [self testHaptic]; }
- (void)respring { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.spark.SneakyCam.respring"), NULL, NULL, YES); }
@end
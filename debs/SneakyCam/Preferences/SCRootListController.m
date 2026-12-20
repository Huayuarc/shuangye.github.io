#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import "../SCPaths.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>

extern void SCPrefTestHaptic(void);

@interface SCRootListController : PSListController { NSArray *_scSpecifiers; } @end
@implementation SCRootListController
- (NSArray *)specifiers { if(!_scSpecifiers)_scSpecifiers=[self loadSpecifiersFromPlistName:@"Root" target:self]; return _scSpecifiers; }
- (id)readPreferenceValue:(PSSpecifier *)s { id v=SCReadPreferences()[s.properties[@"key"]]; return v ?: s.properties[@"default"]; }
- (void)setPreferenceValue:(id)v specifier:(PSSpecifier *)s {
    NSString *key=s.properties[@"key"];
    SCWritePreference(key,v);
    NSString *n=s.properties[@"PostNotification"] ?: @"com.spark.SneakyCam";
    CFNotificationCenterRef dc=CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterPostNotification(dc,(__bridge CFStringRef)n,NULL,NULL,YES);
    if([key isEqualToString:@"Enabled"])CFNotificationCenterPostNotification(dc,CFSTR("com.spark.SneakyCam.enabledchanged"),NULL,NULL,YES);
    if([key isEqualToString:@"HapticFeedback"]||[key isEqualToString:@"HapticStrength"]) SCPrefTestHaptic();
}
- (void)takePhoto { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),CFSTR("com.spark.SneakyCam.takephoto"),NULL,NULL,YES); }
- (void)toggleVideo { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),CFSTR("com.spark.SneakyCam.startstopvideo"),NULL,NULL,YES); }
- (void)switchCamera { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),CFSTR("com.spark.SneakyCam.switchcamera"),NULL,NULL,YES); }
- (void)testHaptic { SCPrefTestHaptic(); NSString *msg=SCReadPreferences()[@"LastActionStatus"] ?: @"按键状态：未知"; [self presentStatus:msg]; }
- (void)presentStatus:(NSString *)text {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"状态" message:text preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)showDiagnostics {
    NSDictionary *p=SCReadPreferences();
    NSString *text=[NSString stringWithFormat:@"总开关：%@\n按键钩子：%@\n最后动作：%@\n状态：%@\n屏幕：%@",
        [p[@"Enabled"] boolValue]?@"开":@"关", p[@"ButtonHookStatus"] ?: @"未知", p[@"LastActionDate"] ?: @"—", p[@"LastActionStatus"] ?: @"—", p[@"ScreenState"] ?: @"—"];
    [self presentStatus:text];
}
- (void)respring { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),CFSTR("com.spark.SneakyCam.respring"),NULL,NULL,YES); }
@end
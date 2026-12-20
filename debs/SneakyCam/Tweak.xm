#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import "SCCaptureManager.h"
#import "SCPaths.h"
#import "SCHaptic.h"
#import "SCScreenState.h"

static NSTimeInterval SCUpTime=0, SCDownTime=0;
static NSTimeInterval SCUpHandled=0, SCDownHandled=0; // 同一按键多入口防重复

// 单一相机所有者：仅在 SpringBoard 宿主中执行捕获，避免多进程各自建会话。
static BOOL SCIsSpringBoard(void) {
    NSString *proc=[[NSProcessInfo processInfo] processName];
    return [proc isEqualToString:@"SpringBoard"] || [proc isEqualToString:@"com.apple.springboard"];
}
static NSDictionary *SCPrefs(void) { return SCReadPreferences(); }
static BOOL SCEnabled(void) { id v=SCPrefs()[@"Enabled"]; return v?[v boolValue]:NO; }
static NSString *SCPrefString(NSString *k, NSString *d) { id v=SCPrefs()[k]; return [v isKindOfClass:[NSString class]]&&[v length]?v:d; }
static double SCNow(void) { return NSProcessInfo.processInfo.systemUptime; }

// 统一入口：震动 + 捕获（震动走多通道，锁屏/息屏/录像中都能响）
static void SCImmediateHaptic(int strength) {
    SCHapticFireRaw(strength, 1);
}

static void SCTriggerAction(NSString *action) {
    if(!SCEnabled()) return;
    SCHapticPrime();
    // 双击动作被接受时立即反馈，不等待设备会话或文件保存回调。
    SCImmediateHaptic(2);
    SCCaptureManager *m=[SCCaptureManager shared];
    if([action isEqualToString:@"video"]) [m toggleVideo];
    else if([action isEqualToString:@"photo"]) [m takePhoto];
    else if([action isEqualToString:@"switch"]) [m switchCamera];
}
static void SCTrigger(BOOL video) { SCTriggerAction(video?@"video":@"photo"); }

// 音量按键归口：ysxj 的 6 类入口（SBVolumeControl / SBVolumeHardwareButtonActions /
// SpringBoard 的 handleVolumeXxx / VolumeControl 老类）+ 双击/长按状态机。
// 同一物理按键会在极短时间内产生多个 selector 回调，仅过滤 55ms 内重复；
// 真实双击支持约 70–650ms，触发后清空状态避免三击重复。

static void SCPress(BOOL up, NSTimeInterval now) {
    NSTimeInterval lastHandled = up?SCUpHandled:SCDownHandled;
    if (now-lastHandled < 0.055) return;
    if (up) SCUpHandled=now; else SCDownHandled=now;

    NSTimeInterval last = up?SCUpTime:SCDownTime;
    NSTimeInterval interval = now-last;
    BOOL isDouble = (last>0 && interval>=0.07 && interval<=0.65);
    if (isDouble) {
        if (up) SCUpTime=0; else SCDownTime=0;
    } else {
        if (up) SCUpTime=now; else SCDownTime=now;
    }

    NSDictionary *p=SCPrefs();
    if(!SCIsSpringBoard()||!SCEnabled()||![p[@"UseVolumeButtons"] ?: @YES boolValue]) return;
    if (!isDouble) return;
    NSString *action = up ? p[@"VolumeUpAction"] : p[@"VolumeDownAction"];
    if (![action isKindOfClass:[NSString class]] || action.length==0) action = up?@"video":@"photo";
    if ([action isEqualToString:@"video"]||[action isEqualToString:@"photo"]||[action isEqualToString:@"switch"]) SCTriggerAction(action);
    // off 或未知值不执行
}

// 长按状态机（ysxj 的 long-up / long-down），默认关闭，设置里可开
static dispatch_block_t SCLongBlock[2] = {nil, nil};
static NSTimeInterval SCLongLastFire[2] = {0, 0};
static void SCLongCancel(BOOL up) {
    if (SCLongBlock[up?0:1]) { dispatch_block_cancel(SCLongBlock[up?0:1]); SCLongBlock[up?0:1] = nil; }
}
static void SCKeyDown(BOOL up) {
    dispatch_async(dispatch_get_main_queue(), ^{
        double now = SCNow();
        if (SCNow() - SCLongLastFire[up?0:1] < 0.9) return; // 长按刚触发，吞掉释放
        SCPress(up, now);
        NSString *longKey = up?@"VolumeUpLongAction":@"VolumeDownLongAction";
        NSString *act = SCPrefString(longKey, @"");
        BOOL hasLong = act.length>0 && ![act isEqualToString:@"off"];
        SCLongCancel(up);
        if (!hasLong) return;
        NSTimeInterval dur = [SCPrefs()[@"LongPressDuration"] doubleValue];
        if (dur < 0.3 || dur > 2.5) dur = 0.75;
        NSInteger idx = up?0:1;
        __block dispatch_block_t block = dispatch_block_create(DISPATCH_BLOCK_INHERIT_QOS_CLASS, ^{
            if (!SCEnabled()) return;
            NSDictionary *p = SCPrefs();
            if (![p[@"UseVolumeButtons"] ?: @YES boolValue]) return;
            SCLongLastFire[idx] = SCNow();
            SCHapticPrime();
            SCImmediateHaptic(3);
            SCCaptureManager *m=[SCCaptureManager shared];
            if ([act isEqualToString:@"video"]) [m toggleVideo];
            else if ([act isEqualToString:@"photo"]) [m takePhoto];
            else if ([act isEqualToString:@"switch"]) [m switchCamera];
        });
        SCLongBlock[idx] = block;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(dur*NSEC_PER_SEC)), dispatch_get_main_queue(), block);
    });
}
static void SCKeyUp(BOOL up) {
    // 长按已触发时，释放回调不该再被当成一次单击/双击
    SCLongCancel(up);
}

// 运行时动态 Hook：严格按实际所属类安装，类/selector 不存在时安全跳过。
#import <substrate.h>

static void (*OrigIncreaseVolume)(id,SEL)=NULL,(*OrigDecreaseVolume)(id,SEL)=NULL;
static void (*OrigIncreasePressed)(id,SEL)=NULL,(*OrigDecreasePressed)(id,SEL)=NULL;
static void (*OrigIncreaseModifiers)(id,SEL,id)=NULL,(*OrigDecreaseModifiers)(id,SEL,id)=NULL;
static void (*OrigIncreaseReleased)(id,SEL,id)=NULL,(*OrigDecreaseReleased)(id,SEL,id)=NULL;
static void (*OrigGoogleFunnel)(id,SEL,BOOL)=NULL;
static void (*OrigHandleVolumeUp)(id,SEL,id)=NULL,(*OrigHandleVolumeDown)(id,SEL,id)=NULL;

static void HookIncreaseVolume(id self,SEL cmd){ if(OrigIncreaseVolume)OrigIncreaseVolume(self,cmd);SCKeyDown(YES); }
static void HookDecreaseVolume(id self,SEL cmd){ if(OrigDecreaseVolume)OrigDecreaseVolume(self,cmd);SCKeyDown(NO); }
static void HookIncreasePressed(id self,SEL cmd){ if(OrigIncreasePressed)OrigIncreasePressed(self,cmd);SCKeyDown(YES); }
static void HookDecreasePressed(id self,SEL cmd){ if(OrigDecreasePressed)OrigDecreasePressed(self,cmd);SCKeyDown(NO); }
static void HookIncreaseModifiers(id self,SEL cmd,id modifiers){ if(OrigIncreaseModifiers)OrigIncreaseModifiers(self,cmd,modifiers);SCKeyDown(YES); }
static void HookDecreaseModifiers(id self,SEL cmd,id modifiers){ if(OrigDecreaseModifiers)OrigDecreaseModifiers(self,cmd,modifiers);SCKeyDown(NO); }
static void HookIncreaseReleased(id self,SEL cmd,id modifiers){ if(OrigIncreaseReleased)OrigIncreaseReleased(self,cmd,modifiers);SCKeyUp(YES); }
static void HookDecreaseReleased(id self,SEL cmd,id modifiers){ if(OrigDecreaseReleased)OrigDecreaseReleased(self,cmd,modifiers);SCKeyUp(NO); }
static void HookFunnel(id self,SEL cmd,BOOL increase){ if(OrigGoogleFunnel)OrigGoogleFunnel(self,cmd,increase);SCKeyUp(increase); }
// SpringBoard handleVolumeUp:/handleVolumeDown: 的第二参可能是 BOOL 也可能是 id，按指针宽度统一处理
static void HookHandleVolumeUp(id self,SEL cmd,id arg){ if(OrigHandleVolumeUp)((void(*)(id,SEL,id))OrigHandleVolumeUp)(self,cmd,arg);SCKeyDown(YES); }
static void HookHandleVolumeDown(id self,SEL cmd,id arg){ if(OrigHandleVolumeDown)((void(*)(id,SEL,id))OrigHandleVolumeDown)(self,cmd,arg);SCKeyDown(NO); }

static BOOL SCHookIfPresent(Class cls,NSString *name,IMP replacement,IMP *original){
    if(!cls)return NO;SEL sel=NSSelectorFromString(name);if(!class_getInstanceMethod(cls,sel))return NO;
    MSHookMessageEx(cls,sel,replacement,original);return YES;
}
static void SCInstallVolumeHooks(void){
    static BOOL traditionalInstalled=NO,pressedInstalled=NO,hardwareInstalled=NO,releaseInstalled=NO,springboardInstalled=NO;
    Class volume=NSClassFromString(@"SBVolumeControl");if(!volume)volume=NSClassFromString(@"VolumeControl");
    if(volume&&!traditionalInstalled){BOOL a=SCHookIfPresent(volume,@"increaseVolume",(IMP)HookIncreaseVolume,(IMP*)&OrigIncreaseVolume);BOOL b=SCHookIfPresent(volume,@"decreaseVolume",(IMP)HookDecreaseVolume,(IMP*)&OrigDecreaseVolume);traditionalInstalled=a||b;}
    if(volume&&!pressedInstalled){BOOL a=SCHookIfPresent(volume,@"increaseVolumePressed",(IMP)HookIncreasePressed,(IMP*)&OrigIncreasePressed);BOOL b=SCHookIfPresent(volume,@"decreaseVolumePressed",(IMP)HookDecreasePressed,(IMP*)&OrigDecreasePressed);pressedInstalled=a||b;}
    Class actions=NSClassFromString(@"SBVolumeHardwareButtonActions");
    if(actions&&!hardwareInstalled){BOOL a=SCHookIfPresent(actions,@"volumeIncreasePressDownWithModifiers:",(IMP)HookIncreaseModifiers,(IMP*)&OrigIncreaseModifiers);BOOL b=SCHookIfPresent(actions,@"volumeDecreasePressDownWithModifiers:",(IMP)HookDecreaseModifiers,(IMP*)&OrigDecreaseModifiers);hardwareInstalled=a||b;}
    if(actions&&!releaseInstalled){
        BOOL a=SCHookIfPresent(actions,@"volumeIncreasePressUpWithModifiers:",(IMP)HookIncreaseReleased,(IMP*)&OrigIncreaseReleased);
        BOOL b=SCHookIfPresent(actions,@"volumeDecreasePressUpWithModifiers:",(IMP)HookDecreaseReleased,(IMP*)&OrigDecreaseReleased);
        BOOL c=SCHookIfPresent(actions,@"_handleVolumeButtonUpForIncrease:",(IMP)HookFunnel,(IMP*)&OrigGoogleFunnel);
        releaseInstalled=a||b||c;
    }
    Class sb=NSClassFromString(@"SpringBoard");
    if(sb&&!springboardInstalled){
        BOOL a=SCHookIfPresent(sb,@"handleVolumeUp:",(IMP)HookHandleVolumeUp,(IMP*)&OrigHandleVolumeUp);
        BOOL b=SCHookIfPresent(sb,@"handleVolumeDown:",(IMP)HookHandleVolumeDown,(IMP*)&OrigHandleVolumeDown);
        BOOL c=SCHookIfPresent(sb,@"volumeUpButtonDown:",(IMP)HookHandleVolumeUp,(IMP*)&OrigHandleVolumeUp);
        BOOL d=SCHookIfPresent(sb,@"volumeDownButtonDown:",(IMP)HookHandleVolumeDown,(IMP*)&OrigHandleVolumeDown);
        springboardInstalled=a||b||c||d;
    }
    NSMutableArray *installed=[NSMutableArray array];
    if(traditionalInstalled)[installed addObject:@"传统音量API"];
    if(pressedInstalled)[installed addObject:@"Pressed API"];
    if(hardwareInstalled)[installed addObject:@"iOS17 Hardware API"];
    if(releaseInstalled)[installed addObject:@"Release/Funnel"];
    if(springboardInstalled)[installed addObject:@"SpringBoard Funnel"];
    SCWritePreference(@"ButtonHookStatus",installed.count?[installed componentsJoinedByString:@" + "]:@"等待系统音量类加载");
    notify_post("com.spark.SneakyCam.actionstatechanged");
}
// 息屏/锁屏状态周期性落盘，设置面板“Show Diagnostics”直接读取
// 只在主队列稍后执行（SpringBoard 初始化链结束后），避免在 dyld initializer 期间触碰系统单例
static void SCScreenStateTick(void){
    SCWritePreference(@"ScreenState", SCScreenStateDescription());
}
static void SCScheduleScreenStateTicks(void){
    for(NSInteger i=0;i<6;i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((3.0+i*5.0)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ SCScreenStateInstall(); SCScreenStateTick(); SCWritePreference(@"ScreenStateInstalled", @YES); });
}

static void SCScheduleVolumeHookRetries(void){
    SCInstallVolumeHooks();
    for(NSNumber *delayNumber in @[@1.0,@3.0,@8.0,@20.0]) { NSTimeInterval delay=delayNumber.doubleValue; dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{SCInstallVolumeHooks();}); }
}


// 屏幕前方绿色录像状态点：仅 SpringBoard 创建，不接收触摸、不强制点亮屏幕。
static UIWindow *SCIndicatorWindow=nil;
static UIView *SCIndicatorDot=nil;
static void SCLayoutIndicator(void){
    if(!SCIndicatorWindow||!SCIndicatorDot)return;
    CGRect bounds=UIScreen.mainScreen.bounds;SCIndicatorWindow.frame=bounds;
    CGFloat diameter=12.0;CGFloat top=MAX(10.0,SCIndicatorWindow.safeAreaInsets.top+4.0);CGFloat right=18.0;
    SCIndicatorDot.frame=CGRectMake(CGRectGetWidth(bounds)-right-diameter,top,diameter,diameter);
    SCIndicatorDot.layer.cornerRadius=diameter/2.0;
}
static void SCUpdateIndicator(void){
    if(!SCIsSpringBoard())return;
    NSDictionary *p=SCPrefs();BOOL enabled=[p[@"Enabled"]?:@NO boolValue];BOOL recording=[p[@"Recording"]?:@NO boolValue];BOOL allowed=[p[@"RecordingIndicator"]?:@YES boolValue];
    if(!SCIndicatorWindow){
        SCIndicatorWindow=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];SCIndicatorWindow.backgroundColor=UIColor.clearColor;SCIndicatorWindow.userInteractionEnabled=NO;SCIndicatorWindow.windowLevel=UIWindowLevelAlert+100.0;
        UIViewController *root=[UIViewController new];root.view.backgroundColor=UIColor.clearColor;root.view.userInteractionEnabled=NO;SCIndicatorWindow.rootViewController=root;
        SCIndicatorDot=[UIView new];SCIndicatorDot.backgroundColor=[UIColor colorWithRed:0.12 green:0.82 blue:0.32 alpha:1.0];SCIndicatorDot.layer.shadowColor=UIColor.blackColor.CGColor;SCIndicatorDot.layer.shadowOpacity=.28;SCIndicatorDot.layer.shadowRadius=2;[root.view addSubview:SCIndicatorDot];SCLayoutIndicator();
    }
    SCIndicatorWindow.hidden=!(enabled&&recording&&allowed);
    if(!SCIndicatorWindow.hidden)SCLayoutIndicator();
}
static void SCIndicatorNotification(CFNotificationCenterRef c,void*o,CFStringRef n,const void*obj,CFDictionaryRef u){dispatch_async(dispatch_get_main_queue(),^{SCUpdateIndicator();});}

// 音量键动作的 Darwin 广播（CC 模块 / 深链 / 设置面板都走这里）
static void SCActionNotification(CFNotificationCenterRef c, void*o, CFStringRef n, const void*obj, CFDictionaryRef u) {
    if(!SCIsSpringBoard()) return;
    NSString *s=(__bridge NSString*)n;
    if([s hasSuffix:@"startstopvideo"]) SCTrigger(YES);
    else if([s hasSuffix:@"switchcamera"]) SCTriggerAction(@"switch");
    else { SCImmediateHaptic(3); [[SCCaptureManager shared] takePhoto]; }
}
// 关闭总开关时立即停止并释放相机
static void SCEnabledNotification(CFNotificationCenterRef c, void*o, CFStringRef n, const void*obj, CFDictionaryRef u) {
    if(!SCEnabled()) [[SCCaptureManager shared] terminateCapture];
    else { SCHapticPrime(); SCUpdateIndicator(); }
}
// 深链：prefs:root=camera_toggle / camera_photo / camera_video / camera_switch（ysxj 兼容）
static void (*SCOrigApplicationOpenURL)(id,SEL,id)=NULL;
static void SCApplicationOpenURL(id self,SEL cmd,id urlObj){
    NSURL *url=[urlObj isKindOfClass:[NSURL class]]?urlObj:([urlObj isKindOfClass:[NSString class]]?[NSURL URLWithString:urlObj]:nil);
    NSString *s=url.absoluteString.lowercaseString;
    if([s rangeOfString:@"root=camera_"].location!=NSNotFound){
        if([s rangeOfString:@"camera_toggle"].location!=NSNotFound){
            BOOL en=SCEnabled(); SCWritePreference(@"Enabled",@(!en));
            notify_post("com.spark.SneakyCam.enabledchanged"); return;
        }
        if(!SCEnabled()) return;
        if([s rangeOfString:@"camera_photo"].location!=NSNotFound) SCTriggerAction(@"photo");
        else if([s rangeOfString:@"camera_video"].location!=NSNotFound) SCTriggerAction(@"video");
        else if([s rangeOfString:@"camera_switch"].location!=NSNotFound) SCTriggerAction(@"switch");
        return;
    }
    if(SCOrigApplicationOpenURL) SCOrigApplicationOpenURL(self,cmd,urlObj);
}

%ctor {
    @autoreleasepool {
        // 关键：constructor 阶段绝不做任何可能触发 SpringBoard 懒加载单例的事
        // （崩溃报告：SCScreenIsOn → SBBacklightController _sharedInstanceCreateIfNeeded → EXC_BREAKPOINT）
        if(SCIsSpringBoard()){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.0*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                SCScreenStateInstall(); SCHapticPrime(); SCScheduleScreenStateTicks(); SCScheduleVolumeHookRetries();
            });
            Class sb=NSClassFromString(@"SpringBoard");
            SEL openSel=NSSelectorFromString(@"applicationOpenURL:");
            if(sb&&class_getInstanceMethod(sb,openSel)){ MSHookMessageEx(sb,openSel,(IMP)SCApplicationOpenURL,(IMP*)&SCOrigApplicationOpenURL); }
        }
        CFNotificationCenterRef dc=CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(dc,NULL,SCActionNotification,CFSTR("com.spark.SneakyCam.takephoto"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(dc,NULL,SCActionNotification,CFSTR("com.spark.SneakyCam.startstopvideo"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(dc,NULL,SCActionNotification,CFSTR("com.spark.SneakyCam.switchcamera"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(dc,NULL,SCEnabledNotification,CFSTR("com.spark.SneakyCam.enabledchanged"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(dc,NULL,SCIndicatorNotification,CFSTR("com.spark.SneakyCam.recordingstatechanged"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(dc,NULL,SCIndicatorNotification,CFSTR("com.spark.SneakyCam.enabledchanged"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        if(SCIsSpringBoard()) dispatch_async(dispatch_get_main_queue(),^{SCUpdateIndicator();});
    }
}
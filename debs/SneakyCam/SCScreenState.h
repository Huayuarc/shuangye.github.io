#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 屏幕/锁屏状态（iOS 15–17.3.1）：
// 1) SBScreenController / SBBacklightController 的屏幕开关系（优先，锁屏与息屏区分精确）
// 2) SBLockScreenManager.isUILocked 兜底
// 3) Darwin 通知 "com.apple.springboard.lockstate" / "com.apple.backboard.screenOn"
// 只读状态，不改系统行为，不点亮屏幕。
FOUNDATION_EXPORT void SCScreenStateInstall(void);
FOUNDATION_EXPORT BOOL SCScreenIsOn(void);
FOUNDATION_EXPORT BOOL SCScreenIsBlanked(void);
FOUNDATION_EXPORT BOOL SCScreenIsLocked(void);
FOUNDATION_EXPORT NSString *SCScreenStateDescription(void);

NS_ASSUME_NONNULL_END
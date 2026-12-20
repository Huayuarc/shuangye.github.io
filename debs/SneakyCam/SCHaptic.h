#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 多通道震动引擎（移植自 ysxj 的 CoreHaptics 实现 + PerfectGrabber 的 1519 兜底）
// 通道顺序：CoreHaptics 引擎 -> UIFeedbackGenerator -> AudioServices(1519/1520/1104)
// 目的：iOS 15–17 锁屏/息屏、录像占用音频会话、后台 SpringBoard 三种场景都能震。
FOUNDATION_EXPORT void SCHapticPrime(void);
FOUNDATION_EXPORT void SCHapticFireEvent(NSString *event);
FOUNDATION_EXPORT void SCHapticFireRaw(int intensity /*0..3*/, NSInteger repeats);
FOUNDATION_EXPORT void SCHapticReset(void);

NS_ASSUME_NONNULL_END
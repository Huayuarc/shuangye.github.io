#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

// 捕获管理：唯一相机所有者（仅 SpringBoard 住宿主），负责息屏/锁屏下的拍照、录像、
// 前后摄切换、多段录像恢复与合并，以及多通道震动反馈。
@interface SCCaptureManager : NSObject
+ (instancetype)shared;
- (void)takePhoto;
- (void)toggleVideo;
- (void)switchCamera;
- (void)terminateCapture;
- (void)stopAndRelease;
@property(nonatomic,readonly,getter=isRecording) BOOL recording;
@end
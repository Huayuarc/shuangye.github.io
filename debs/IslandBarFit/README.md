# 桌面状态栏校正 · IslandBarFit 0.0.1

实验性 Theos 插件，目标是 **iPhone 15 Pro（`iPhone16,1`）/ iOS 17.x / 1290 × 2796 画布**。
收到的 plist 只有 `canvas_width: 1290`、`canvas_height: 2796`。这是 15 Pro Max 的画布尺寸，不会改变手机硬件；15 Pro 原生是 1179 × 2556。插件不读取、写入或复制该 plist。

## 工作方式

- 只注入 SpringBoard；系统主显示器完成全屏 App → Home 转场后，在下一次主线程调度确认桌面确实可见，再对桌面的系统状态栏请求重新计算约束和布局。一个转场至多重排一次。
- 运行时检查机型、iOS 大版本、私有方法签名、状态栏类和活动画布（竖屏 430 × 932 pt、3×），条件不符保持系统原状。锁屏、通知中心、控制中心、App 切换器、外接屏或 App 前台都跳过。
- 不写状态栏坐标或灵动岛避让区域，不模拟点按，不调整图标和桌面网格，不改变状态栏数据或各 App 的状态栏。
- 依据公开的 iOS 17.0.3 [SpringBoard](https://github.com/MTACS/iOS-17-Runtime-Headers/tree/main/PrivateFrameworks/SpringBoard.framework) 与 [SystemStatusUI](https://github.com/MTACS/iOS-17-Runtime-Headers/tree/main/PrivateFrameworks/SystemStatusUI.framework) 运行时声明。实际系统可能使用不同状态栏实例或仍沿用旧的避让几何；首次测试不足以证明根因或修复成功。

## 验证和后续

`sh Tests/preflight.sh`：运行机型、画布和转场去重测试，检查仅注入 SpringBoard，然后使用本机 SDK、Logos 对 arm64、arm64e 的 rootless / roothide 预处理结果做严格语法检查。并非 iOS 链接或实际出包。

在拥有 SpringBoard 注入能力的**对应真机**上，先录下失败基线（偏移 → 点灵动岛恢复 → 进 App → 回桌面偏移）。安装测试包后保留同一个画布，至少测试两个 App、多次回桌面和取消返回手势；确认锁屏、控制中心、通知中心以及灵动岛的展开/收起照常工作。检查设备日志子系统 `com.huayuarc.islandbarfit`，区分「匹配机型」「抓到回桌面转场」「重排调用已发生」和「画面已修正」。状态栏装饰插件仍会影响对比，应先记录它们的名称；必要时只临时停用状态栏相关插件做一次对照。

真机若出现异常，停用或卸载 `com.huayuarc.islandbarfit` 并注销即可撤销本插件的行为。若要恢复系统画布，应使用原工具恢复原始配置，或从原有备份恢复自己改动的分辨率覆盖；不要删除其他 Managed Preferences。

本版仅提供源码，未推送上架、未生成 deb、未装机。

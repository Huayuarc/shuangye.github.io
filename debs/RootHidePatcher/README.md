# RootHidePatcher（Derootifier）2.0.0

上游：<https://github.com/roothide/RootHidePatcher>（作者 roothide，版本 2.0.0，附 LICENSE）。
本目录是该源的镜像工程，仅做「能在本仓库 CI 里编译」的最小改动，其余代码未动。

## 与本仓库 CI 的适配（仅 3 处）

1. `Makefile`：`ARCHS = arm64` → `ARCHS ?= arm64`，让 CI 导出的 `ARCHS` 生效
   （rootless 传 `arm64`，roothide 传 `arm64 arm64e`），本地直接 `make` 仍回落 arm64。
2. `Makefile`：删掉写死的 `DEB_ARCH = iphoneos-arm64e`，改由 Theos 按
   `THEOS_PACKAGE_SCHEME` 推导（rootless → `iphoneos-arm64`，roothide → `iphoneos-arm64e`）。
3. `.github/workflows/build-theos.yml`：工程识别正则加入 `XCODEPROJ_NAME`，
   并为 `*.pbxproj` / `*.entitlements` / `*.tbd` / `*.json` 等补上触发路径 ——
   否则 `xcodeproj.mk` 工程会因为 Makefile 里没有 `TWEAK_NAME`/`APPLICATION_NAME` 被整条跳过。

## 构建方式

`makefiles/xcodeproj.mk` 工程：Theos 在 macOS runner 上调用 `xcodebuild` 编译
`RootHidePatcher.xcodeproj` 的 `RootHidePatcher` scheme，再按 `INSTALL_PATH = /Applications`
（rootless 时落到 `/var/jb/Applications`）打进 deb，用 `ldid -Sentitlements.plist` 重签。

- 产物：`com.roothide.patcher_2.0.0_iphoneos-arm64.deb`（rootless）、
  `com.roothide.patcher_2.0.0_iphoneos-arm64e.deb`（roothide）
- 依赖（库内容，仅在设备安装时用到）：`libxar1, ldid, file, dpkg, gawk, plutil, uikittools`
4. `patch.sh`（运行时转换脚本，2026-12-22 本地修复）：旧逻辑在 `AutoPatches`/`DynamicPatches`
   模式下用 `cp -a "$TEMPDIR_NEW"/.` 把整份 payload 再复制到
   `var/mobile/Library/pkgmirror/DEBIAN.<pkg>/`，导致转换后的包在 Sileo「已安装的文件」里
   多出一整棵重复目录树（体积也翻倍）。现改为**只镜像 DEBIAN 元数据**（control + 维护脚本），
   并按 `AGENTS.md` 的要求仅在 `AutoPatches` 下生成（rootless-compat 只读其中的
   `control` 与 `*.roothidepatch`）；`DynamicPatches`/直接转换不再产生任何 `var` 目录。
   顺带把 pkgmirror 的 `chown/chmod` 包进存在性判断，避免 `set -e` 下中断转换。
5. `patch.sh`（2.0.2）：进一步**不在包里预置任何 `var/`**。rootless-compat 需要的
   `var/mobile/Library/pkgmirror/DEBIAN.<pkg>/control` 改由 postinst 在设备上现场生成
   （从 `/var/lib/dpkg/info/<pkg>.control` 复制），postrm 卸载时删除。转换结果就是标准
   隐根布局 `DEBIAN/ + Library/ + Applications/`，Sileo 文件列表里不再出现多余的 var 目录。

- `cctools/`、`patch.sh`、`build.command` 是 App 运行时/本地打包用的资源，CI 不执行 `build.command`。

## 构建提速（2026-12-22）

- 双架构照常出包（rootless arm64 + roothide arm64e）：不再 clean，靠 Xcode DerivedData
  增量，第二轮几乎只剩打包时间；工作流整体精简（无符号导出/无日志分支提交）。
- `ARCHS = arm64`：单切片，跳过 arm64e 编译；arm64 在全部 A 系列设备上可运行。
- 工作流侧：Theos 改浅克隆（`--depth 1 --recursive --shallow-submodules`）、SDK 压缩包进
  Actions 缓存、SwiftPM 解析缓存、`HOMEBREW_NO_AUTO_UPDATE=1`、任务 30 分钟超时。

## 本地（非 CI）打包

macOS 上 `make package THEOS_PACKAGE_SCHEME=roothide FINALPACKAGE=1`；
或在 Xcode 里跑 `build.command` 出 ipa。iSH 里不做本地编译。
<!-- 触发标记：失败日志回写验证（2026-12-23） -->

6. rootless 闪退修复（2026-12-25）：rootless 设备没有 `libroothide.dylib`，
   而 `Derootifier-Swift-Bridging.h` 只在模拟器（`TARGET_IPHONE_SIMULATOR`）才
   `#define ROOTHIDE_USE_STUB`，真机 rootless 轮仍走真 API 并链接
   `@loader_path/.jbroot/usr/lib/libroothide.dylib` → 启动时 dyld「Library missing」直接 abort。
   现由 Makefile 在 `THEOS_PACKAGE_SCHEME=rootless` 时给 Xcode 传
   `GCC_PREPROCESSOR_DEFINITIONS="ROOTHIDE_USE_STUB=1"`，走 `roothide/stub.h`
   （jbroot/rootfs 变恒等函数，无 libroothide 链接）；roothide 轮保持真 API 不变。
7. 版本号：`control` 与 Xcode `MARKETING_VERSION` 改为 `2.1.4-1+debug`。

<!-- 触发标记：rootless stub 修复重跑（2026-12-25） -->
# RootHidePatcher（Derootifier）2.0.0

上游：<https://github.com/roothide/RootHidePatcher>（作者 roothide，版本 2.0.0，附 LICENSE）。
本目录是该源的镜像工程，仅做「能在本仓库 CI 里编译」的最小改动，其余代码未动。

## 与本仓库 CI 的适配（仅 3 处）

1. `Makefile`：`ARCHS = arm64` → `ARCHS ?= arm64`，让 CI 导出的 `ARCHS` 生效
   （rootless 传 `arm64`，roothide 传 `arm64 arm64e`），本地直接 `make` 仍回落 arm64。
2. `Makefile`：删掉写死的 `DEB_ARCH = iphoneos-arm64e`，改由 Theos 按
   `THEOS_PACKAGE_SCHEME` 推导（rootless → `iphoneos-arm64`，roothide → `iphoneos-arm64e`）。
3. `.github/workflows/build-theos.yml`：工程识别正则加入 `XCODEPROJ_NAME`，
   并为 `*.pbxproj` / `*.entitlements` / `*.tbd` / `*.json` 等补上触发路径 ——
   否则 `xcodeproj.mk` 工程会因为 Makefile 里没有 `TWEAK_NAME`/`APPLICATION_NAME` 被整条跳过。

## 构建方式

`makefiles/xcodeproj.mk` 工程：Theos 在 macOS runner 上调用 `xcodebuild` 编译
`RootHidePatcher.xcodeproj` 的 `RootHidePatcher` scheme，再按 `INSTALL_PATH = /Applications`
（rootless 时落到 `/var/jb/Applications`）打进 deb，用 `ldid -Sentitlements.plist` 重签。

- 产物：`com.roothide.patcher_2.0.0_iphoneos-arm64.deb`（rootless）、
  `com.roothide.patcher_2.0.0_iphoneos-arm64e.deb`（roothide）
- 依赖（库内容，仅在设备安装时用到）：`libxar1, ldid, file, dpkg, gawk, plutil, uikittools`
4. `patch.sh`（运行时转换脚本，2026-12-22 本地修复）：旧逻辑在 `AutoPatches`/`DynamicPatches`
   模式下用 `cp -a "$TEMPDIR_NEW"/.` 把整份 payload 再复制到
   `var/mobile/Library/pkgmirror/DEBIAN.<pkg>/`，导致转换后的包在 Sileo「已安装的文件」里
   多出一整棵重复目录树（体积也翻倍）。现改为**只镜像 DEBIAN 元数据**（control + 维护脚本），
   并按 `AGENTS.md` 的要求仅在 `AutoPatches` 下生成（rootless-compat 只读其中的
   `control` 与 `*.roothidepatch`）；`DynamicPatches`/直接转换不再产生任何 `var` 目录。
   顺带把 pkgmirror 的 `chown/chmod` 包进存在性判断，避免 `set -e` 下中断转换。
5. `patch.sh`（2.0.2）：进一步**不在包里预置任何 `var/`**。rootless-compat 需要的
   `var/mobile/Library/pkgmirror/DEBIAN.<pkg>/control` 改由 postinst 在设备上现场生成
   （从 `/var/lib/dpkg/info/<pkg>.control` 复制），postrm 卸载时删除。转换结果就是标准
   隐根布局 `DEBIAN/ + Library/ + Applications/`，Sileo 文件列表里不再出现多余的 var 目录。

- `cctools/`、`patch.sh`、`build.command` 是 App 运行时/本地打包用的资源，CI 不执行 `build.command`。

## 构建提速（2026-12-22）

- 双架构照常出包（rootless arm64 + roothide arm64e）：不再 clean，靠 Xcode DerivedData
  增量，第二轮几乎只剩打包时间；工作流整体精简（无符号导出/无日志分支提交）。
- `ARCHS = arm64`：单切片，跳过 arm64e 编译；arm64 在全部 A 系列设备上可运行。
- 工作流侧：Theos 改浅克隆（`--depth 1 --recursive --shallow-submodules`）、SDK 压缩包进
  Actions 缓存、SwiftPM 解析缓存、`HOMEBREW_NO_AUTO_UPDATE=1`、任务 30 分钟超时。

## 本地（非 CI）打包

macOS 上 `make package THEOS_PACKAGE_SCHEME=roothide FINALPACKAGE=1`；
或在 Xcode 里跑 `build.command` 出 ipa。iSH 里不做本地编译。
<!-- 触发标记：失败日志回写验证（2026-12-23） -->

6. rootless 闪退修复（2026-12-25）：rootless 设备没有 `libroothide.dylib`，
   而 `Derootifier-Swift-Bridging.h` 只在模拟器（`TARGET_IPHONE_SIMULATOR`）才
   `#define ROOTHIDE_USE_STUB`，真机 rootless 轮仍走真 API 并链接
   `@loader_path/.jbroot/usr/lib/libroothide.dylib` → 启动时 dyld「Library missing」直接 abort。
   现由 Makefile 在 `THEOS_PACKAGE_SCHEME=rootless` 时给 Xcode 传
   `GCC_PREPROCESSOR_DEFINITIONS="ROOTHIDE_USE_STUB=1"`，走 `roothide/stub.h`
   （jbroot/rootfs 变恒等函数，无 libroothide 链接）；roothide 轮保持真 API 不变。
7. 版本号：`control` 与 Xcode `MARKETING_VERSION` 改为 `2.1.4-1+debug`。

<!-- 触发标记：rootless stub 修复重跑（2026-12-25） -->

8. rootless 转换 Error(-1) 修复（2026-12-26）：stub 模式下 `jbroot()` 曾是恒等函数，
   `jbroot("/usr/bin/bash")` 返回 `/usr/bin/bash`，而 rootless 设备上 bash 在
   `/var/jb/usr/bin/bash` → `posix_spawn` 失败（AuxiliaryExecute 返回 exitCode -1）。
   现 stub 的 `jbroot(path)` 改为：若 `/var/jb<path>` 存在则返回它，否则原样返回；
   `rootfs()` 保持恒等（scriptPath 本来就是 `/var/jb/...` 真实路径）。
   `ShellScript.swift` 的 PATH 前加 `/var/jb/usr/bin`（dpkg-deb/ldid/awk/file 都在那）。

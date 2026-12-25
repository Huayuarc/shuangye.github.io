# App 不依赖 arm64e 指令集：单切片 arm64 在所有 A 系列设备上都能跑，
# 也让 CI 少编一个切片（xcodeproj 工程编译一次要几分钟，别按 tweak 的双架构惯例来）
ARCHS = arm64
TARGET = iphone:latest:15.0
# DEB_ARCH 故意不写死：交给 Theos 按 THEOS_PACKAGE_SCHEME 推导
#   rootless -> iphoneos-arm64，roothide -> iphoneos-arm64e
IPHONEOS_DEPLOYMENT_TARGET = 15.0

INSTALL_TARGET_PROCESSES = Patcher

# THEOS_PACKAGE_SCHEME 由工作流按 scheme 传入（rootless / roothide）；
# 不要在 Makefile 里写死，否则 rootless 轮会被强制成 roothide 架构。

include $(THEOS)/makefiles/common.mk

XCODE_SCHEME = RootHidePatcher

XCODEPROJ_NAME = RootHidePatcher

# rootless 轮必须走 stub：rootless 设备上没有 libroothide.dylib，
# 二进制若链接 @loader_path/.jbroot/usr/lib/libroothide.dylib 会在启动时被 dyld 杀掉。
# roothide 轮保持真 API（设备上有 libroothide）。
ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
ROOTHIDE_STUB_FLAGS = GCC_PREPROCESSOR_DEFINITIONS="ROOTHIDE_USE_STUB=1"
else
ROOTHIDE_STUB_FLAGS =
endif

RootHidePatcher_XCODEFLAGS = MARKETING_VERSION=$(THEOS_PACKAGE_BASE_VERSION) \
	IPHONEOS_DEPLOYMENT_TARGET="$(IPHONEOS_DEPLOYMENT_TARGET)" \
	CODE_SIGN_IDENTITY="" \
	AD_HOC_CODE_SIGNING_ALLOWED=YES \
	$(ROOTHIDE_STUB_FLAGS)
RootHidePatcher_XCODE_SCHEME = $(XCODE_SCHEME)
RootHidePatcher_CODESIGN_FLAGS = -Sentitlements.plist
RootHidePatcher_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/xcodeproj.mk

clean::
	rm -rf ./packages/*


after-install::
	install.exec 'uiopen -b com.roothide.patcher'


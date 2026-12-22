# ARCHS 由 CI 环境变量决定（rootless=arm64，roothide=arm64 arm64e）；本地构建回落 arm64
ARCHS ?= arm64
TARGET = iphone:latest:15.0
# DEB_ARCH 故意不写死：交给 Theos 按 THEOS_PACKAGE_SCHEME 推导
#   rootless -> iphoneos-arm64，roothide -> iphoneos-arm64e
IPHONEOS_DEPLOYMENT_TARGET = 15.0

INSTALL_TARGET_PROCESSES = Patcher

THEOS_PACKAGE_SCHEME = roothide

include $(THEOS)/makefiles/common.mk

XCODE_SCHEME = RootHidePatcher

XCODEPROJ_NAME = RootHidePatcher

RootHidePatcher_XCODEFLAGS = MARKETING_VERSION=$(THEOS_PACKAGE_BASE_VERSION) \
	IPHONEOS_DEPLOYMENT_TARGET="$(IPHONEOS_DEPLOYMENT_TARGET)" \
	CODE_SIGN_IDENTITY="" \
	AD_HOC_CODE_SIGNING_ALLOWED=YES
RootHidePatcher_XCODE_SCHEME = $(XCODE_SCHEME)
RootHidePatcher_CODESIGN_FLAGS = -Sentitlements.plist
RootHidePatcher_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/xcodeproj.mk

clean::
	rm -rf ./packages/*


after-install::
	install.exec 'uiopen -b com.roothide.patcher'

# 重新构建触发标记（2026-12-22 2.0.1）

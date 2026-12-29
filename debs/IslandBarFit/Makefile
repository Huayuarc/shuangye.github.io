DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

# Share the SDK and deployment targets with the PreferenceBundle.
include HuayuarcIslandBarFitBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HuayuarcIslandBarFit
HuayuarcIslandBarFit_FILES = Hooks/HuayuarcIslandBarFitMain.xm
HuayuarcIslandBarFit_CFLAGS = -fobjc-arc -I./Headers -I./Sources
HuayuarcIslandBarFit_FRAMEWORKS = UIKit Foundation CoreFoundation
HuayuarcIslandBarFit_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk
TARGET := iphone:clang:latest:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = pool

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 8BPMod
8BPMod_FILES = Tweak.xm
8BPMod_CFLAGS = -fobjc-arc
8BPMod_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/tweak.mk

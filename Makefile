TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := FBQuickTweak
FBQuickTweak_FILES := Tweak.m
FBQuickTweak_FRAMEWORKS := UIKit
FBQuickTweak_CFLAGS := -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 Facebook || true"

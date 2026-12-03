TARGET := iphone:clang:latest:13.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = QBL-ESP-FF-DS

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = ZakaNoKey
ZakaNoKey_FILES = Tweak.x
ZakaNoKey_CFLAGS = -fobjc-arc -Wno-unused-function
ZakaNoKey_FRAMEWORKS = Foundation UIKit
ZakaNoKey_INSTALL_PATH = /Library/MobileSubstrate/DynamicLibraries

include $(THEOS_MAKE_PATH)/library.mk

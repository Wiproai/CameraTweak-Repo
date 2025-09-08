ARCHS = arm64
TARGET = iphone:clang:16.5:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CameraTweak

CameraTweak_FILES = Tweak.x
CameraTweak_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
CameraTweak_FRAMEWORKS = UIKit Foundation AVFoundation Photos CoreGraphics QuartzCore
CameraTweak_PRIVATE_FRAMEWORKS = SpringBoardServices BackBoardServices FrontBoardServices
CameraTweak_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
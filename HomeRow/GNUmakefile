#
# HomeRow -- the application, for GNUstep.
#
# Needs the from-source stack gnustep-patches builds (its image, or its
# Scripts/build-gnustep.sh): clang, libobjc2 (gnustep-2.0 ABI), ARC; and
# FreeCoreData with its momc.
#
ifeq ($(GNUSTEP_MAKEFILES),)
  GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
ifeq ($(GNUSTEP_MAKEFILES),)
  $(error GNUSTEP_MAKEFILES is not set. Source GNUstep.sh or install gnustep-make.)
endif

include $(GNUSTEP_MAKEFILES)/common.make

VERSION = 0.1
PACKAGE_NAME = HomeRow
APP_NAME = HomeRow
HomeRow_APPLICATION_ICON = HomeRow.png

#
# Resources.  Languages, Lessons, Sounds and Themes are copied as whole folders, so a
# new language pack, course or theme is picked up without touching this file.
#
HomeRow_RESOURCE_FILES = \
    Resources/MainMenu.xib \
    Resources/CourseWindow.xib \
    Resources/CodeWindow.xib \
    Resources/StatsWindow.xib \
    Resources/PreferencesWindow.xib \
    Resources/LayoutChooser.xib \
    Resources/WelcomeWindow.xib \
    Resources/Hands.xib \
    Resources/HRHandLeft.svg \
    Resources/HRHandRight.svg \
    Resources/Code \
    Resources/HomeRow.png \
    Resources/Languages \
    Resources/Layouts \
    Resources/Lessons \
    Resources/Sounds \
    Resources/Themes

HomeRow_LANGUAGES = en
HomeRow_LOCALIZED_RESOURCE_FILES = Localizable.strings

# Compiled to HomeRow.momd by FreeCoreData's momc and added to the
# resources; see coredata-model.make.
HomeRow_XCDATAMODELD_FILES = HomeRow.xcdatamodeld

#
# Sources.  Engine/ is Foundation-only and is what HomeRowTests compiles.
#
HomeRow_OBJC_FILES = \
    $(wildcard Engine/*.m) \
    HRActivity.m \
    HRCloudAccount.m \
    HRAppDelegate.m \
    HRAppModel.m \
    HRChartView.m \
    HRCodeActivity.m \
    HRControlBar.m \
    HRCourseActivity.m \
    HRCourseWindowController.m \
    HRCodeWindowController.m \
    HRPlotView.m \
    HRPreferencesWindowController.m \
    HRStatTilesView.m \
    HRStatsWindowController.m \
    HRFreeTestActivity.m \
    HRHandsView.m \
    HRKeyboardDock.m \
    HRKeyboardView.m \
    HRLayoutChooserController.m \
    HRManagedObjects.m \
    HRMenuController.m \
    HRResultStore.m \
    HRResultsView.m \
    HRSmokeTest.m \
    HRSoundPlayer.m \
    HRStage.m \
    HRStoreMigration.m \
    HRSync.m \
    HRTestView.m \
    HRTheme.m \
    HRUpdater.m \
    HRWelcomeWindowController.m \
    main.m

# Oniguruma: exactly these -- the other .c files in that folder are
# #included by unicode.c.  See ThirdParty/oniguruma/README.HomeRow.
HomeRow_C_FILES = \
    ThirdParty/oniguruma/src/regerror.c \
    ThirdParty/oniguruma/src/regparse.c \
    ThirdParty/oniguruma/src/regext.c \
    ThirdParty/oniguruma/src/regcomp.c \
    ThirdParty/oniguruma/src/regexec.c \
    ThirdParty/oniguruma/src/regenc.c \
    ThirdParty/oniguruma/src/regsyntax.c \
    ThirdParty/oniguruma/src/regtrav.c \
    ThirdParty/oniguruma/src/regversion.c \
    ThirdParty/oniguruma/src/st.c \
    ThirdParty/oniguruma/src/unicode.c \
    ThirdParty/oniguruma/src/ascii.c \
    ThirdParty/oniguruma/src/utf8.c \
    ThirdParty/oniguruma/src/utf16_le.c \
    ThirdParty/oniguruma/src/unicode_unfold_key.c \
    ThirdParty/oniguruma/src/unicode_fold1_key.c \
    ThirdParty/oniguruma/src/unicode_fold2_key.c \
    ThirdParty/oniguruma/src/unicode_fold3_key.c

HomeRow_HEADER_FILES = $(wildcard Engine/*.h) $(wildcard *.h)

HomeRow_INCLUDE_DIRS = -IEngine -IThirdParty/oniguruma/src
HomeRow_GUI_LIBS += -lCoreData
# The hands are SVG, drawn by UDSVGKit through Opal (CoreGraphics) and
# corebase.
HomeRow_GUI_LIBS += -lUDSVGKitUI -lUDSVGKit -lopal -lgnustep-corebase
# Syncing: FreeCloudKit, over ODataKit.  Left out where it is not installed
# (HRCloudKit.h goes by its header too), and then Preferences says so.
include ../freecloudkit.make
HomeRow_GUI_LIBS += $(FREECLOUDKIT_LIBS)
# Windows: clock_gettime (HRClock, Oniguruma) is MinGW's winpthreads'.
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
HomeRow_GUI_LIBS += -lpthread
endif

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/coredata-model.make
include $(GNUSTEP_MAKEFILES)/application.make
-include GNUmakefile.postamble

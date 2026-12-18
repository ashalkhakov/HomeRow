#
# HomeRowTests -- the XCTest bundle, for GNUstep.
#
# The bundle compiles the sources it tests rather than linking the app:
# everything under ../HomeRow/Engine is Foundation-only by design, and
# HRResultStore needs CoreData but no AppKit.  The hands and the keyboard
# dock are AppKit's, and draw: with no display they run under xvfb-run.
#
#   make            build the bundle
#   make run-tests  build and run it (also: make check)
#
ifeq ($(GNUSTEP_MAKEFILES),)
  GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
ifeq ($(GNUSTEP_MAKEFILES),)
  $(error GNUSTEP_MAKEFILES is not set. Source GNUstep.sh or install gnustep-make.)
endif

include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = HomeRowTests
# Built and run, never installed: the app has no use for it.
HomeRowTests_STANDARD_INSTALL = no

HomeRowTests_OBJC_FILES = $(wildcard *.m)
HomeRowTests_OBJC_FILES += \
    $(wildcard ../HomeRow/Engine/*.m) \
    ../HomeRow/HRResultStore.m \
    ../HomeRow/HRStoreMigration.m \
    ../HomeRow/HRSync.m \
    ../HomeRow/HRCloudAccount.m \
    ../HomeRow/HRManagedObjects.m \
    ../HomeRow/HRHandsView.m \
    ../HomeRow/HRKeyboardDock.m \
    ../HomeRow/HRKeyboardView.m \
    ../HomeRow/HRTheme.m

HomeRowTests_RESOURCE_FILES = \
    ../HomeRow/Resources/Hands.xib \
    ../HomeRow/Resources/HRHandLeft.svg \
    ../HomeRow/Resources/HRHandRight.svg
HomeRowTests_NEEDS_GUI = yes

HomeRowTests_C_FILES = \
    ../HomeRow/ThirdParty/oniguruma/src/regerror.c \
    ../HomeRow/ThirdParty/oniguruma/src/regparse.c \
    ../HomeRow/ThirdParty/oniguruma/src/regext.c \
    ../HomeRow/ThirdParty/oniguruma/src/regcomp.c \
    ../HomeRow/ThirdParty/oniguruma/src/regexec.c \
    ../HomeRow/ThirdParty/oniguruma/src/regenc.c \
    ../HomeRow/ThirdParty/oniguruma/src/regsyntax.c \
    ../HomeRow/ThirdParty/oniguruma/src/regtrav.c \
    ../HomeRow/ThirdParty/oniguruma/src/regversion.c \
    ../HomeRow/ThirdParty/oniguruma/src/st.c \
    ../HomeRow/ThirdParty/oniguruma/src/unicode.c \
    ../HomeRow/ThirdParty/oniguruma/src/ascii.c \
    ../HomeRow/ThirdParty/oniguruma/src/utf8.c \
    ../HomeRow/ThirdParty/oniguruma/src/utf16_le.c \
    ../HomeRow/ThirdParty/oniguruma/src/unicode_unfold_key.c \
    ../HomeRow/ThirdParty/oniguruma/src/unicode_fold1_key.c \
    ../HomeRow/ThirdParty/oniguruma/src/unicode_fold2_key.c \
    ../HomeRow/ThirdParty/oniguruma/src/unicode_fold3_key.c

HomeRowTests_INCLUDE_DIRS = -I../HomeRow -I../HomeRow/Engine -I../HomeRow/ThirdParty/oniguruma/src

include ../freecloudkit.make
# Windows names every library a bundle uses when it is linked.
HomeRowTests_BUNDLE_LIBS += -lXCTest -lCoreData -lUDSVGKitUI -lUDSVGKit -lopal -lgnustep-corebase $(FREECLOUDKIT_LIBS) $(GUI_LIBS)
# Windows: clock_gettime (HRClock, Oniguruma) is MinGW's winpthreads'.
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
HomeRowTests_BUNDLE_LIBS += -lpthread
endif

# The data model, compiled by FreeCoreData's momc; see ../HomeRow/GNUmakefile.
HomeRowTests_XCDATAMODELD_FILES = ../HomeRow/HomeRow.xcdatamodeld

XCTEST ?= xctest
XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/coredata-model.make
include $(GNUSTEP_MAKEFILES)/bundle.make
-include GNUmakefile.postamble

.PHONY: run-tests
# gnustep-make declares check with a double colon; this adds to it
check:: run-tests
run-tests: all
	@echo "Running XCTest bundle: $(BUNDLE_NAME)"
	. $(GNUSTEP_MAKEFILES)/GNUstep.sh; \
	HR_LANGUAGES_DIR="$(CURDIR)/../HomeRow/Resources/Languages" \
	HR_LESSONS_DIR="$(CURDIR)/../HomeRow/Resources/Lessons" \
	HR_LAYOUTS_DIR="$(CURDIR)/../HomeRow/Resources/Layouts" \
	HR_TEXTMATE_FIXTURES_DIR="$(CURDIR)/Fixtures/textmate" \
	HR_CODE_DIR="$(CURDIR)/../HomeRow/Resources/Code" \
	$(XVFB) $(XCTEST) "$(BUNDLE_NAME).bundle"

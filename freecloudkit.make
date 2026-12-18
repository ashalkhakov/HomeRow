# What HomeRow links to sync, on GNUstep: FreeCloudKit, and ODataKit's
# libraries under it.  FREECLOUDKIT_LIBS is empty where FreeCloudKit is not
# installed.  Included after gnustep-make's common.make.
ifneq ($(firstword $(wildcard $(foreach d,$(GNUSTEP_LOCAL_HEADERS) $(GNUSTEP_SYSTEM_HEADERS) $(GNUSTEP_USER_HEADERS),$(d)/FreeCloudKit/CloudKit.h))),)
FREECLOUDKIT_LIBS = -lFreeCloudKit -lODataSync -lODataIncrementalStore -lODataKit -ldispatch
endif

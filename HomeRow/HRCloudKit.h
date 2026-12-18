/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
/* CloudKit, by Apple's names, whosever it is:
 *
 *   FreeCloudKit's, which keeps the records on a server of one's own, on
 *   the Mac as on GNUstep.  HR_FREECLOUDKIT is 1.
 *   Apple's, which keeps them in iCloud: a build with HR_ICLOUD defined
 *   (Makefile.apple icloud), since macOS lets only a signed copy at it.
 *
 * HR_CLOUDKIT is 1 for either; with neither there is nothing to sync by. */
#import <CoreData/CoreData.h>
#if !defined(HR_ICLOUD) && __has_include(<FreeCloudKit/CloudKit.h>)
#import <FreeCloudKit/CloudKit.h>
#define HR_CLOUDKIT 1
#define HR_FREECLOUDKIT 1
#elif __has_include(<CloudKit/CloudKit.h>)
#import <CloudKit/CloudKit.h>
#define HR_CLOUDKIT 1
#endif

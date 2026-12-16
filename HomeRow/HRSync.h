/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import <Foundation/Foundation.h>

@class HRResultStore;

/* Posted on the main thread, object: the HRSync, when what it says changed. */
extern NSString * const HRSyncDidChangeNotification;

typedef NS_ENUM(NSInteger, HRSyncState) {
    HRSyncUnavailable,   /* this copy of HomeRow cannot */
    HRSyncOff,
    HRSyncWaiting,       /* on, and nothing heard yet */
    HRSyncUnderWay,
    HRSyncUpToDate,
    HRSyncFailed         /* it tries again by itself */
};

/* Keeping the results alike on all of one's computers, through iCloud: by
 * CloudKit, which mirrors the store (HRResultStore).  Off until it is turned
 * on.  What the rows must be like for that is said in HRManagedObjects.h. */
@interface HRSync : NSObject

/* Where HomeRow's records are kept in iCloud: the container every copy
 * signed for iCloud names in its entitlements (HomeRow-iCloud.entitlements). */
+ (NSString *)cloudContainerIdentifier;
/* This copy was built with CloudKit and signed for that container.  CloudKit
 * stops an app that was not, so nothing of it is touched then. */
+ (BOOL)isAvailable;
/* The container the store is to be opened with: nil while sync is off or
 * cannot be. */
+ (NSString *)cloudContainerToOpenWith;

- (instancetype)initWithStore:(HRResultStore *)store;

@property (nonatomic, readonly) HRSyncState state;
/* When a computer last sent or fetched everything there was; nil: not since
 * launch. */
@property (nonatomic, readonly) NSDate *lastDate;
/* One line for a person: how it stands, and what to do when it fails. */
@property (nonatomic, readonly) NSString *statusText;

- (BOOL)isOn;
/* Remembered, and done at once.  NO: the store could not be opened that way,
 * and all is as it was. */
- (BOOL)setOn:(BOOL)on error:(NSError **)error;

/* For a developer, once for each version of the model: has CloudKit's
 * development environment make every record type and field, also those no
 * row has used yet, before they are deployed to production.  Slow. */
- (BOOL)initializeCloudSchema:(NSError **)error;

/* What CloudKit reports as it works: something began, or ended. */
- (void)noteBegan;
- (void)noteEndedAt:(NSDate *)date error:(NSError *)error;

@end

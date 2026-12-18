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
@class HRCloudAccount;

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

/* Keeping the results alike on all of one's computers: by CloudKit, which
 * mirrors the store (HRResultStore) to a server of one's own, or to iCloud
 * (HRCloudKit.h).  Off until it is turned on.  What the rows must be like for
 * that is said in HRManagedObjects.h.
 *
 * Mirrored results belong to an account, and leave the computer with it.  So
 * syncing is turned off before the account goes: what is here stays here, and
 * goes on being synced when the same account is back. */
@interface HRSync : NSObject

/* Where HomeRow's records are kept: the container's name on a server, and in
 * iCloud, where every copy signed for it names it in its entitlements
 * (HomeRow-iCloud.entitlements). */
+ (NSString *)cloudContainerIdentifier;
/* This copy was built with a CloudKit.  Apple's stops an app that was not
 * signed for that container, so nothing of it is touched then. */
+ (BOOL)isAvailable;
/* The container the store is to be opened with: nil while sync is off or
 * cannot be. */
+ (NSString *)cloudContainerToOpenWith;

- (instancetype)initWithStore:(HRResultStore *)store;

/* The server, and who is signed in to it; nil with iCloud, where that is the
 * system's. */
@property (nonatomic, readonly) HRCloudAccount *account;

@property (nonatomic, readonly) HRSyncState state;
/* When a computer last sent or fetched everything there was; nil: not since
 * launch. */
@property (nonatomic, readonly) NSDate *lastDate;
/* One line for a person: how it stands, and what to do when it fails. */
@property (nonatomic, readonly) NSString *statusText;

- (BOOL)isOn;
/* It can be turned on now: somebody is signed in, if anybody has to be. */
- (BOOL)canBeOn;
/* The results here were synced as another user, or through another server:
 * turned on, they make way for this account's. */
- (BOOL)wouldReplaceResults;
/* Remembered, and done at once.  NO: the store could not be opened that way,
 * and all is as it was. */
- (BOOL)setOn:(BOOL)on error:(NSError **)error;

/* Both turn syncing off first.  NO: it could not be, and all is as it was;
 * or (no error) that is no address. */
- (BOOL)changeServer:(NSString *)address error:(NSError **)error;
- (BOOL)signOut:(NSError **)error;

/* Once for each version of the model: gives the server HomeRow's data model,
 * by whoever is signed in and may (iCloud: has its development environment
 * make every record type and field, also those no row has used yet, before
 * they are deployed to production).  Slow. */
- (BOOL)initializeCloudSchema:(NSError **)error;

/* What CloudKit reports as it works: something began, or ended. */
- (void)noteBegan;
- (void)noteEndedAt:(NSDate *)date error:(NSError *)error;

@end

/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRSync.h"
#import "HRResultStore.h"
#import "HRCloudAccount.h"
#import "HRCloudKit.h"
#if __has_include(<Security/SecTask.h>)
#import <Security/Security.h>
#endif

#define HRLoc(key) NSLocalizedString(key, nil)

NSString * const HRSyncDidChangeNotification = @"HRSyncDidChange";
static NSString * const HRSyncDefaultsKey = @"HRSync";
static NSString * const HRSyncOwnerDefaultsKey = @"HRSyncOwner";   /* whose the results here are */

@implementation HRSync
{
    HRResultStore *_store;
    NSError *_error;
}

+ (NSString *)cloudContainerIdentifier
{
    return @"iCloud.org.homerow.HomeRow";
}

+ (BOOL)isAvailable
{
#if HR_FREECLOUDKIT
    return YES;
#elif HR_CLOUDKIT && __has_include(<Security/SecTask.h>)
    SecTaskRef task = SecTaskCreateFromSelf(NULL);
    if (!task) return NO;
    id containers = CFBridgingRelease(SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.developer.icloud-container-identifiers"), NULL));
    CFRelease(task);
    return [containers isKindOfClass:[NSArray class]] && [containers containsObject:[self cloudContainerIdentifier]];
#else
    return NO;
#endif
}

+ (BOOL)isWanted
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:HRSyncDefaultsKey];
}

+ (NSString *)cloudContainerToOpenWith
{
    return [self isWanted] && [self isAvailable] ? [self cloudContainerIdentifier] : nil;
}

- (instancetype)initWithStore:(HRResultStore *)store
{
    if ((self = [super init])) {
        _store = store;
        _state = [self stateAtRest];
        _account = [[HRCloudAccount alloc] initWithContainerIdentifier:[HRSync cloudContainerIdentifier]];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        if (_account) [center addObserver:self selector:@selector(accountDidChange:) name:HRCloudAccountDidChangeNotification object:_account];
#if HR_CLOUDKIT
        [center addObserver:self selector:@selector(cloudEventDidChange:)
                       name:NSPersistentCloudKitContainerEventChangedNotification object:nil];
#endif
#if HR_FREECLOUDKIT
        [center addObserver:self selector:@selector(storeWasEmptied:)
                       name:NSCloudKitMirroringDelegateDidResetSyncNotificationName object:nil];
#endif
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (HRSyncState)stateAtRest
{
    if (_store.cloudContainerIdentifier) return HRSyncWaiting;
    return [HRSync isAvailable] ? HRSyncOff : HRSyncUnavailable;
}

- (BOOL)isOn
{
    return _store.cloudContainerIdentifier != nil;
}

- (BOOL)canBeOn
{
    return [HRSync isAvailable] && (!_account || _account.state == HRCloudAccountSignedIn);
}

- (BOOL)wouldReplaceResults
{
    NSString *owner = [[NSUserDefaults standardUserDefaults] stringForKey:HRSyncOwnerDefaultsKey];
    return ![self isOn] && owner && _account.owner && ![owner isEqualToString:_account.owner];
}

- (BOOL)changeServer:(NSString *)address error:(NSError **)error
{
    if ([address isEqualToString:_account.server ?: @""]) return YES;
    if ([self isOn] && ![self setOn:NO error:error]) return NO;
    return [_account setServer:address];
}

- (BOOL)signOut:(NSError **)error
{
    if ([self isOn] && ![self setOn:NO error:error]) return NO;
    [_account signOut];
    return YES;
}

- (BOOL)setOn:(BOOL)on error:(NSError **)error
{
    if (on && ![self canBeOn]) return NO;
    if (![_store reopenWithCloudContainer:(on ? [HRSync cloudContainerIdentifier] : nil) error:error]) return NO;
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:HRSyncDefaultsKey];
    if (on && _account.owner) [[NSUserDefaults standardUserDefaults] setObject:_account.owner forKey:HRSyncOwnerDefaultsKey];
    _lastDate = nil;
    [self become:[self stateAtRest] error:nil];
    return YES;
}

- (BOOL)initializeCloudSchema:(NSError **)error
{
#if HR_CLOUDKIT
    return [self isOn] && [(NSPersistentCloudKitContainer *)_store.container
        initializeCloudKitSchemaWithOptions:NSPersistentCloudKitContainerSchemaInitializationOptionsNone error:error];
#else
    return NO;
#endif
}

- (void)become:(HRSyncState)state error:(NSError *)error
{
    _state = state;
    _error = error;
    [[NSNotificationCenter defaultCenter] postNotificationName:HRSyncDidChangeNotification object:self];
}

- (void)accountDidChange:(NSNotification *)notification
{
    [[NSNotificationCenter defaultCenter] postNotificationName:HRSyncDidChangeNotification object:self];
}

- (void)noteBegan
{
    if (_state != HRSyncUnderWay) [self become:HRSyncUnderWay error:nil];
}

- (void)noteEndedAt:(NSDate *)date error:(NSError *)error
{
    if (!error) _lastDate = date;
    [self become:(error ? HRSyncFailed : HRSyncUpToDate) error:error];
}

#if HR_CLOUDKIT
- (void)cloudEventDidChange:(NSNotification *)notification
{
    if ([notification object] != _store.container) return;
    NSPersistentCloudKitContainerEvent *event = [notification userInfo][NSPersistentCloudKitContainerEventUserInfoKey];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![self isOn]) return;   /* the last word of one that was turned off */
        if (!event.endDate) { [self noteBegan]; return; }
        /* ready to sync is not synced: the fetching comes next */
        if (event.succeeded && event.type == NSPersistentCloudKitContainerEventTypeSetup) { [self become:HRSyncWaiting error:nil]; return; }
        [self noteEndedAt:event.endDate error:event.error];
        if (event.succeeded && event.type == NSPersistentCloudKitContainerEventTypeImport) [self->_store takeInChangesFromElsewhere];
    });
}
#endif

#if HR_FREECLOUDKIT
/* The results here were another account's, and made way for this one's. */
- (void)storeWasEmptied:(NSNotification *)notification
{
    if ([notification object] != _store.container) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_store takeInBeingEmptied];
    });
}
#endif

- (NSString *)textForError
{
#if HR_FREECLOUDKIT
    if ([[_error domain] isEqualToString:CKErrorDomain]) {
        switch ([_error code]) {
            case CKErrorNotAuthenticated:
                return HRLoc(@"The server did not let you in: sign out, and in again.");
            case CKErrorBadContainer:
                return HRLoc(@"The server has not been given HomeRow's data model yet.");
            case CKErrorIncompatibleVersion:
                return HRLoc(@"The server has the data model of an older HomeRow: it needs this one's.");
            case CKErrorNetworkUnavailable:
            case CKErrorNetworkFailure:
                return HRLoc(@"The server cannot be reached. HomeRow tries again when it can.");
            default:
                break;
        }
    }
    return [NSString stringWithFormat:HRLoc(@"The server did not take it: %@"), [_error localizedDescription]];
#else
#if HR_CLOUDKIT
    if ([[_error domain] isEqualToString:CKErrorDomain]) {
        switch ([_error code]) {
            case CKErrorNotAuthenticated:
                return HRLoc(@"Sign in to iCloud in System Settings, and allow HomeRow there.");
            case CKErrorQuotaExceeded:
                return HRLoc(@"Your iCloud storage is full.");
            case CKErrorNetworkUnavailable:
            case CKErrorNetworkFailure:
                return HRLoc(@"iCloud cannot be reached. HomeRow tries again when it can.");
            default:
                break;
        }
    }
#endif
    return [NSString stringWithFormat:HRLoc(@"iCloud did not take it: %@"), [_error localizedDescription]];
#endif
}

- (NSString *)statusText
{
    switch (_state) {
        case HRSyncUnavailable: return HRLoc(@"This copy of HomeRow cannot sync.");
        case HRSyncOff:         return HRLoc(@"Your results stay on this computer.");
        case HRSyncWaiting:     return (_account ? HRLoc(@"Waiting for the server.") : HRLoc(@"Waiting for iCloud."));
        case HRSyncUnderWay:    return HRLoc(@"Syncing…");
        case HRSyncFailed:      return [self textForError];
        case HRSyncUpToDate:    break;
    }
    return [NSString stringWithFormat:HRLoc(@"Up to date, %@."),
            [NSDateFormatter localizedStringFromDate:_lastDate dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]];
}

@end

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
#if __has_include(<CloudKit/CloudKit.h>)
#import <CloudKit/CloudKit.h>
#define HR_CLOUDKIT 1
#endif
#if __has_include(<Security/SecTask.h>)
#import <Security/Security.h>
#endif

#define HRLoc(key) NSLocalizedString(key, nil)

NSString * const HRSyncDidChangeNotification = @"HRSyncDidChange";
static NSString * const HRSyncDefaultsKey = @"HRSync";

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
#if HR_CLOUDKIT && __has_include(<Security/SecTask.h>)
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
#if HR_CLOUDKIT
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(cloudEventDidChange:)
                                                     name:NSPersistentCloudKitContainerEventChangedNotification object:nil];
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

- (BOOL)setOn:(BOOL)on error:(NSError **)error
{
    if (on && ![HRSync isAvailable]) return NO;
    if (![_store reopenWithCloudContainer:(on ? [HRSync cloudContainerIdentifier] : nil) error:error]) return NO;
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:HRSyncDefaultsKey];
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
        [self noteEndedAt:event.endDate error:event.error];
        if (event.succeeded && event.type == NSPersistentCloudKitContainerEventTypeImport) [self->_store takeInChangesFromElsewhere];
    });
}
#endif

- (NSString *)textForError
{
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
}

- (NSString *)statusText
{
    switch (_state) {
        case HRSyncUnavailable: return HRLoc(@"This copy of HomeRow cannot use iCloud.");
        case HRSyncOff:         return HRLoc(@"Your results stay on this computer.");
        case HRSyncWaiting:     return HRLoc(@"Waiting for iCloud.");
        case HRSyncUnderWay:    return HRLoc(@"Syncing…");
        case HRSyncFailed:      return [self textForError];
        case HRSyncUpToDate:    break;
    }
    return [NSString stringWithFormat:HRLoc(@"Up to date, %@."),
            [NSDateFormatter localizedStringFromDate:_lastDate dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]];
}

@end

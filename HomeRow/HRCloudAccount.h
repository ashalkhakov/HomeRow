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

/* Posted on the main thread, object: the HRCloudAccount, when anything it
 * says changed. */
extern NSString * const HRCloudAccountDidChangeNotification;

typedef NS_ENUM(NSInteger, HRCloudAccountState) {
    HRCloudAccountNoServer,      /* no address given yet */
    HRCloudAccountAsking,        /* the server is being asked how one signs in */
    HRCloudAccountUnreachable,   /* it did not say */
    HRCloudAccountUnsupported,   /* it wants a password, which HomeRow has no field for */
    HRCloudAccountSignedOut,
    HRCloudAccountSigningIn,     /* a code is to be entered in the browser, once there is one */
    HRCloudAccountSignedIn       /* or the server asks for no one */
};

/* The server the results are synced through, and who is signed in to it: what
 * iCloud and System Settings are to Apple's CloudKit, and FreeCloudKit leaves
 * to the app.  Signing in is in the browser, with a code shown here. */
@interface HRCloudAccount : NSObject

/* nil where the system signs in (iCloud), and where nothing can sync. */
- (instancetype)initWithContainerIdentifier:(NSString *)identifier;

@property (nonatomic, readonly) HRCloudAccountState state;
/* Its address; nil: none given. */
@property (nonatomic, readonly) NSString *server;
/* An address as a person types it, remembered; empty: none.  NO: it is no
 * address, and all is as it was. */
- (BOOL)setServer:(NSString *)address;

/* nil when nobody is signed in, or the server asks for no one. */
@property (nonatomic, readonly) NSString *userName;
/* Whose the results synced now are: this user's on this server.  nil while
 * nobody can say. */
@property (nonatomic, readonly) NSString *owner;

/* While signing in: what to enter, and where (the page has it filled in, if
 * the server's sign-in can do that). */
@property (nonatomic, readonly) NSString *code;
@property (nonatomic, readonly) NSURL *page;

/* Asks the server how one signs in, when that is not known yet. */
- (void)refresh;
- (void)signIn;
- (void)cancelSignIn;
- (void)signOut;

/* One line for a person: who is signed in, or what is to be done. */
@property (nonatomic, readonly) NSString *statusText;

@end

/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRCloudAccount.h"
#import "HRCloudKit.h"

#define HRLoc(key) NSLocalizedString(key, nil)

NSString * const HRCloudAccountDidChangeNotification = @"HRCloudAccountDidChange";

#if HR_FREECLOUDKIT

/* FreeCloudKit's own key: one given to every app (defaults write -g) counts
 * too, until HomeRow is given another. */
static NSString * const HRServerDefaultsKey = @"FCLServer";

@interface HRCloudAccount () <FCLAccountDelegate>
@end

@implementation HRCloudAccount
{
    CKContainer *_container;
    BOOL _asking, _signingIn;
    NSError *_error;   /* why the last thing tried did not work */
}

- (instancetype)initWithContainerIdentifier:(NSString *)identifier
{
    if ((self = [super init])) {
        _container = [CKContainer containerWithIdentifier:identifier];
        _container.accountDelegate = self;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accountDidChange:)
                                                     name:CKAccountChangedNotification object:_container];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)changed
{
    [[NSNotificationCenter defaultCenter] postNotificationName:HRCloudAccountDidChangeNotification object:self];
}

- (void)accountDidChange:(NSNotification *)notification
{
    [self changed];
}

- (HRCloudAccountState)state
{
    if (!_container.serviceRoot) return HRCloudAccountNoServer;
    if (_signingIn) return HRCloudAccountSigningIn;
    switch (_container.signInKind) {
        case ODataSignInUnknown:  return _error && !_asking ? HRCloudAccountUnreachable : HRCloudAccountAsking;
        case ODataSignInPassword: return HRCloudAccountUnsupported;
        case ODataSignInNone:     return HRCloudAccountSignedIn;
        case ODataSignInOpenID:   break;
    }
    return _container.accountName ? HRCloudAccountSignedIn : HRCloudAccountSignedOut;
}

#pragma mark - The server

- (NSString *)server
{
    NSString *said = [[NSUserDefaults standardUserDefaults] stringForKey:HRServerDefaultsKey];
    return [said length] > 0 ? said : nil;
}

- (BOOL)setServer:(NSString *)address
{
    address = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([address length] > 0) {
        if ([address rangeOfString:@"://"].location == NSNotFound) address = [@"https://" stringByAppendingString:address];
        NSURL *url = [NSURL URLWithString:address];
        NSString *scheme = [[url scheme] lowercaseString];
        if ([[url host] length] == 0 || !([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"])) return NO;
        [[NSUserDefaults standardUserDefaults] setObject:address forKey:HRServerDefaultsKey];
    } else {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:HRServerDefaultsKey];
    }
    [self stopSigningIn];
    _error = nil;
    _asking = NO;
    _container.serviceRoot = nil;   /* none of the code's own: it reads the defaults again, and says so */
    [self refresh];
    return YES;
}

- (void)refresh
{
    if (_asking || !_container.serviceRoot || _container.signInKind != ODataSignInUnknown) return;
    _asking = YES;
    NSURL *asked = _container.serviceRoot;
    [_container accountStatusWithCompletionHandler:^(CKAccountStatus status, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![asked isEqual:self->_container.serviceRoot]) return;   /* another by now */
            self->_asking = NO;
            self->_error = status == CKAccountStatusCouldNotDetermine ? error : nil;
            [self changed];
        });
    }];
    [self changed];
}

#pragma mark - Who is signed in

- (NSString *)userName
{
    return _container.accountName;
}

- (NSString *)owner
{
    if (self.state != HRCloudAccountSignedIn) return nil;
    return [NSString stringWithFormat:@"%@ %@", [_container.serviceRoot absoluteString], self.userName ?: @""];
}

- (void)signIn
{
    if (self.state != HRCloudAccountSignedOut) return;
    _signingIn = YES;
    _error = nil;
    [_container signIn];
    [self changed];
}

- (void)stopSigningIn
{
    if (!_signingIn) return;
    [_container cancelSignIn];
    _signingIn = NO;
    _code = nil;
    _page = nil;
}

- (void)cancelSignIn
{
    [self stopSigningIn];
    [self changed];
}

- (void)signOut
{
    [self stopSigningIn];
    _error = nil;
    [_container signOut];   /* and the container tells of it */
}

- (void)container:(CKContainer *)container showSignInCode:(NSString *)code page:(NSURL *)page completePage:(NSURL *)completePage
{
    if (!_signingIn) return;
    _code = [code copy];
    _page = completePage ?: page;
    [self changed];
}

- (void)containerDidSignIn:(CKContainer *)container
{
    _signingIn = NO;
    _code = nil;
    _page = nil;
    _error = nil;
    [self changed];
}

- (void)container:(CKContainer *)container signInDidFail:(NSError *)error
{
    _signingIn = NO;
    _code = nil;
    _page = nil;
    _error = error;
    [self changed];
}

- (NSString *)statusText
{
    switch (self.state) {
        case HRCloudAccountNoServer:    return HRLoc(@"Give the address of your server.");
        case HRCloudAccountAsking:      return HRLoc(@"Asking the server…");
        case HRCloudAccountUnreachable: return HRLoc(@"The server cannot be reached.");
        case HRCloudAccountUnsupported: return HRLoc(@"The server wants a password, which HomeRow cannot give.");
        case HRCloudAccountSigningIn:
            return _code ? [NSString stringWithFormat:HRLoc(@"Enter %@ in your browser."), _code] : HRLoc(@"Asking the server…");
        case HRCloudAccountSignedOut:   return _error ? [_error localizedDescription] : HRLoc(@"Not signed in.");
        case HRCloudAccountSignedIn:    break;
    }
    return self.userName ?: HRLoc(@"No need to sign in.");
}

@end

#else

@implementation HRCloudAccount

- (instancetype)initWithContainerIdentifier:(NSString *)identifier { return nil; }
- (BOOL)setServer:(NSString *)address { return NO; }
- (void)refresh {}
- (void)signIn {}
- (void)cancelSignIn {}
- (void)signOut {}

@end

#endif

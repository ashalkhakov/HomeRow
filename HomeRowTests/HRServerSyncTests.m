/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import <XCTest/XCTest.h>
#import "HRCloudKit.h"
#if HR_FREECLOUDKIT
#import "HRCloudAccount.h"
#import "HRResultStore.h"
#import "HRSync.h"
#import "HRTestConfiguration.h"
#import "HRTestSummary.h"
#import "HRCourseRun.h"

/* Nothing of a test's goes into the Keychain. */
@interface HRTestSecrets : NSObject <ODataSecretStoring>
@end

@implementation HRTestSecrets
{
    NSMutableDictionary *_secrets;
}

- (NSDictionary *)secretsForAccount:(NSString *)account
{
    @synchronized (self) { return _secrets[account]; }
}

- (BOOL)setSecrets:(NSDictionary *)secrets forAccount:(NSString *)account
{
    @synchronized (self) {
        if (!_secrets) _secrets = [NSMutableDictionary dictionary];
        _secrets[account] = secrets;
    }
    return YES;
}

@end

/* Two computers that sync through a server of one's own: FreeCloudKit's
 * fcl-serve, started by the test (HR_FCL_SERVE, or the one on the PATH).
 * With none there is nothing to test, and the log says so. */
@interface HRServerSyncTests : XCTestCase
@end

@implementation HRServerSyncTests
{
    NSURL *_folder;
    NSTask *_server;
    NSString *_address;
}

- (NSString *)serverTool
{
    NSDictionary *environment = [[NSProcessInfo processInfo] environment];
    if (environment[@"HR_FCL_SERVE"]) return environment[@"HR_FCL_SERVE"];
    for (NSString *folder in [environment[@"PATH"] componentsSeparatedByString:@":"]) {
        NSString *path = [folder stringByAppendingPathComponent:@"fcl-serve"];
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

- (CKContainer *)cloud
{
    return [CKContainer containerWithIdentifier:[HRSync cloudContainerIdentifier]];
}

- (void)forgetSettings
{
    for (NSString *key in @[@"FCLServer", @"HRSync", @"HRSyncOwner"]) [[NSUserDefaults standardUserDefaults] removeObjectForKey:key];
}

- (void)setUp
{
    [super setUp];
    [self forgetSettings];
    _folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[[NSUUID UUID] UUIDString] isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:[_folder URLByAppendingPathComponent:@"server"] withIntermediateDirectories:YES
                                              attributes:nil error:NULL];
    [self cloud].secrets = [[HRTestSecrets alloc] init];
}

- (void)tearDown
{
    if ([_server isRunning]) [_server terminate];
    [_server waitUntilExit];
    [self forgetSettings];
    [self cloud].serviceRoot = nil;
    [[NSFileManager defaultManager] removeItemAtURL:_folder error:NULL];
    [super tearDown];
}

- (BOOL)waitUntil:(BOOL (^)(void))done
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done()) {
        if ([deadline timeIntervalSinceNow] < 0) return NO;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return YES;
}

- (BOOL)startServer
{
    NSString *tool = [self serverTool];
    if (!tool) {
        NSLog(@"HomeRow: no fcl-serve, so syncing through a server is not tested");
        return NO;
    }
    for (int attempt = 0; attempt < 5; attempt++) {
        unsigned port = 20000 + arc4random() % 30000;
        _address = [NSString stringWithFormat:@"http://127.0.0.1:%u/", port];
        _server = [[NSTask alloc] init];
        [_server setLaunchPath:tool];
        [_server setArguments:@[@"-Port", [NSString stringWithFormat:@"%u", port], @"-ServiceRoot", _address, @"-AccessLog", @"NO", @"-LogLevel", @"warn",
                                @"-StoreURL", [[_folder URLByAppendingPathComponent:@"server"] path], @"-Console", @"NO", @"-Administrators", @"*"]];
        [_server launch];
        NSURL *health = [NSURL URLWithString:[_address stringByAppendingString:@"health"]];
        if ([self waitUntil:^BOOL { return ![self->_server isRunning] || [NSData dataWithContentsOfURL:health] != nil; }] && [_server isRunning]) return YES;
        if ([_server isRunning]) [_server terminate];
    }
    XCTFail(@"fcl-serve did not start");
    return NO;
}

- (HRResultStore *)computer:(NSString *)name
{
    NSError *e = nil;
    HRResultStore *store = [[HRResultStore alloc] initWithStoreURL:[_folder URLByAppendingPathComponent:[name stringByAppendingString:@".sqlite"]]
                                                            bundle:[NSBundle bundleForClass:[self class]] device:name cloudContainer:nil error:&e];
    XCTAssertNotNil(store, @"%@", e);
    return store;
}

- (void)typeAt:(double)wpm on:(HRResultStore *)store
{
    HRTestSummary *s = [[HRTestSummary alloc] init];
    s.wpm = wpm;
    NSError *e = nil;
    XCTAssertNotNil([store recordSummary:s configuration:[HRTestConfiguration defaultConfiguration] date:nil error:&e], @"%@", e);
}

- (NSArray *)speedsOn:(HRResultStore *)store
{
    NSArray *speeds = [[store recentResultsWithLimit:0 error:NULL] valueForKey:@"wpm"];
    return [speeds sortedArrayUsingSelector:@selector(compare:)];
}

- (void)sync:(HRResultStore *)store
{
    NSError *e = nil;
    XCTAssertTrue([(NSPersistentCloudKitContainer *)store.container syncAndWait:&e], @"%@", e);
}

/* What the one has, the other comes to have, as the app hears of it: by what
 * the container reports on the main thread. */
- (void)expect:(NSArray *)speeds on:(HRResultStore *)store
{
    XCTAssertTrue([self waitUntil:^BOOL { return [[self speedsOn:store] isEqualToArray:speeds]; }], @"%@, not %@", [self speedsOn:store], speeds);
}

- (void)testTwoComputersKeepOneHistory
{
    if (![self startServer]) return;
    NSError *e = nil;
    HRResultStore *desk = [self computer:@"desk"], *lap = [self computer:@"lap"];
    HRSync *deskSync = [[HRSync alloc] initWithStore:desk], *lapSync = [[HRSync alloc] initWithStore:lap];
    XCTAssertTrue([HRSync isAvailable]);
    XCTAssertEqual(deskSync.account.state, HRCloudAccountNoServer);
    XCTAssertFalse([deskSync canBeOn]);

    /* a history from before there was any syncing */
    [self typeAt:30 on:desk];
    [self typeAt:40 on:desk];
    XCTAssertTrue([desk noteLessonStarted:1 title:@"One" inCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertTrue([desk setLessonIndex:1 stepIndex:2 forCourse:@"q.typ" error:&e], @"%@", e);
    [self typeAt:50 on:lap];
    XCTAssertTrue([lap noteLessonStarted:1 title:@"One" inCourse:@"q.typ" error:&e], @"%@", e);

    /* the server, as one types it */
    XCTAssertFalse([deskSync changeServer:@"ftp://nowhere" error:NULL]);
    XCTAssertNil(deskSync.account.server);
    NSString *typed = [NSString stringWithFormat:@" %@ ", _address];
    XCTAssertTrue([deskSync changeServer:typed error:&e], @"%@", e);
    XCTAssertEqualObjects(deskSync.account.server, _address);
    XCTAssertTrue([self waitUntil:^BOOL { return deskSync.account.state == HRCloudAccountSignedIn; }], @"%@", deskSync.account.statusText);
    XCTAssertTrue([deskSync canBeOn]);

    /* not before the server has the data model, and it says so */
    XCTAssertTrue([deskSync setOn:YES error:&e], @"%@", e);
    XCTAssertTrue([self waitUntil:^BOOL { return deskSync.state == HRSyncFailed; }]);
    XCTAssertTrue([deskSync.statusText rangeOfString:@"data model"].location != NSNotFound, @"%@", deskSync.statusText);
    XCTAssertTrue([deskSync initializeCloudSchema:&e], @"%@", e);
    [self sync:desk];
    XCTAssertTrue([self waitUntil:^BOOL { return deskSync.state == HRSyncUpToDate; }], @"%@", deskSync.statusText);
    [self expect:@[@30, @40] on:desk];

    XCTAssertTrue([lapSync setOn:YES error:&e], @"%@", e);
    [self sync:lap];
    [self sync:desk];
    [self expect:@[@30, @40, @50] on:lap];
    [self expect:@[@30, @40, @50] on:desk];
    for (HRResultStore *each in @[desk, lap]) {
        XCTAssertEqual([(HRLessonTally *)[each lessonTalliesForCourse:@"q.typ"][@1] attempts], (NSInteger)2);
        XCTAssertEqualObjects([each progressForCourse:@"q.typ"].stepIndex, @2);
    }

    /* the same file read in on both: one of each is left, the same one */
    HRTestSummary *s = [[HRTestSummary alloc] init];
    s.wpm = 60;
    HRResultStore *old = [self computer:@"old"];
    XCTAssertNotNil([old recordSummary:s configuration:[HRTestConfiguration defaultConfiguration] date:nil error:&e], @"%@", e);
    NSArray *file = [old exportRecords];
    XCTAssertEqual([desk importRecords:file duplicates:NULL error:&e], (NSUInteger)1, @"%@", e);
    XCTAssertEqual([lap importRecords:file duplicates:NULL error:&e], (NSUInteger)1, @"%@", e);
    for (int i = 0; i < 2; i++) { [self sync:desk]; [self sync:lap]; [self expect:@[@30, @40, @50, @60] on:lap]; }
    [self sync:desk];
    [self expect:@[@30, @40, @50, @60] on:desk];

    /* off: what is here stays, and what is done meanwhile goes later */
    XCTAssertTrue([lapSync setOn:NO error:&e], @"%@", e);
    XCTAssertEqual(lapSync.state, HRSyncOff);
    XCTAssertEqualObjects([self speedsOn:lap], (@[@30, @40, @50, @60]));
    [self typeAt:70 on:lap];
    XCTAssertTrue([lap deleteResult:[[lap recentResultsWithLimit:0 error:NULL] lastObject] error:&e], @"%@", e);
    NSArray *left = [self speedsOn:lap];
    XCTAssertEqual([left count], (NSUInteger)4);
    [self sync:desk];
    XCTAssertEqual([[self speedsOn:desk] count], (NSUInteger)4, @"not while it is off");
    /* started anew meanwhile, as the app is */
    lap = [self computer:@"lap"];
    XCTAssertFalse(lap.didSetAsideUnreadableStore);
    XCTAssertEqualObjects([self speedsOn:lap], left);
    lapSync = [[HRSync alloc] initWithStore:lap];
    XCTAssertFalse([lapSync wouldReplaceResults]);
    XCTAssertTrue([lapSync setOn:YES error:&e], @"%@", e);
    [self sync:lap];
    [self sync:desk];
    [self expect:left on:lap];
    [self expect:left on:desk];

    /* another server: syncing stops first, nothing leaves, and one is asked */
    XCTAssertTrue([lapSync changeServer:[_address stringByReplacingOccurrencesOfString:@"127.0.0.1" withString:@"localhost"] error:&e], @"%@", e);
    XCTAssertFalse([lapSync isOn]);
    XCTAssertEqualObjects([self speedsOn:lap], left);
    XCTAssertTrue([self waitUntil:^BOOL { return [lapSync canBeOn]; }], @"%@", lapSync.account.statusText);
    XCTAssertTrue([lapSync wouldReplaceResults]);
    XCTAssertTrue([deskSync setOn:NO error:&e], @"%@", e);
    XCTAssertTrue([lapSync setOn:NO error:&e], @"%@", e);
}

- (void)testAServerThatIsNotThereIsSaidToBe
{
    NSString *before = [NSString stringWithFormat:@"http://127.0.0.1:%d/", 9];
    HRResultStore *desk = [self computer:@"desk"];
    HRSync *sync = [[HRSync alloc] initWithStore:desk];
    XCTAssertTrue([sync changeServer:before error:NULL]);
    XCTAssertEqual(sync.account.state, HRCloudAccountAsking);
    XCTAssertTrue([self waitUntil:^BOOL { return sync.account.state == HRCloudAccountUnreachable; }], @"%@", sync.account.statusText);
    XCTAssertFalse([sync canBeOn]);
    XCTAssertTrue([sync changeServer:@"" error:NULL]);
    XCTAssertEqual(sync.account.state, HRCloudAccountNoServer);
    /* no scheme: the safe one */
    XCTAssertTrue([sync.account setServer:@"cloud.invalid"]);
    XCTAssertEqualObjects(sync.account.server, @"https://cloud.invalid");
}

@end
#endif

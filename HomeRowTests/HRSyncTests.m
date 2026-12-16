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
#import "HRResultStore.h"
#import "HRSync.h"
#import "HRCloudAccount.h"
#import "HRTestSummary.h"
#import "HRTestConfiguration.h"
#import "HRCourseRun.h"

/* What keeping the results alike on several computers asks of the store: a
 * model CloudKit takes, rows no two computers fight over, and one of each
 * result.  No cloud here: rows of another computer are written as they
 * would arrive (HRServerSyncTests has the real thing). */
@interface HRSyncTests : XCTestCase
@end

@implementation HRSyncTests

- (HRResultStore *)storeOnDevice:(NSString *)device atURL:(NSURL *)url
{
    NSError *e = nil;
    HRResultStore *store = [[HRResultStore alloc] initWithStoreURL:url bundle:[NSBundle bundleForClass:[self class]]
                                                            device:device cloudContainer:nil error:&e];
    XCTAssertNotNil(store, @"%@", e);
    return store;
}

- (HRLessonSummary *)lessonWithWpm:(double)wpm accuracy:(double)accuracy
{
    HRLessonSummary *l = [[HRLessonSummary alloc] init];
    l.wpm = wpm; l.accuracy = accuracy; l.duration = 60;
    return l;
}

/* CloudKit's rules for a Core Data model.  Breaking one shows only when a
 * store is opened with iCloud, which no test here can do. */
- (void)testTheModelIsOneCloudKitTakes
{
    HRResultStore *store = [self storeOnDevice:@"a" atURL:nil];
    NSManagedObjectModel *model = [store.container managedObjectModel];
    XCTAssertEqual([[model entities] count], (NSUInteger)3);
    for (NSEntityDescription *entity in [model entities]) {
        XCTAssertEqual([[entity uniquenessConstraints] count], (NSUInteger)0, @"%@", [entity name]);
        NSDictionary *attributes = [entity attributesByName];
        for (NSString *name in attributes) {
            NSAttributeDescription *a = attributes[name];
            XCTAssertTrue([a isOptional] || [a defaultValue] != nil, @"%@.%@ is neither optional nor has a default", [entity name], name);
        }
        NSDictionary *relationships = [entity relationshipsByName];
        for (NSString *name in relationships) {
            NSRelationshipDescription *r = relationships[name];
            XCTAssertTrue([r isOptional] && [r inverseRelationship] && ![r isOrdered] && [r deleteRule] != NSDenyDeleteRule,
                          @"%@.%@", [entity name], name);
        }
    }
}

- (void)testTheLessonsOfTwoComputersAreCountedTogether
{
    HRResultStore *here = [self storeOnDevice:@"here" atURL:nil];
    NSError *e = nil;
    XCTAssertTrue([here noteLessonStarted:3 title:@"Three" inCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertTrue([here noteLessonCompleted:3 summary:[self lessonWithWpm:30 accuracy:90] countsForBest:YES inCourse:@"q.typ" error:&e], @"%@", e);

    /* as it comes from the other one, where it went slower and cleaner */
    HRLessonRecord *there = [HRLessonRecord recordOfLesson:3 inCourse:@"q.typ" onDevice:@"there" inContext:here.context];
    [there noteStartedWithTitle:@"Three"];
    [there noteStartedWithTitle:@"Three"];
    [there noteCompleted:[self lessonWithWpm:25 accuracy:99] countsForBest:YES];
    there.lastDate = [NSDate dateWithTimeIntervalSinceNow:60.0];
    XCTAssertTrue([here.context save:&e], @"%@", e);

    HRLessonTally *tally = [here lessonTalliesForCourse:@"q.typ"][@3];
    XCTAssertEqual(tally.attempts, (NSInteger)3);
    XCTAssertEqual(tally.completions, (NSInteger)2);
    XCTAssertEqualWithAccuracy(tally.bestWpm, 30.0, 1e-9);
    XCTAssertEqualWithAccuracy(tally.bestAccuracy, 99.0, 1e-9);
    XCTAssertEqualWithAccuracy(tally.lastWpm, 25.0, 1e-9, @"the one touched last");
    XCTAssertEqualWithAccuracy(tally.totalDuration, 120.0, 1e-9);

    /* taken once more here: this computer's row alone is written */
    NSDate *theirs = there.lastDate;
    XCTAssertTrue([here noteLessonStarted:3 title:@"Three" inCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertEqualObjects(there.attempts, @2);
    XCTAssertEqualObjects(there.lastDate, theirs);
    XCTAssertEqual([(HRLessonTally *)[here lessonTalliesForCourse:@"q.typ"][@3] attempts], (NSInteger)4);

    /* a partial run is no best once the lesson was finished anywhere */
    HRLessonRecord *elsewhere = [HRLessonRecord recordOfLesson:4 inCourse:@"q.typ" onDevice:@"there" inContext:here.context];
    [elsewhere noteCompleted:[self lessonWithWpm:20 accuracy:95] countsForBest:YES];
    XCTAssertTrue([here noteLessonCompleted:4 summary:[self lessonWithWpm:80 accuracy:100] countsForBest:NO inCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertEqualWithAccuracy([(HRLessonTally *)[here lessonTalliesForCourse:@"q.typ"][@4] bestWpm], 20.0, 1e-9);

    XCTAssertTrue([here resetCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertEqual([[here lessonTalliesForCourse:@"q.typ"] count], (NSUInteger)0, @"every computer's");
}

/* A store that was copied to a new computer, and then both are synced: the
 * same row twice, not twice as many lessons. */
- (void)testACopiedLessonRecordCountsOnce
{
    HRResultStore *store = [self storeOnDevice:@"one" atURL:nil];
    NSError *e = nil;
    for (int i = 0; i < 2; i++) {
        HRLessonRecord *r = [NSEntityDescription insertNewObjectForEntityForName:@"LessonRecord" inManagedObjectContext:store.context];
        r.courseFile = @"q.typ"; r.lessonIndex = @0; r.device = @"one";
        for (int k = 0; k <= i; k++) [r noteStartedWithTitle:@"One"];
        r.lastDate = [NSDate dateWithTimeIntervalSince1970:1000 + i];
    }
    XCTAssertTrue([store.context save:&e], @"%@", e);
    XCTAssertEqual([(HRLessonTally *)[store lessonTalliesForCourse:@"q.typ"][@0] attempts], (NSInteger)2, @"the later of the two");
}

- (void)testTheCourseGoesOnWhereItWasLeftLast
{
    HRResultStore *here = [self storeOnDevice:@"here" atURL:nil];
    NSError *e = nil;
    XCTAssertTrue([here setLessonIndex:2 stepIndex:1 forCourse:@"q.typ" error:&e], @"%@", e);
    HRCourseProgress *there = [HRCourseProgress progressInCourse:@"q.typ" onDevice:@"there" inContext:here.context];
    [there moveToLesson:5 step:3];
    there.lastDate = [NSDate dateWithTimeIntervalSinceNow:60.0];
    XCTAssertTrue([here.context save:&e], @"%@", e);

    XCTAssertEqualObjects([here progressForCourse:@"q.typ"].lessonIndex, @5);
    XCTAssertEqual([[here startedCourses] count], (NSUInteger)1, @"one course, two rows");

    there.lastDate = [NSDate dateWithTimeIntervalSinceNow:-60.0];
    XCTAssertTrue([here setLessonIndex:6 stepIndex:0 forCourse:@"q.typ" error:&e], @"%@", e);
    XCTAssertEqualObjects([here progressForCourse:@"q.typ"].lessonIndex, @6);
    XCTAssertEqualObjects(there.lessonIndex, @5, @"the other computer's row is its own");
}

- (void)testOneOfEachResultIsKeptAndTheSameOneEverywhere
{
    HRResultStore *store = [self storeOnDevice:@"here" atURL:nil];
    HRTestConfiguration *c = [HRTestConfiguration defaultConfiguration];
    HRTestSummary *s = [[HRTestSummary alloc] init];
    s.wpm = 40;
    NSError *e = nil;
    HRTestResult *one = [store recordSummary:s configuration:c date:nil error:&e];
    HRTestResult *copy = [store recordSummary:s configuration:c date:one.date error:&e];
    HRTestResult *other = [store recordSummary:s configuration:c date:nil error:&e];
    copy.uuid = one.uuid;

    NSDictionary *names = @{[one objectID]: @"B", [copy objectID]: @"A", [other objectID]: @"C"};
    XCTAssertEqualObjects(([HRTestResult surplusAmong:@[one, copy, other] names:names]), @[one]);
    XCTAssertEqualObjects(([HRTestResult surplusAmong:@[other, copy, one] names:names]), @[one], @"whatever the order");
    XCTAssertEqualObjects(([HRTestResult surplusAmong:@[one, copy, other] names:@{[one objectID]: @"B"}]), @[],
                          @"one is not in the cloud yet: nobody can tell which goes");
    /* nothing has a name while the store stays here: nothing is removed */
    [store takeInChangesFromElsewhere];
    XCTAssertEqual([[store recentResultsWithLimit:0 error:&e] count], (NSUInteger)3);
}

- (void)testWhoeverShowsTheResultsIsToldOfNewOnes
{
    HRResultStore *store = [self storeOnDevice:@"here" atURL:nil];
    __block NSUInteger told = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:HRResultStoreDidChangeElsewhereNotification object:store
                                                                  queue:nil usingBlock:^(NSNotification *n) { told++; }];
    [store takeInChangesFromElsewhere];
    [[NSNotificationCenter defaultCenter] removeObserver:token];
    XCTAssertEqual(told, (NSUInteger)1);
}

/* As HomeRow is when it is new: with no server given (or, for iCloud, not
 * signed for it), the results stay here, and it says so. */
- (void)testUntilThereIsWhereToTheStoreStaysHere
{
    XCTAssertNil([HRSync cloudContainerToOpenWith]);
    HRResultStore *store = [self storeOnDevice:@"here" atURL:nil];
    HRSync *sync = [[HRSync alloc] initWithStore:store];
    XCTAssertEqual(sync.state, [HRSync isAvailable] ? HRSyncOff : HRSyncUnavailable);
    XCTAssertFalse([sync canBeOn]);
    XCTAssertFalse([sync setOn:YES error:NULL]);
    XCTAssertFalse([sync isOn]);
    XCTAssertGreaterThan([sync.statusText length], (NSUInteger)0);
    XCTAssertTrue(!sync.account || [sync.account.statusText length] > 0);
}

- (void)testWhatSyncingSaysFollowsWhatHappens
{
    HRSync *sync = [[HRSync alloc] initWithStore:[self storeOnDevice:@"here" atURL:nil]];
    __block NSUInteger told = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:HRSyncDidChangeNotification object:sync queue:nil
                                                             usingBlock:^(NSNotification *n) { told++; }];
    [sync noteBegan];
    [sync noteBegan];
    XCTAssertEqual(sync.state, HRSyncUnderWay);
    XCTAssertEqual(told, (NSUInteger)1, @"nothing new the second time");
    NSDate *then = [NSDate date];
    [sync noteEndedAt:then error:nil];
    XCTAssertEqual(sync.state, HRSyncUpToDate);
    XCTAssertEqualObjects(sync.lastDate, then);
    NSError *why = [NSError errorWithDomain:NSCocoaErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: @"the dog ate it"}];
    [sync noteEndedAt:[NSDate date] error:why];
    [[NSNotificationCenter defaultCenter] removeObserver:token];
    XCTAssertEqual(sync.state, HRSyncFailed);
    XCTAssertEqualObjects(sync.lastDate, then, @"that was the last time it worked");
    XCTAssertTrue([sync.statusText rangeOfString:@"the dog ate it"].location != NSNotFound, @"%@", sync.statusText);
}

@end

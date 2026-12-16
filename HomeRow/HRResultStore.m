/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRResultStore.h"
#import "HRStoreMigration.h"
#import "HRCloudKit.h"

NSString * const HRResultStoreDidChangeElsewhereNotification = @"HRResultStoreDidChangeElsewhere";
static NSString * const HRDeviceDefaultsKey = @"HRDevice";

@implementation HRResultStore
{
    NSURL *_storeURL;
    NSURL *_modelURL;
    NSManagedObjectModel *_model;
    NSString *_device;
}

+ (NSURL *)defaultStoreURL
{
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *base = [dirs count] > 0 ? dirs[0] : NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:@"HomeRow"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"HomeRow.sqlite"]];
}

+ (NSString *)currentDevice
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *device = [defaults stringForKey:HRDeviceDefaultsKey];
    if ([device length] == 0) {
        device = [[NSUUID UUID] UUIDString];
        [defaults setObject:device forKey:HRDeviceDefaultsKey];
    }
    return device;
}

- (instancetype)initWithStoreURL:(NSURL *)storeURL bundle:(NSBundle *)bundle error:(NSError **)error
{
    return [self initWithStoreURL:storeURL bundle:bundle device:[HRResultStore currentDevice] cloudContainer:nil error:error];
}

- (instancetype)initWithStoreURL:(NSURL *)storeURL bundle:(NSBundle *)bundle device:(NSString *)device
                  cloudContainer:(NSString *)cloudContainerIdentifier error:(NSError **)error
{
    if (!(self = [super init])) return nil;

    if (!bundle) bundle = [NSBundle bundleForClass:[self class]];
    _modelURL = [bundle URLForResource:@"HomeRow" withExtension:@"momd"];
    _model = _modelURL ? [[NSManagedObjectModel alloc] initWithContentsOfURL:_modelURL] : nil;
    if (!_model) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError
                                     userInfo:@{NSLocalizedDescriptionKey: @"HomeRow.momd was not found in the bundle"}];
        }
        return nil;
    }
    _storeURL = storeURL;
    _device = [device copy];

    if (storeURL) {
        HRStoreMigration *migration = [[HRStoreMigration alloc] initWithModel:_model modelURL:_modelURL device:_device];
        if (![migration storeIsCurrentAtURL:storeURL]) [migration migrateStoreAtURL:storeURL];
    }
    NSError *openError = nil;
    if ([self openWithCloudContainer:cloudContainerIdentifier error:&openError]) return self;
    /* no results at all is worse than results that stay here */
    if (cloudContainerIdentifier) {
        NSLog(@"HomeRow: the store could not be opened to be synced: %@", openError);
        if ([self openWithCloudContainer:nil error:&openError]) return self;
    }
    /* A store that cannot be opened or migrated must not mean an app that
     * cannot save: set it aside -- never delete it -- and start a new one.
     * The file stays beside the new store for whoever wants to rescue it. */
    if ([self setStoreAsideBecauseOf:openError] && [self openWithCloudContainer:nil error:&openError]) {
        _didSetAsideUnreadableStore = YES;
        return self;
    }
    if (error) *error = openError;
    return nil;
}

- (BOOL)setStoreAsideBecauseOf:(NSError *)why
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *path = [_storeURL path];
    if (!path || ![fm fileExistsAtPath:path]) return NO;
    NSString *aside = [NSString stringWithFormat:@"%@.unreadable-%ld", path, (long)[[NSDate date] timeIntervalSince1970]];
    NSLog(@"HomeRow: the store could not be opened (%@); moving it to %@", why, aside);
    if (![fm moveItemAtPath:path toPath:aside error:NULL]) return NO;
    for (NSString *suffix in @[@"-wal", @"-shm"]) {
        [fm moveItemAtPath:[path stringByAppendingString:suffix] toPath:[aside stringByAppendingString:suffix] error:NULL];
    }
    return YES;
}

- (NSPersistentStoreDescription *)descriptionForCloudContainer:(NSString *)identifier
{
    if (!_storeURL) {
        NSPersistentStoreDescription *memory = [[NSPersistentStoreDescription alloc] init];
        [memory setType:NSInMemoryStoreType];
        return memory;
    }
    NSPersistentStoreDescription *d = [NSPersistentStoreDescription persistentStoreDescriptionWithURL:_storeURL];
    /* HRStoreMigration has been there: Core Data's own would lose the key counts */
    [d setShouldMigrateStoreAutomatically:NO];
    [d setShouldInferMappingModelAutomatically:NO];
    /* Mirroring goes by the store's history.  Kept from the start, also while
     * nothing is mirrored: a store that has had one is read-only without. */
    [d setOption:@YES forKey:NSPersistentHistoryTrackingKey];
    [d setOption:@YES forKey:NSPersistentStoreRemoteChangeNotificationPostOptionKey];
#if HR_CLOUDKIT
    [d setCloudKitContainerOptions:identifier
        ? [[NSPersistentCloudKitContainerOptions alloc] initWithContainerIdentifier:identifier] : nil];
#endif
    return d;
}

- (BOOL)openWithCloudContainer:(NSString *)identifier error:(NSError **)error
{
#if HR_CLOUDKIT
    Class containerClass = [NSPersistentCloudKitContainer class];
#else
    Class containerClass = [NSPersistentContainer class];
    identifier = nil;
#endif
    if (!_storeURL) identifier = nil;
    NSPersistentContainer *container = [[containerClass alloc] initWithName:@"HomeRow" managedObjectModel:_model];
    [container setPersistentStoreDescriptions:@[[self descriptionForCloudContainer:identifier]]];
#if HR_FREECLOUDKIT
    /* what it makes the mirrored store's model of, wherever the bundle is */
    [(NSPersistentCloudKitContainer *)container setModelURLs:@[_modelURL]];
#endif
    __block NSError *failure = nil;
    [container loadPersistentStoresWithCompletionHandler:^(NSPersistentStoreDescription *description, NSError *e) {
        failure = e;
    }];
    if ([[[container persistentStoreCoordinator] persistentStores] count] == 0) {
        if (error) *error = failure;
        return NO;
    }
    _container = container;
    _cloudContainerIdentifier = [identifier copy];
    /* The app only touches the store from the main thread; what mirroring
     * brings is saved elsewhere and merged here. */
    _context = [container viewContext];
    [_context setAutomaticallyMergesChangesFromParent:YES];
    [_context setMergePolicy:NSMergeByPropertyObjectTrumpMergePolicy];
    return YES;
}

- (BOOL)reopenWithCloudContainer:(NSString *)identifier error:(NSError **)error
{
    if (identifier == _cloudContainerIdentifier || [identifier isEqual:_cloudContainerIdentifier]) return YES;
    if (![self save:error]) return NO;
    NSString *before = _cloudContainerIdentifier;
    NSPersistentStoreCoordinator *coordinator = [_container persistentStoreCoordinator];
    [_context reset];
    /* one container at a time on the file */
    for (NSPersistentStore *store in [coordinator persistentStores]) {
        if (![coordinator removePersistentStore:store error:error]) return NO;
    }
    BOOL opened = [self openWithCloudContainer:identifier error:error];
    if (!opened) [self openWithCloudContainer:before error:NULL];
    [[NSNotificationCenter defaultCenter] postNotificationName:HRResultStoreDidChangeElsewhereNotification object:self];
    return opened;
}

- (BOOL)save:(NSError **)error
{
    if (![_context hasChanges] || [_context save:error]) return YES;
    [_context rollback];
    return NO;
}

#pragma mark - From other computers

/* object ID -> the name of its record in the cloud, for the rows that have
 * one. */
- (NSDictionary *)cloudNamesOf:(NSArray *)rows
{
    NSMutableDictionary *names = [NSMutableDictionary dictionary];
#if HR_CLOUDKIT
    if (!_cloudContainerIdentifier) return names;
    NSDictionary *records = [(NSPersistentCloudKitContainer *)_container recordIDsForManagedObjectIDs:[rows valueForKey:@"objectID"]];
    for (NSManagedObjectID *objectID in records) names[objectID] = [(CKRecordID *)records[objectID] recordName];
#endif
    return names;
}

- (void)takeInChangesFromElsewhere
{
    NSArray *results = [self recentResultsWithLimit:0 error:NULL] ?: @[];
    NSCountedSet *uuids = [NSCountedSet set];
    for (HRTestResult *r in results) if ([r.uuid length] > 0) [uuids addObject:r.uuid];
    NSMutableArray *twice = [NSMutableArray array];
    for (HRTestResult *r in results) if ([r.uuid length] > 0 && [uuids countForObject:r.uuid] > 1) [twice addObject:r];
    if ([twice count] > 0) {
        for (HRTestResult *r in [HRTestResult surplusAmong:twice names:[self cloudNamesOf:twice]]) [_context deleteObject:r];
        NSError *error = nil;
        if (![self save:&error]) NSLog(@"HomeRow: results that are here twice were not removed: %@", error);
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:HRResultStoreDidChangeElsewhereNotification object:self];
}

- (void)takeInBeingEmptied
{
    [_context reset];
    [[NSNotificationCenter defaultCenter] postNotificationName:HRResultStoreDidChangeElsewhereNotification object:self];
}

#pragma mark - Results

- (HRTestResult *)recordSummary:(HRTestSummary *)s configuration:(HRTestConfiguration *)c
                           date:(NSDate *)date error:(NSError **)error
{
    return [self recordSummary:s configuration:c courseFile:nil lessonIndex:0 stepIndex:0 date:date error:error];
}

- (HRTestResult *)recordSummary:(HRTestSummary *)s configuration:(HRTestConfiguration *)c
                     courseFile:(NSString *)courseFile lessonIndex:(NSUInteger)lessonIndex stepIndex:(NSUInteger)stepIndex
                           date:(NSDate *)date error:(NSError **)error
{
    HRTestResult *r = [HRTestResult newResultForSummary:s configuration:c date:date inContext:_context];
    if (courseFile) {
        r.courseFile = courseFile;
        r.lessonIndex = @(lessonIndex);
        r.stepIndex = @(stepIndex);
    }
    return [self save:error] ? r : nil;
}

- (NSArray *)statSamples
{
    NSMutableArray *samples = [NSMutableArray array];
    for (HRTestResult *r in [self recentResultsWithLimit:0 error:NULL]) [samples addObject:[r sample]];
    return samples;
}

- (NSDictionary *)keyCountsForKind:(HRStatKind)kind since:(NSDate *)since
{
    NSMutableDictionary *sums = [NSMutableDictionary dictionary];
    for (HRTestResult *r in [self recentResultsWithLimit:0 error:NULL]) {
        if (since && r.date && [r.date compare:since] == NSOrderedAscending) continue;
        if (kind != HRStatKindAll && [[r sample] kind] != kind) continue;
        NSDictionary *counts = [r countsByKey];
        for (NSString *ch in counts) {
            NSDictionary *c = counts[ch], *sum = sums[ch];
            sums[ch] = @{@"hits": @([sum[@"hits"] unsignedIntegerValue] + [c[@"hits"] unsignedIntegerValue]),
                         @"misses": @([sum[@"misses"] unsignedIntegerValue] + [c[@"misses"] unsignedIntegerValue]),
                         @"timed": @([sum[@"timed"] unsignedIntegerValue] + [c[@"timed"] unsignedIntegerValue]),
                         @"time": @([sum[@"time"] doubleValue] + [c[@"time"] doubleValue])};
        }
    }
    return sums;
}

- (NSArray *)recentResultsWithLimit:(NSUInteger)limit error:(NSError **)error
{
    return [HRTestResult resultsMatching:nil limit:limit inContext:_context error:error];
}

- (NSArray *)recentSpeedsForSettingsKey:(NSString *)settingsKey limit:(NSUInteger)limit
{
    NSMutableArray *speeds = [NSMutableArray array];
    for (HRTestResult *r in [HRTestResult resultsMatching:[NSPredicate predicateWithFormat:@"settingsKey == %@", settingsKey]
                                                    limit:limit inContext:_context error:NULL]) {
        if (r.wpm) [speeds insertObject:r.wpm atIndex:0];
    }
    return speeds;
}

- (HRTestResult *)personalBestForSettingsKey:(NSString *)settingsKey error:(NSError **)error
{
    HRTestResult *best = nil;
    for (HRTestResult *r in [HRTestResult resultsMatching:[NSPredicate predicateWithFormat:@"settingsKey == %@", settingsKey]
                                                    limit:0 inContext:_context error:error]) {
        if (!best || [r.wpm doubleValue] > [best.wpm doubleValue]) best = r;
    }
    return best;
}

#pragma mark - History

- (NSArray *)personalBests
{
    NSMutableDictionary *best = [NSMutableDictionary dictionary];
    for (HRTestResult *r in [self recentResultsWithLimit:0 error:NULL]) {
        if (![r canBePersonalBest]) continue;
        HRTestResult *have = best[r.settingsKey];
        if (!have || [r.wpm doubleValue] > [have.wpm doubleValue]) best[r.settingsKey] = r;
    }
    return [[best allValues] sortedArrayUsingComparator:^NSComparisonResult(HRTestResult *a, HRTestResult *b) {
        return [b.wpm compare:a.wpm];
    }];
}

- (BOOL)deleteResult:(HRTestResult *)result error:(NSError **)error
{
    if (!result) return NO;
    [_context deleteObject:result];
    return [self save:error];
}

- (NSArray *)exportRecords
{
    NSMutableSet *bests = [NSMutableSet set];
    for (HRTestResult *best in [self personalBests]) [bests addObject:[best objectID]];
    NSMutableArray *out = [NSMutableArray array];
    for (HRTestResult *r in [[self recentResultsWithLimit:0 error:NULL] reverseObjectEnumerator]) {
        NSMutableDictionary *record = [[r exchangeRecord] mutableCopy];
        if (!record) continue;
        record[@"isBest"] = @([bests containsObject:[r objectID]]);
        [out addObject:record];
    }
    [self save:NULL];   /* the uuids given on the way */
    return out;
}

- (NSUInteger)importRecords:(NSArray *)records duplicates:(NSUInteger *)duplicates error:(NSError **)error
{
    NSMutableSet *uuids = [NSMutableSet set], *prints = [NSMutableSet set];
    for (HRTestResult *r in [self recentResultsWithLimit:0 error:NULL]) {
        if ([r.uuid length] > 0) [uuids addObject:r.uuid];
        if (r.date) [prints addObject:[r fingerprint]];
    }
    NSUInteger added = 0, twice = 0;
    for (NSDictionary *d in records) {
        NSString *uuid = d[@"uuid"];
        BOOL here = [uuid length] > 0 && [uuids containsObject:uuid];
        if (!here && [d[@"date"] isKindOfClass:[NSDate class]]) {
            here = [prints containsObject:[HRTestResult fingerprintOfDate:d[@"date"] mode:d[@"mode"] wpm:d[@"wpm"]]];
        }
        if (here) { twice++; continue; }
        HRTestResult *r = [HRTestResult newResultFromRecord:d inContext:_context];
        if (!r) continue;
        [uuids addObject:r.uuid];
        [prints addObject:[r fingerprint]];
        added++;
    }
    if (duplicates) *duplicates = twice;
    return [self save:error] ? added : 0;
}

#pragma mark - Courses

- (NSArray *)startedCourses
{
    return [HRCourseProgress currentInContext:_context];
}

- (HRCourseProgress *)progressForCourse:(NSString *)courseFile
{
    return [HRCourseProgress currentForCourse:courseFile inContext:_context];
}

- (BOOL)setLessonIndex:(NSUInteger)lessonIndex stepIndex:(NSUInteger)stepIndex
             forCourse:(NSString *)courseFile error:(NSError **)error
{
    [[HRCourseProgress progressInCourse:courseFile onDevice:_device inContext:_context] moveToLesson:lessonIndex step:stepIndex];
    return [self save:error];
}

- (NSDictionary *)lessonTalliesForCourse:(NSString *)courseFile
{
    return [HRLessonTally talliesForCourse:courseFile inContext:_context];
}

- (BOOL)noteLessonStarted:(NSUInteger)lessonIndex title:(NSString *)title
                 inCourse:(NSString *)courseFile error:(NSError **)error
{
    [[HRLessonRecord recordOfLesson:lessonIndex inCourse:courseFile onDevice:_device inContext:_context] noteStartedWithTitle:title];
    return [self save:error];
}

- (BOOL)noteLessonCompleted:(NSUInteger)lessonIndex summary:(HRLessonSummary *)summary
              countsForBest:(BOOL)countsForBest inCourse:(NSString *)courseFile error:(NSError **)error
{
    BOOL first = ![(HRLessonTally *)[self lessonTalliesForCourse:courseFile][@(lessonIndex)] isFinished];
    [[HRLessonRecord recordOfLesson:lessonIndex inCourse:courseFile onDevice:_device inContext:_context]
        noteCompleted:summary countsForBest:(countsForBest || first)];
    return [self save:error];
}

- (NSArray *)earlierExercisesOfLesson:(NSUInteger)lessonIndex inCourse:(NSString *)courseFile
                           beforeStep:(NSUInteger)step
{
    HRLessonTally *tally = [self lessonTalliesForCourse:courseFile][@(lessonIndex)];
    if (!tally.lastDate || step == 0) return @[];
    NSArray *results = [HRTestResult resultsMatching:[NSPredicate predicateWithFormat:@"courseFile == %@ AND lessonIndex == %@",
                                                      courseFile, @(lessonIndex)] limit:0 inContext:_context error:NULL];
    NSMutableArray *out = [NSMutableArray array];
    for (HRTestResult *r in [results reverseObjectEnumerator]) {
        if (!r.date || [r.date compare:tally.lastDate] == NSOrderedAscending) continue;
        if ([r.stepIndex unsignedIntegerValue] >= step) continue;
        NSUInteger keys = [r.correctCharacters unsignedIntegerValue] + [r.incorrectCharacters unsignedIntegerValue]
                        + [r.extraCharacters unsignedIntegerValue];
        [out addObject:@{@"step": r.stepIndex ?: @0, @"wpm": r.wpm ?: @0, @"accuracy": r.accuracy ?: @100,
                         @"duration": r.duration ?: @0, @"keystrokes": @(keys)}];
    }
    return out;
}

- (BOOL)resetCourse:(NSString *)courseFile error:(NSError **)error
{
    for (NSManagedObject *row in [HRCourseProgress rowsOfCourse:courseFile inContext:_context]) [_context deleteObject:row];
    for (NSManagedObject *row in [HRLessonRecord rowsOfCourse:courseFile inContext:_context]) [_context deleteObject:row];
    return [self save:error];
}

@end

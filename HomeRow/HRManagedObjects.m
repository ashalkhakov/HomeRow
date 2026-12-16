/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRManagedObjects.h"
#import "HRStatistics.h"
#import "HRTestSummary.h"
#import "HRTestConfiguration.h"
#import "HRCourseRun.h"

NSData *HRDataFromPropertyList(id plist)
{
    return [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}

static NSDictionary *HRDictionaryFromData(NSData *data)
{
    if (!data) return @{};
    id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    return [plist isKindOfClass:[NSDictionary class]] ? plist : @{};
}

/* The rows of a course (nil: of all), the one touched last first.  Sorted
 * here rather than by the fetch: a row never touched comes last, and the two
 * Core Datas need not agree on where nil goes. */
static NSArray *HRRowsOfCourse(NSString *entity, NSString *courseFile, NSManagedObjectContext *context)
{
    NSFetchRequest *request = [[NSFetchRequest alloc] init];
    [request setEntity:[NSEntityDescription entityForName:entity inManagedObjectContext:context]];
    if (courseFile) [request setPredicate:[NSPredicate predicateWithFormat:@"courseFile == %@", courseFile]];
    return [[context executeFetchRequest:request error:NULL] ?: @[] sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        NSDate *one = [a valueForKey:@"lastDate"] ?: [NSDate distantPast], *other = [b valueForKey:@"lastDate"] ?: [NSDate distantPast];
        return [other compare:one];
    }];
}

@implementation HRTestResult

@dynamic date, mode, amount, settingsKey, languageID, layoutID;
@dynamic wpm, rawWpm, accuracy, consistency, duration;
@dynamic correctCharacters, incorrectCharacters, extraCharacters, missedCharacters;
@dynamic series, keyCounts;
@dynamic courseFile, lessonIndex, stepIndex, uuid;

+ (instancetype)newResultForSummary:(HRTestSummary *)s configuration:(HRTestConfiguration *)c
                               date:(NSDate *)date inContext:(NSManagedObjectContext *)context
{
    HRTestResult *r = [NSEntityDescription insertNewObjectForEntityForName:@"TestResult" inManagedObjectContext:context];
    r.date = date ?: [NSDate date];
    r.uuid = [[NSUUID UUID] UUIDString];
    r.mode = [c modeName];
    r.amount = @(c.amount);
    r.settingsKey = [c settingsKey];
    r.languageID = c.languageID;
    r.layoutID = c.layoutID;
    r.wpm = @(s.wpm);
    r.rawWpm = @(s.rawWpm);
    r.accuracy = @(s.accuracy);
    r.consistency = @(s.consistency);
    r.duration = @(s.duration);
    r.correctCharacters = @(s.correctCharacters);
    r.incorrectCharacters = @(s.incorrectCharacters);
    r.extraCharacters = @(s.extraCharacters);
    r.missedCharacters = @(s.missedCharacters);
    /* the blob takes what has no column of its own: no migration for a number */
    r.series = HRDataFromPropertyList(@{@"raw": s.rawWpmPerSecond ?: @[], @"errors": s.errorsPerSecond ?: @[],
                                        @"overhead": @([s keystrokeOverhead]), @"deletions": @(s.deletions),
                                        @"keystrokes": @(s.correctKeystrokes + s.incorrectKeystrokes + s.deletions)});
    [r setCountsByKey:s.keyStats];
    return r;
}

/* The key HomeRow would have made for a record from elsewhere, as far as it
 * can be known, so that bests compare like with like. */
+ (NSString *)settingsKeyMadeFromRecord:(NSDictionary *)d
{
    NSString *mode = d[@"mode"];
    NSMutableString *made = [NSMutableString stringWithString:mode];
    if ([mode isEqualToString:@"time"] || [mode isEqualToString:@"words"]) {
        [made appendFormat:@":%ld:%@/imported", (long)[d[@"amount"] integerValue], d[@"languageID"] ?: @"unknown"];
        if ([d[@"punctuation"] boolValue]) [made appendString:@":p"];
        if ([d[@"numbers"] boolValue]) [made appendString:@":n"];
    }
    return made;
}

+ (instancetype)newResultFromRecord:(NSDictionary *)d inContext:(NSManagedObjectContext *)context
{
    if (![d[@"date"] isKindOfClass:[NSDate class]] || [d[@"mode"] length] == 0 || !d[@"wpm"]) return nil;
    HRTestResult *r = [NSEntityDescription insertNewObjectForEntityForName:@"TestResult" inManagedObjectContext:context];
    r.uuid = [d[@"uuid"] length] > 0 ? d[@"uuid"] : [[NSUUID UUID] UUIDString];
    r.date = d[@"date"];
    r.mode = d[@"mode"];
    r.amount = d[@"amount"] ?: @0;
    r.languageID = d[@"languageID"];
    r.layoutID = d[@"layoutID"];
    r.settingsKey = [d[@"settingsKey"] length] > 0 ? d[@"settingsKey"] : [self settingsKeyMadeFromRecord:d];
    r.wpm = d[@"wpm"];
    r.rawWpm = d[@"rawWpm"] ?: d[@"wpm"];
    r.accuracy = d[@"accuracy"] ?: @0;
    r.consistency = d[@"consistency"] ?: @0;
    r.duration = d[@"duration"] ?: @0;
    r.correctCharacters = d[@"correctCharacters"] ?: @0;
    r.incorrectCharacters = d[@"incorrectCharacters"] ?: @0;
    r.extraCharacters = d[@"extraCharacters"] ?: @0;
    r.missedCharacters = d[@"missedCharacters"] ?: @0;
    if ([d[@"courseFile"] length] > 0) {
        r.courseFile = d[@"courseFile"];
        r.lessonIndex = d[@"lessonIndex"] ?: @0;
        r.stepIndex = d[@"stepIndex"] ?: @0;
    }
    if ([d[@"series"] isKindOfClass:[NSDictionary class]]) r.series = HRDataFromPropertyList(d[@"series"]);
    [r setCountsByKey:d[@"keys"]];
    return r;
}

+ (NSArray *)resultsMatching:(NSPredicate *)predicate limit:(NSUInteger)limit
                   inContext:(NSManagedObjectContext *)context error:(NSError **)error
{
    NSFetchRequest *request = [[NSFetchRequest alloc] init];
    [request setEntity:[NSEntityDescription entityForName:@"TestResult" inManagedObjectContext:context]];
    [request setPredicate:predicate];
    [request setSortDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:NO]]];
    if (limit > 0) [request setFetchLimit:limit];
    return [context executeFetchRequest:request error:error];
}

+ (NSString *)fingerprintOfDate:(NSDate *)date mode:(NSString *)mode wpm:(NSNumber *)wpm
{
    return [NSString stringWithFormat:@"%lld|%@|%.2f", (long long)llround([date timeIntervalSince1970]), mode, [wpm doubleValue]];
}

+ (NSArray *)surplusAmong:(NSArray *)results names:(NSDictionary *)names
{
    NSMutableDictionary *alike = [NSMutableDictionary dictionary];
    for (HRTestResult *r in results) {
        if ([r.uuid length] == 0) continue;
        if (!alike[r.uuid]) alike[r.uuid] = [NSMutableArray array];
        [alike[r.uuid] addObject:r];
    }
    NSMutableArray *surplus = [NSMutableArray array];
    for (NSString *uuid in alike) {
        NSArray *copies = alike[uuid];
        if ([copies count] < 2) continue;
        BOOL allNamed = YES;
        for (HRTestResult *r in copies) allNamed = allNamed && names[[r objectID]] != nil;
        if (!allNamed) continue;
        copies = [copies sortedArrayUsingComparator:^NSComparisonResult(HRTestResult *a, HRTestResult *b) {
            return [(NSString *)names[[a objectID]] compare:names[[b objectID]] options:NSLiteralSearch];
        }];
        [surplus addObjectsFromArray:[copies subarrayWithRange:NSMakeRange(1, [copies count] - 1)]];
    }
    return surplus;
}

- (NSDictionary *)seriesDictionary
{
    return HRDictionaryFromData(self.series);
}

- (NSDictionary *)countsByKey
{
    return HRDictionaryFromData(self.keyCounts);
}

- (void)setCountsByKey:(NSDictionary *)counts
{
    NSMutableDictionary *kept = [NSMutableDictionary dictionary];
    for (NSString *character in counts) {
        NSDictionary *c = counts[character];
        if ([character length] == 0) continue;
        kept[character] = @{@"hits": c[@"hits"] ?: @0, @"misses": c[@"misses"] ?: @0,
                            @"timed": c[@"timed"] ?: @0, @"time": c[@"time"] ?: @0.0};
    }
    self.keyCounts = [kept count] > 0 ? HRDataFromPropertyList(kept) : nil;
}

- (NSString *)fingerprint
{
    return [HRTestResult fingerprintOfDate:self.date mode:self.mode wpm:self.wpm];
}

- (HRStatSample *)sample
{
    HRStatSample *s = [[HRStatSample alloc] init];
    s.date = self.date;
    s.mode = self.mode;
    s.wpm = [self.wpm doubleValue];
    s.rawWpm = [self.rawWpm doubleValue];
    s.accuracy = [self.accuracy doubleValue];
    s.duration = [self.duration doubleValue];
    NSNumber *overhead = [self seriesDictionary][@"overhead"];
    if ([overhead isKindOfClass:[NSNumber class]]) s.overhead = [overhead doubleValue];
    return s;
}

- (BOOL)canBePersonalBest
{
    return ([self.mode isEqualToString:@"time"] || [self.mode isEqualToString:@"words"]) && [self.settingsKey length] > 0;
}

- (NSDictionary *)exchangeRecord
{
    if (!self.date || [self.mode length] == 0) return nil;
    if ([self.uuid length] == 0) self.uuid = [[NSUUID UUID] UUIDString];
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"uuid", @"date", @"mode", @"amount", @"settingsKey", @"languageID", @"layoutID",
                            @"wpm", @"rawWpm", @"accuracy", @"consistency", @"duration", @"correctCharacters",
                            @"incorrectCharacters", @"extraCharacters", @"missedCharacters", @"courseFile"]) {
        id value = [self valueForKey:key];
        if (value) d[key] = value;
    }
    if (!d[@"wpm"]) d[@"wpm"] = @0;
    if (self.courseFile) {
        d[@"lessonIndex"] = self.lessonIndex ?: @0;
        d[@"stepIndex"] = self.stepIndex ?: @0;
    }
    NSArray *flags = [self.settingsKey componentsSeparatedByString:@":"];
    d[@"punctuation"] = @([flags containsObject:@"p"]);
    d[@"numbers"] = @([flags containsObject:@"n"]);
    NSDictionary *keys = [self countsByKey], *series = [self seriesDictionary];
    if ([keys count] > 0) d[@"keys"] = keys;
    if ([series count] > 0) d[@"series"] = series;
    return d;
}

@end

@implementation HRCourseProgress

@dynamic courseFile, device, lessonIndex, stepIndex, startedDate, lastDate;

+ (NSArray *)currentInContext:(NSManagedObjectContext *)context
{
    NSMutableArray *current = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (HRCourseProgress *p in HRRowsOfCourse(@"CourseProgress", nil, context)) {
        if ([p.courseFile length] == 0 || [seen containsObject:p.courseFile]) continue;
        [seen addObject:p.courseFile];
        [current addObject:p];
    }
    return current;
}

+ (NSArray *)rowsOfCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context
{
    return courseFile ? HRRowsOfCourse(@"CourseProgress", courseFile, context) : @[];
}

+ (HRCourseProgress *)currentForCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context
{
    return [[self rowsOfCourse:courseFile inContext:context] firstObject];
}

+ (HRCourseProgress *)progressInCourse:(NSString *)courseFile onDevice:(NSString *)device
                             inContext:(NSManagedObjectContext *)context
{
    for (HRCourseProgress *p in [self rowsOfCourse:courseFile inContext:context]) {
        if ([p.device isEqual:device]) return p;
    }
    HRCourseProgress *p = [NSEntityDescription insertNewObjectForEntityForName:@"CourseProgress" inManagedObjectContext:context];
    p.courseFile = courseFile;
    p.device = device;
    p.startedDate = [NSDate date];
    return p;
}

- (void)moveToLesson:(NSUInteger)lessonIndex step:(NSUInteger)stepIndex
{
    self.lessonIndex = @(lessonIndex);
    self.stepIndex = @(stepIndex);
    self.lastDate = [NSDate date];
}

@end

@implementation HRLessonRecord

@dynamic courseFile, device, lessonIndex, title, attempts, completions;
@dynamic bestWpm, bestAccuracy, lastWpm, lastAccuracy, totalDuration, lastDate;

+ (NSArray *)rowsOfCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context
{
    return courseFile ? HRRowsOfCourse(@"LessonRecord", courseFile, context) : @[];
}

+ (HRLessonRecord *)recordOfLesson:(NSUInteger)lessonIndex inCourse:(NSString *)courseFile
                          onDevice:(NSString *)device inContext:(NSManagedObjectContext *)context
{
    for (HRLessonRecord *r in [self rowsOfCourse:courseFile inContext:context]) {
        if ([r.lessonIndex unsignedIntegerValue] == lessonIndex && [r.device isEqual:device]) return r;
    }
    HRLessonRecord *r = [NSEntityDescription insertNewObjectForEntityForName:@"LessonRecord" inManagedObjectContext:context];
    r.courseFile = courseFile;
    r.lessonIndex = @(lessonIndex);
    r.device = device;
    return r;
}

- (void)noteStartedWithTitle:(NSString *)title
{
    self.title = title;
    self.attempts = @([self.attempts integerValue] + 1);
    self.lastDate = [NSDate date];
}

- (void)noteCompleted:(HRLessonSummary *)summary countsForBest:(BOOL)countsForBest
{
    self.completions = @([self.completions integerValue] + 1);
    self.lastWpm = @(summary.wpm);
    self.lastAccuracy = @(summary.accuracy);
    if (countsForBest) {
        if (summary.wpm > [self.bestWpm doubleValue]) self.bestWpm = @(summary.wpm);
        if (summary.accuracy > [self.bestAccuracy doubleValue]) self.bestAccuracy = @(summary.accuracy);
    }
    self.totalDuration = @([self.totalDuration doubleValue] + summary.duration);
    self.lastDate = [NSDate date];
}

@end

@implementation HRLessonTally

+ (NSDictionary *)talliesForCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context
{
    NSMutableDictionary *tallies = [NSMutableDictionary dictionary];
    NSMutableSet *counted = [NSMutableSet set];
    /* the latest first: the title and the last figures are the first row's */
    for (HRLessonRecord *r in [HRLessonRecord rowsOfCourse:courseFile inContext:context]) {
        if (!r.lessonIndex) continue;
        /* two rows of one computer are copies of one history (a store that
         * was copied to a new Mac and synced from both): the later counts */
        NSString *whose = [NSString stringWithFormat:@"%@|%@", r.lessonIndex, r.device ?: @""];
        if ([counted containsObject:whose]) continue;
        [counted addObject:whose];
        HRLessonTally *tally = tallies[r.lessonIndex];
        if (!tally) tallies[r.lessonIndex] = tally = [[self alloc] init];
        [tally add:r];
    }
    return tallies;
}

- (void)add:(HRLessonRecord *)r
{
    if (!_lastDate) _lastDate = r.lastDate;
    if ([_title length] == 0) _title = [r.title copy];
    if (_completions == 0 && [r.completions integerValue] > 0) {
        _lastWpm = [r.lastWpm doubleValue];
        _lastAccuracy = [r.lastAccuracy doubleValue];
    }
    _attempts += [r.attempts integerValue];
    _completions += [r.completions integerValue];
    _bestWpm = MAX(_bestWpm, [r.bestWpm doubleValue]);
    _bestAccuracy = MAX(_bestAccuracy, [r.bestAccuracy doubleValue]);
    _totalDuration += [r.totalDuration doubleValue];
}

- (BOOL)isFinished
{
    return _completions > 0;
}

@end

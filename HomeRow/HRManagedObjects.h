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
#import <CoreData/CoreData.h>

@class HRStatSample;
@class HRTestSummary;
@class HRTestConfiguration;
@class HRLessonSummary;

/* Classes for HomeRow.xcdatamodeld.  Written by hand rather than generated:
 * Xcode's codegen is switched off for the entities so that one set of
 * files serves Apple's CoreData and FreeCoreData alike.  Numeric attributes
 * are NSNumber (usesScalarValueType = NO) for the same reason.
 *
 * The rows may be kept alike on several computers (HRSync).  Nothing in the
 * model is then unique, and any row can arrive at any time.  So a result is
 * never edited once it is saved, and what does change -- the place in a
 * course, the record of a lesson -- has a row for each computer, which no
 * other one writes; they are put together when they are read. */

@interface HRTestResult : NSManagedObject

@property (nonatomic, strong) NSDate *date;
@property (nonatomic, copy) NSString *mode;
@property (nonatomic, strong) NSNumber *amount;
@property (nonatomic, copy) NSString *settingsKey;
@property (nonatomic, copy) NSString *languageID;
@property (nonatomic, copy) NSString *layoutID;

@property (nonatomic, strong) NSNumber *wpm;
@property (nonatomic, strong) NSNumber *rawWpm;
@property (nonatomic, strong) NSNumber *accuracy;
@property (nonatomic, strong) NSNumber *consistency;
@property (nonatomic, strong) NSNumber *duration;

@property (nonatomic, strong) NSNumber *correctCharacters;
@property (nonatomic, strong) NSNumber *incorrectCharacters;
@property (nonatomic, strong) NSNumber *extraCharacters;
@property (nonatomic, strong) NSNumber *missedCharacters;

/* Property-list data: @{ @"raw": [...], @"errors": [...] }, one entry per
 * second.  A blob keeps the schema flat; nothing queries inside it. */
@property (nonatomic, strong) NSData *series;
/* model 4: property-list data, as -countsByKey reads it.  (It was an entity
 * of its own, some thirty rows for a test.) */
@property (nonatomic, strong) NSData *keyCounts;

/* set when the result is an exercise of a course (mode "lesson") */
@property (nonatomic, copy) NSString *courseFile;
@property (nonatomic, strong) NSNumber *lessonIndex;
@property (nonatomic, strong) NSNumber *stepIndex;
/* model 3: what the result is called wherever it goes -- export, import, sync */
@property (nonatomic, copy) NSString *uuid;

/* A new one, named, of a test that was just typed. */
+ (instancetype)newResultForSummary:(HRTestSummary *)summary
                      configuration:(HRTestConfiguration *)configuration
                               date:(NSDate *)date
                          inContext:(NSManagedObjectContext *)context;
/* A new one from a record of HRResultExchange; nil when the record does not
 * say when, what or how fast. */
+ (instancetype)newResultFromRecord:(NSDictionary *)record inContext:(NSManagedObjectContext *)context;

/* Those that match (nil: all), newest first; limit 0 = all. */
+ (NSArray *)resultsMatching:(NSPredicate *)predicate
                       limit:(NSUInteger)limit
                   inContext:(NSManagedObjectContext *)context
                       error:(NSError **)error;
/* What makes two results the same typing where a uuid is missing: the
 * moment, the mode and the speed. */
+ (NSString *)fingerprintOfDate:(NSDate *)date mode:(NSString *)mode wpm:(NSNumber *)wpm;
/* Of results with the same uuid -- one history that came to the cloud from
 * two computers -- those that can go.  Every computer must keep the same
 * one, or each would remove the other's: the one whose name in the cloud
 * sorts first.  `names`: object ID -> that name; while one of them has none
 * yet, they all stay. */
+ (NSArray *)surplusAmong:(NSArray *)results names:(NSDictionary *)names;

- (NSDictionary *)seriesDictionary;
/* character -> @{@"hits", @"misses", @"timed", @"time"}; the character is
 * the one that was WANTED when the key was pressed, `time` the seconds the
 * timed hits took together. */
- (NSDictionary *)countsByKey;
- (NSString *)fingerprint;
/* For HRStatistics. */
- (HRStatSample *)sample;
/* Only the time and words tests are raced against one's best. */
- (BOOL)canBePersonalBest;
/* For HRResultExchange; nil for a row without a date or a mode.  Gives the
 * result a uuid if it is from before there were any. */
- (NSDictionary *)exchangeRecord;

@end

/* Property-list data of a property list, the way the blobs above are kept. */
extern NSData *HRDataFromPropertyList(id plist);

/* Where the learner is in one course, on one computer.  One row per course
 * started there; where the learner IS is the row touched last.  Which
 * course is the current one is a user default, not data. */
@interface HRCourseProgress : NSManagedObject

@property (nonatomic, copy) NSString *courseFile;
@property (nonatomic, copy) NSString *device;          /* model 4: whose row it is */
@property (nonatomic, strong) NSNumber *lessonIndex;   /* the lesson to do next */
@property (nonatomic, strong) NSNumber *stepIndex;     /* where to resume inside it */
@property (nonatomic, strong) NSDate *startedDate;
@property (nonatomic, strong) NSDate *lastDate;

/* The row that says where the learner is, for every course ever started, the
 * course touched last first. */
+ (NSArray *)currentInContext:(NSManagedObjectContext *)context;
/* The same for one course; nil when it was never started. */
+ (HRCourseProgress *)currentForCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context;
/* That computer's own row, made if there is none. */
+ (HRCourseProgress *)progressInCourse:(NSString *)courseFile
                              onDevice:(NSString *)device
                             inContext:(NSManagedObjectContext *)context;

/* Every computer's, the one touched last first. */
+ (NSArray *)rowsOfCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context;

- (void)moveToLesson:(NSUInteger)lessonIndex step:(NSUInteger)stepIndex;

@end

/* What happened in one lesson of one course on one computer, over all the
 * times it was taken there.  The exercises themselves are HRTestResult rows;
 * what it came to everywhere is HRLessonTally. */
@interface HRLessonRecord : NSManagedObject

@property (nonatomic, copy) NSString *courseFile;
@property (nonatomic, copy) NSString *device;          /* model 4: whose row it is */
@property (nonatomic, strong) NSNumber *lessonIndex;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSNumber *attempts;      /* times started */
@property (nonatomic, strong) NSNumber *completions;   /* times finished */
@property (nonatomic, strong) NSNumber *bestWpm;
@property (nonatomic, strong) NSNumber *bestAccuracy;
@property (nonatomic, strong) NSNumber *lastWpm;
@property (nonatomic, strong) NSNumber *lastAccuracy;
@property (nonatomic, strong) NSNumber *totalDuration;
@property (nonatomic, strong) NSDate *lastDate;

/* That computer's own row, made if there is none. */
+ (HRLessonRecord *)recordOfLesson:(NSUInteger)lessonIndex
                          inCourse:(NSString *)courseFile
                          onDevice:(NSString *)device
                         inContext:(NSManagedObjectContext *)context;

/* Every lesson's and every computer's, the one touched last first. */
+ (NSArray *)rowsOfCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context;

- (void)noteStartedWithTitle:(NSString *)title;
/* `countsForBest` NO: the summary covers only part of the lesson. */
- (void)noteCompleted:(HRLessonSummary *)summary countsForBest:(BOOL)countsForBest;

@end

/* A lesson's records from every computer, put together: a value, as it was
 * when it was asked for. */
@interface HRLessonTally : NSObject

@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSInteger attempts;
@property (nonatomic, readonly) NSInteger completions;
@property (nonatomic, readonly) double bestWpm;
@property (nonatomic, readonly) double bestAccuracy;
@property (nonatomic, readonly) double lastWpm;
@property (nonatomic, readonly) double lastAccuracy;
@property (nonatomic, readonly) double totalDuration;
@property (nonatomic, readonly) NSDate *lastDate;

/* lesson index (NSNumber) -> HRLessonTally, for the lessons ever taken. */
+ (NSDictionary *)talliesForCourse:(NSString *)courseFile inContext:(NSManagedObjectContext *)context;

- (BOOL)isFinished;

@end

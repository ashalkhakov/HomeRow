/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRStoreMigration.h"
#import "HRManagedObjects.h"

static NSString * const HRMigrationDeviceKey = @"device";

@implementation HRStoreMigration
{
    NSManagedObjectModel *_model;
    NSURL *_modelURL;
    NSString *_device;
}

- (instancetype)initWithModel:(NSManagedObjectModel *)model modelURL:(NSURL *)modelURL device:(NSString *)device
{
    if ((self = [super init])) {
        _model = model;
        _modelURL = modelURL;
        _device = [device copy];
    }
    return self;
}

- (NSDictionary *)metadataOfStoreAtURL:(NSURL *)storeURL
{
    if (![[NSFileManager defaultManager] fileExistsAtPath:[storeURL path]]) return nil;
#if defined(__APPLE__)
    return [NSPersistentStoreCoordinator metadataForPersistentStoreOfType:NSSQLiteStoreType URL:storeURL options:nil error:NULL];
#else
    return [NSPersistentStoreCoordinator metadataForPersistentStoreOfType:NSSQLiteStoreType URL:storeURL error:NULL];
#endif
}

- (BOOL)storeIsCurrentAtURL:(NSURL *)storeURL
{
    NSDictionary *metadata = [self metadataOfStoreAtURL:storeURL];
    return !metadata || [_model isConfiguration:nil compatibleWithStoreMetadata:metadata];
}

/* The model version the store was written with, among the .mom files. */
- (NSManagedObjectModel *)modelOfStoreWithMetadata:(NSDictionary *)metadata
{
    for (NSString *file in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[_modelURL path] error:NULL]) {
        if (![[file pathExtension] isEqualToString:@"mom"]) continue;
        NSURL *url = [NSURL fileURLWithPath:[[_modelURL path] stringByAppendingPathComponent:file]];
        NSManagedObjectModel *candidate = [[NSManagedObjectModel alloc] initWithContentsOfURL:url];
        if (candidate && [candidate isConfiguration:nil compatibleWithStoreMetadata:metadata]) return candidate;
    }
    return nil;
}

/* The store's files: SQLite keeps up to two beside it. */
+ (NSArray *)suffixes
{
    return @[@"", @"-wal", @"-shm"];
}

- (BOOL)migrateStoreAtURL:(NSURL *)storeURL
{
    @try {
        return [self migrateStore:storeURL];
    } @catch (NSException *exception) {
        NSLog(@"HomeRow: migrating the store raised %@", exception);
        return NO;
    }
}

- (BOOL)migrateStore:(NSURL *)storeURL
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *path = [storeURL path];
    NSDictionary *metadata = [self metadataOfStoreAtURL:storeURL];
    NSManagedObjectModel *source = metadata ? [self modelOfStoreWithMetadata:metadata] : nil;
    if (!source) return NO;

    NSError *error = nil;
    NSMappingModel *mapping = [NSMappingModel inferredMappingModelForSourceModel:source destinationModel:_model error:&error];
    if (!mapping) {
        NSLog(@"HomeRow: no mapping model could be inferred: %@", error);
        return NO;
    }
    for (NSEntityMapping *each in [mapping entityMappings]) {
        if (![each destinationEntityName] || ![each sourceEntityName]) continue;
        [each setMappingType:NSCustomEntityMappingType];
        [each setEntityMigrationPolicyClassName:@"HRStoreMigrationPolicy"];
    }

    NSDictionary *destinationOptions = nil;
#if defined(__APPLE__)
    /* one file, no -wal/-shm beside it: the swap below is then a rename */
    destinationOptions = @{NSSQLitePragmasOption: @{@"journal_mode": @"DELETE"}};
#endif
    NSString *stamp = [NSString stringWithFormat:@"%ld", (long)[[NSDate date] timeIntervalSince1970]];
    NSString *migrated = [path stringByAppendingFormat:@".migrating-%@", stamp];
    NSMigrationManager *manager = [[NSMigrationManager alloc] initWithSourceModel:source destinationModel:_model];
#if defined(__APPLE__)
    /* Row by row, by the policy: an inferred mapping is otherwise done in the
     * database, and the policy never asked. */
    [manager setUsesStoreSpecificMigrationManager:NO];
#endif
    [manager setUserInfo:_device ? @{HRMigrationDeviceKey: _device} : @{}];
    if (![manager migrateStoreFromURL:storeURL type:NSSQLiteStoreType options:nil withMappingModel:mapping
                     toDestinationURL:[NSURL fileURLWithPath:migrated] destinationType:NSSQLiteStoreType
                   destinationOptions:destinationOptions error:&error]) {
        NSLog(@"HomeRow: migrating the store failed: %@", error);
        for (NSString *suffix in [HRStoreMigration suffixes]) [fm removeItemAtPath:[migrated stringByAppendingString:suffix] error:NULL];
        return NO;
    }
    /* the old store's sidecars go with it; the new store has none */
    NSString *backup = [path stringByAppendingFormat:@".before-migration-%@", stamp];
    if (![fm moveItemAtPath:path toPath:backup error:NULL]) return NO;
    for (NSString *suffix in @[@"-wal", @"-shm"]) {
        [fm moveItemAtPath:[path stringByAppendingString:suffix] toPath:[backup stringByAppendingString:suffix] error:NULL];
    }
    if (![fm moveItemAtPath:migrated toPath:path error:NULL]) {
        for (NSString *suffix in [HRStoreMigration suffixes]) {
            [fm moveItemAtPath:[backup stringByAppendingString:suffix] toPath:[path stringByAppendingString:suffix] error:NULL];
        }
        return NO;
    }
    NSLog(@"HomeRow: the store was migrated to the current model; the old one is %@", [backup lastPathComponent]);
    return YES;
}

@end

@implementation HRStoreMigrationPolicy

/* character -> its counts, of the old model's KeyStat rows (no times before
 * model 3). */
- (NSDictionary *)countsOfKeyStats:(id)keyStats
{
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    for (NSManagedObject *k in keyStats) {
        NSString *character = [k valueForKey:@"character"];
        if ([character length] == 0) continue;
        BOOL timed = [[k entity] attributesByName][@"timedHits"] != nil;
        counts[character] = @{@"hits": [k valueForKey:@"hits"] ?: @0, @"misses": [k valueForKey:@"misses"] ?: @0,
                              @"timed": (timed ? [k valueForKey:@"timedHits"] : nil) ?: @0,
                              @"time": (timed ? [k valueForKey:@"totalTime"] : nil) ?: @0.0};
    }
    return counts;
}

- (BOOL)createDestinationInstancesForSourceInstance:(NSManagedObject *)source
                                      entityMapping:(NSEntityMapping *)mapping
                                            manager:(NSMigrationManager *)manager
                                              error:(NSError **)error
{
    if (![super createDestinationInstancesForSourceInstance:source entityMapping:mapping manager:manager error:error]) return NO;
    NSManagedObject *made = [[manager destinationInstancesForEntityMappingNamed:[mapping name] sourceInstances:@[source]] lastObject];
    NSDictionary *attributes = [[made entity] attributesByName];
    if (attributes[@"keyCounts"] && [[source entity] relationshipsByName][@"keyStats"]) {
        NSDictionary *counts = [self countsOfKeyStats:[source valueForKey:@"keyStats"]];
        if ([counts count] > 0) [made setValue:HRDataFromPropertyList(counts) forKey:@"keyCounts"];
    }
    if (attributes[@"uuid"] && [[made valueForKey:@"uuid"] length] == 0) {
        [made setValue:[[NSUUID UUID] UUIDString] forKey:@"uuid"];
    }
    if (attributes[@"device"] && ![made valueForKey:@"device"]) {
        [made setValue:[manager userInfo][HRMigrationDeviceKey] forKey:@"device"];
    }
    return YES;
}

@end

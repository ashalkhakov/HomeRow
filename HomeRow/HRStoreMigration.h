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

/* Brings a store written with an earlier version of the model to the current
 * one.  Not left to Core Data: the key counts, rows of their own until model
 * 4, go into their result, which no inferred mapping does, and automatic
 * migration looks for the old model in the main bundle only, the wrong place
 * under a test runner. */
@interface HRStoreMigration : NSObject

/* `modelURL` the HomeRow.momd the versions are in; `device` whose rows the
 * places in courses and the lesson records of the old store become. */
- (instancetype)initWithModel:(NSManagedObjectModel *)model modelURL:(NSURL *)modelURL device:(NSString *)device;

/* NO for a store that is there and was written with another model. */
- (BOOL)storeIsCurrentAtURL:(NSURL *)storeURL;
/* The store is replaced by a migrated one; the old one is kept beside it, as
 * <store>.before-migration-<timestamp>.  NO means "could not", for any
 * reason, and the store is as it was. */
- (BOOL)migrateStoreAtURL:(NSURL *)storeURL;

@end

/* What a row becomes in the current model, beyond its attributes: its key
 * counts in it, a uuid if it had none, whose it is. */
@interface HRStoreMigrationPolicy : NSEntityMigrationPolicy
@end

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

@class HRKeyboardLayout;

/* One step of the first steps: a short page to read with keys lit on the
 * keyboard, or a drill to type. */
@interface HRFirstStep : NSObject
@property (nonatomic, readonly, copy) NSString *text;
/* The characters lit on the keyboard (and their fingers on the hands)
 * while the page is up; @" " is the space bar.  Empty for a drill: there
 * the next key is lit. */
@property (nonatomic, readonly, copy) NSString *shownKeys;
/* What to type; nil for a page. */
@property (nonatomic, readonly, copy) NSString *drill;
- (BOOL)isDrill;
@end

/* Where the fingers go, before any course: the home row and its bumps, each
 * finger on its own home key, the thumb on Space, then the keys straight
 * above and below.  Made from the layout, so Dvorak's home row is aoeu
 * htns; the positions are the keyboard's, the same on every layout.
 * Foundation only. */
@interface HRFirstSteps : NSObject

/* Empty when the layout has no full home row. */
+ (NSArray<HRFirstStep *> *)stepsForLayout:(HRKeyboardLayout *)layout;

/* The eight home keys, left little finger first: @"asdfjkl;" on QWERTY;
 * nil when one is missing. */
+ (NSString *)homeKeysOfLayout:(HRKeyboardLayout *)layout;

@end

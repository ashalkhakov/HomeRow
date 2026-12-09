/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRFirstSteps.h"
#import "HRKeyboardLayout.h"

@implementation HRFirstStep

- (instancetype)initWithText:(NSString *)text shownKeys:(NSString *)shownKeys drill:(NSString *)drill
{
    if ((self = [super init])) {
        _text = [text copy];
        _shownKeys = [shownKeys copy] ?: @"";
        _drill = [drill copy];
    }
    return self;
}

- (BOOL)isDrill { return _drill != nil; }

@end

/* The home keys' columns on the middle letter row: A S D F and J K L ; */
static const NSUInteger HRHomeColumns[8] = { 0, 1, 2, 3, 6, 7, 8, 9 };

@implementation HRFirstSteps

/* The plain character of a key, or nil. */
+ (NSString *)keyOfLayout:(HRKeyboardLayout *)layout row:(NSUInteger)row column:(NSUInteger)column
{
    if (row >= [layout numberOfRows] || column >= [layout numberOfKeysInRow:row]) return nil;
    NSArray *chars = [layout charactersForKeyAtRow:row column:column];
    NSString *c = [chars count] > 0 ? chars[0] : nil;
    return [c length] == 1 ? c : nil;
}

/* The key in `row` the same finger reaches from home key `i`; nil when that
 * key is not the home finger's.  ISO's bottom row has one more key on the
 * left, so its keys sit one column further on. */
+ (NSString *)keyOfLayout:(HRKeyboardLayout *)layout inRow:(NSUInteger)row fromHome:(NSUInteger)i
{
    NSUInteger column = HRHomeColumns[i] + ((row == 3 && layout.geometry == HRKeyboardISO) ? 1 : 0);
    NSString *key = [self keyOfLayout:layout row:row column:column];
    if (!key) return nil;
    if ([layout fingerForKeyAtRow:row column:column] != [layout fingerForKeyAtRow:2 column:HRHomeColumns[i]]) return nil;
    return key;
}

+ (NSString *)homeKeysOfLayout:(HRKeyboardLayout *)layout
{
    NSMutableString *keys = [NSMutableString string];
    for (NSUInteger i = 0; i < 8; i++) {
        NSString *key = [self keyOfLayout:layout row:2 column:HRHomeColumns[i]];
        if (!key) return nil;
        [keys appendString:key];
    }
    return keys;
}

/* "aqa sws ded frf ..." for the keys above (row 1) or below (row 3) */
+ (NSString *)reachesOfLayout:(HRKeyboardLayout *)layout row:(NSUInteger)row home:(NSString *)home keys:(NSMutableString *)reached
{
    NSMutableArray *groups = [NSMutableArray array];
    for (NSUInteger i = 0; i < 8; i++) {
        NSString *key = [self keyOfLayout:layout inRow:row fromHome:i];
        if (!key) continue;
        NSString *h = [home substringWithRange:NSMakeRange(i, 1)];
        [reached appendString:key];
        [groups addObject:[NSString stringWithFormat:@"%@%@%@", h, key, h]];
    }
    return [groups componentsJoinedByString:@" "];
}

+ (NSArray<HRFirstStep *> *)stepsForLayout:(HRKeyboardLayout *)layout
{
    NSString *home = [self homeKeysOfLayout:layout];
    if (!home) return @[];
    NSString *left = [home substringToIndex:4];
    NSString *right = [home substringFromIndex:4];
    NSString *(^reversed)(NSString *) = ^NSString *(NSString *s) {
        NSMutableString *r = [NSMutableString string];
        for (NSInteger i = (NSInteger)[s length] - 1; i >= 0; i--) [r appendString:[s substringWithRange:NSMakeRange((NSUInteger)i, 1)]];
        return r;
    };
    NSString *bumps = [NSString stringWithFormat:@"%@%@", [left substringFromIndex:3], [right substringToIndex:1]];
    NSMutableString *above = [NSMutableString string];
    NSMutableString *below = [NSMutableString string];
    NSString *aboveDrill = [self reachesOfLayout:layout row:1 home:home keys:above];
    NSString *belowDrill = [self reachesOfLayout:layout row:3 home:home keys:below];

    NSMutableArray *steps = [NSMutableArray array];
    void (^page)(NSString *, NSString *) = ^(NSString *text, NSString *keys) {
        [steps addObject:[[HRFirstStep alloc] initWithText:text shownKeys:keys drill:nil]];
    };
    void (^drill)(NSString *, NSString *) = ^(NSString *caption, NSString *text) {
        [steps addObject:[[HRFirstStep alloc] initWithText:caption shownKeys:@"" drill:text]];
    };

    page([NSString stringWithFormat:NSLocalizedString(@"Rest your fingers on the home row:\n%@ under the left hand, %@ under the right.\n\nYour thumbs rest on the space bar.\n\nReturn or Space to go on.", nil),
          [left uppercaseString], [right uppercaseString]],
         [home stringByAppendingString:@" "]);
    page([NSString stringWithFormat:NSLocalizedString(@"Feel the bumps on %@ and %@.\n\nYour index fingers find them without looking,\nand every finger comes back home after each key.", nil),
          [[bumps substringToIndex:1] uppercaseString], [[bumps substringFromIndex:1] uppercaseString]],
         bumps);
    page(NSLocalizedString(@"Each finger has a key of its own.\n\nPress the lit key with the lit finger,\nand keep your eyes on the screen.", nil), home);
    drill(NSLocalizedString(@"Left hand: little, ring, middle, index.", nil),
          [NSString stringWithFormat:@"%@%@%@", left, reversed(left), left]);
    drill(NSLocalizedString(@"Right hand: index, middle, ring, little.", nil),
          [NSString stringWithFormat:@"%@%@%@", right, reversed(right), right]);
    page(NSLocalizedString(@"Your right thumb presses the space bar.\n\nThe other fingers stay home while it does.", nil), @" ");
    drill(NSLocalizedString(@"Home keys, with a space between.", nil),
          [NSString stringWithFormat:@"%@ %@ %@ %@", left, right, reversed(left), reversed(right)]);
    if ([above length] > 0) {
        page(NSLocalizedString(@"Each finger reaches straight up to the key above its own,\nand comes back home.", nil), above);
        drill(NSLocalizedString(@"Up, and back home.", nil), aboveDrill);
    }
    if ([below length] > 0) {
        page(NSLocalizedString(@"And straight down to the key below,\nand back home again.", nil), below);
        drill(NSLocalizedString(@"Down, and back home.", nil), belowDrill);
    }
    page(NSLocalizedString(@"That is all there is to it: every key belongs to one finger.\n\nThe course takes it from here, a few keys at a time.", nil), @"");
    return steps;
}

@end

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
#import "HRFirstSteps.h"
#import "HRKeyboardLayout.h"

@interface HRFirstStepsTests : XCTestCase
@end

@implementation HRFirstStepsTests

- (HRKeyboardLayout *)layoutNamed:(NSString *)name
{
    NSString *dir = [[[NSProcessInfo processInfo] environment] objectForKey:@"HR_LAYOUTS_DIR"];
    if ([dir length] == 0) dir = [[[NSBundle bundleForClass:[self class]] resourcePath] stringByAppendingPathComponent:@"Layouts"];
    NSError *e = nil;
    HRKeyboardLayout *l = [HRKeyboardLayout layoutWithContentsOfFile:[[dir stringByAppendingPathComponent:name] stringByAppendingPathExtension:@"plist"] error:&e];
    XCTAssertNotNil(l, @"%@: %@", name, e);
    return l;
}

- (NSArray *)drillsOf:(NSArray *)steps
{
    NSMutableArray *drills = [NSMutableArray array];
    for (HRFirstStep *step in steps) if ([step isDrill]) [drills addObject:step.drill];
    return drills;
}

- (void)testQwertyGoesFromTheHomeRowToTheKeysAboveAndBelow
{
    HRKeyboardLayout *qwerty = [self layoutNamed:@"qwerty"];
    XCTAssertEqualObjects([HRFirstSteps homeKeysOfLayout:qwerty], @"asdfjkl;");
    NSArray *steps = [HRFirstSteps stepsForLayout:qwerty];
    HRFirstStep *first = steps[0];
    XCTAssertFalse([first isDrill]);
    XCTAssertEqualObjects(first.shownKeys, @"asdfjkl; ");
    XCTAssertTrue([first.text rangeOfString:@"ASDF"].location != NSNotFound);
    XCTAssertEqualObjects(((HRFirstStep *)steps[1]).shownKeys, @"fj");
    XCTAssertEqualObjects([self drillsOf:steps], (@[ @"asdffdsaasdf", @"jkl;;lkjjkl;", @"asdf jkl; fdsa ;lkj",
                                                     @"aqa sws ded frf juj kik lol ;p;",
                                                     @"aza sxs dcd fvf jmj k,k l.l ;/;" ]));
    HRFirstStep *last = [steps lastObject];
    XCTAssertFalse([last isDrill]);
    for (HRFirstStep *step in steps) XCTAssertTrue([step.text length] > 0);
}

- (void)testEveryDrillCanBeTypedOnItsLayout
{
    for (NSString *name in @[ @"qwerty", @"dvorak", @"colemak", @"qwertz" ]) {
        HRKeyboardLayout *layout = [self layoutNamed:name];
        for (NSString *drill in [self drillsOf:[HRFirstSteps stepsForLayout:layout]]) {
            for (NSUInteger i = 0; i < [drill length]; i++) {
                NSString *c = [drill substringWithRange:NSMakeRange(i, 1)];
                XCTAssertTrue([[layout fingersForInput:c] count] > 0, @"%@: %@ in %@", name, c, drill);
            }
        }
    }
}

- (void)testOtherLayoutsHaveTheirOwnHomeRow
{
    XCTAssertEqualObjects([HRFirstSteps homeKeysOfLayout:[self layoutNamed:@"dvorak"]], @"aoeuhtns");
    XCTAssertEqualObjects([HRFirstSteps homeKeysOfLayout:[self layoutNamed:@"colemak"]], @"arstneio");
}

- (void)testIsoKeysBelowAreOneColumnOn
{
    NSArray *drills = [self drillsOf:[HRFirstSteps stepsForLayout:[self layoutNamed:@"qwertz"]]];
    XCTAssertEqualObjects([drills lastObject], @"aya sxs dcd fvf jmj k,k l.l ö-ö");
}

@end

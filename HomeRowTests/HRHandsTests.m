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
#import <AppKit/AppKit.h>
#import <UDSVGKit/UDSVGKit.h>
#import <UDSVGKitUI/UDSVGKitUI.h>
#import "HRHandsView.h"
#import "HRKeyboardDock.h"
#import "HRKeyboardView.h"
#import "HRKeyboardLayout.h"
#import "HRTheme.h"

@interface HRHandsTests : XCTestCase
@end

@implementation HRHandsTests

- (HRKeyboardLayout *)qwerty
{
    NSString *dir = [[[NSProcessInfo processInfo] environment] objectForKey:@"HR_LAYOUTS_DIR"];
    if ([dir length] == 0) dir = [[[NSBundle bundleForClass:[self class]] resourcePath] stringByAppendingPathComponent:@"Layouts"];
    NSError *e = nil;
    HRKeyboardLayout *l = [HRKeyboardLayout layoutWithContentsOfFile:[dir stringByAppendingPathComponent:@"qwerty.plist"] error:&e];
    XCTAssertNotNil(l, @"%@", e);
    return l;
}

- (UDSVGNode *)finger:(NSString *)identifier of:(UDSVGView *)hand
{
    return [hand.document nodeForIdentifier:identifier];
}

- (void)testHandsLoadFromTheirXIBConnected
{
    HRKeyboardDock *dock = [[HRKeyboardDock alloc] init];
    XCTAssertTrue([dock loadHands]);
    HRHandsView *hands = dock.handsView;
    XCTAssertTrue([hands isKindOfClass:[HRHandsView class]]);
    XCTAssertTrue([hands.leftHandView isKindOfClass:[UDSVGView class]]);
    XCTAssertTrue([hands.rightHandView isKindOfClass:[UDSVGView class]]);
    XCTAssertEqual([hands.leftHandView superview], hands);
    XCTAssertEqual([hands.rightHandView superview], hands);
    XCTAssertLessThan(NSMaxX([hands.leftHandView frame]), NSMaxX([hands.rightHandView frame]));
    for (NSString *identifier in @[ @"thumb", @"index", @"middle", @"ring", @"little" ]) {
        XCTAssertNotNil([self finger:identifier of:hands.leftHandView], @"left %@", identifier);
        XCTAssertNotNil([self finger:identifier of:hands.rightHandView], @"right %@", identifier);
    }
    XCTAssertTrue([dock loadHands]);
    XCTAssertEqual(dock.handsView, hands);
}

- (void)testEachHandHoldsItsOwnFingers
{
    HRHandsView *hands = [[HRHandsView alloc] initWithFrame:NSZeroRect];
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerLeftLittle left:YES], @[ @"little" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerLeftIndex left:YES], @[ @"index" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerRightIndex left:NO], @[ @"index" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerRightRing left:NO], @[ @"ring" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerThumb left:YES], @[ @"thumb" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerThumb left:NO], @[ @"thumb" ]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerRightIndex left:YES], @[]);
    XCTAssertEqualObjects([hands pathIdentifiersOfFinger:HRFingerLeftRing left:NO], @[]);
}

- (void)testLitFingersTakeTheAccentAndTheRestTheirKeysColour
{
    HRKeyboardDock *dock = [[HRKeyboardDock alloc] init];
    XCTAssertTrue([dock loadHands]);
    HRTheme *theme = [HRTheme themeNamed:@"light"];
    dock.theme = theme;
    HRHandsView *hands = dock.handsView;
    NSMutableIndexSet *lit = [NSMutableIndexSet indexSetWithIndex:HRFingerLeftIndex];
    [lit addIndex:HRFingerRightLittle];
    hands.litFingers = lit;

    NSString *accent = [HRTheme hexFromColor:theme.accent];
    UDSVGNode *leftIndex = [self finger:@"index" of:hands.leftHandView];
    XCTAssertEqualObjects(leftIndex.attributes[@"fill"], accent);
    XCTAssertEqualObjects(leftIndex.attributes[@"fill-opacity"], @"0.8");
    XCTAssertEqualObjects([self finger:@"little" of:hands.rightHandView].attributes[@"fill"], accent);

    UDSVGNode *rightIndex = [self finger:@"index" of:hands.rightHandView];
    XCTAssertEqualObjects(rightIndex.attributes[@"fill"], [HRTheme hexFromColor:[theme tintForFinger:HRFingerRightIndex]]);
    XCTAssertEqualObjects(rightIndex.attributes[@"fill-opacity"], @"0.3");

    hands.litFingers = [NSIndexSet indexSet];
    XCTAssertEqualObjects(leftIndex.attributes[@"fill"], [HRTheme hexFromColor:[theme tintForFinger:HRFingerLeftIndex]]);
}

- (void)testTheDockPutsTheHandsUnderTheKeyboardAndLightsTheNextKeysFingers
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 420)
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    [window setReleasedWhenClosed:NO];
    NSView *content = [window contentView];
    HRKeyboardView *keyboard = [[HRKeyboardView alloc] initWithFrame:NSMakeRect(0, 0, 900, 200)];
    NSView *typing = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 372)];
    NSView *results = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 372)];
    [content addSubview:keyboard];
    [content addSubview:typing];
    [content addSubview:results];

    HRKeyboardDock *dock = [[HRKeyboardDock alloc] init];
    dock.window = window;
    dock.keyboardView = keyboard;
    dock.typingView = typing;
    dock.resultsView = results;
    dock.theme = [HRTheme themeNamed:@"light"];

    [dock showLayout:[self qwerty] wanted:YES expectedInput:@"F"];
    HRHandsView *hands = dock.handsView;
    XCTAssertEqual([hands superview], content);
    XCTAssertFalse([hands isHidden]);
    CGFloat width = NSWidth([content bounds]);
    XCTAssertEqualWithAccuracy(NSHeight([hands frame]), [HRHandsView heightForWidth:width], 0.5);
    XCTAssertEqualWithAccuracy(NSMinY([hands frame]), 0.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMinY([keyboard frame]), NSMaxY([hands frame]), 0.5);
    XCTAssertEqualWithAccuracy(NSMinY([typing frame]), NSMaxY([keyboard frame]), 0.5);
    NSMutableIndexSet *capitalF = [NSMutableIndexSet indexSetWithIndex:HRFingerLeftIndex];
    [capitalF addIndex:HRFingerRightLittle];
    XCTAssertEqualObjects(hands.litFingers, capitalF);

    [dock showLayout:[self qwerty] wanted:YES expectedInput:@" "];
    XCTAssertEqualObjects(hands.litFingers, [NSIndexSet indexSetWithIndex:HRFingerThumb]);

    [dock showLayout:[self qwerty] wanted:NO expectedInput:@"f"];
    XCTAssertTrue([hands isHidden]);
    XCTAssertEqual([hands.litFingers count], (NSUInteger)0);
    XCTAssertEqualWithAccuracy(NSMinY([typing frame]), 0.0, 0.5);
    [window close];
}

@end

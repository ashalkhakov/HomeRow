/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import "HRHandsView.h"
#import "HRTheme.h"
#import "HRKeyboardView.h"
#import <UDSVGKit/UDSVGKit.h>
#import <UDSVGKitUI/UDSVGKitUI.h>

static NSString * const HRFingerPaths[] = { @"little", @"ring", @"middle", @"index" };
/* Where each hand's middle is, as a share of the board's width: under A-F
 * and under J-; on a 15-unit board. */
static const CGFloat HRLeftHandCentre = 0.25;
static const CGFloat HRRightHandCentre = 0.65;

@implementation HRHandsView

- (void)awakeFromNib
{
    [super awakeFromNib];
    _litFingers = [NSIndexSet indexSet];
    NSBundle *bundle = [NSBundle bundleForClass:[HRHandsView class]];
    _leftHandView.document = [UDSVGDocument documentWithContentsOfURL:[bundle URLForResource:@"HRHandLeft" withExtension:@"svg"] error:NULL];
    _rightHandView.document = [UDSVGDocument documentWithContentsOfURL:[bundle URLForResource:@"HRHandRight" withExtension:@"svg"] error:NULL];
    [self placeHands];
    [self sync];
}

+ (CGFloat)heightForWidth:(CGFloat)width
{
    return round(MIN(200.0, MAX(110.0, [HRKeyboardView boardWidthForWidth:width] * 0.26)));
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize
{
    [self placeHands];
}

- (void)placeHands
{
    NSRect b = [self bounds];
    CGFloat board = [HRKeyboardView boardWidthForWidth:NSWidth(b)];
    CGFloat left = (NSWidth(b) - board) / 2.0;
    CGFloat h = MAX(0.0, NSHeight(b) - 16.0);
    CGSize size = _leftHandView.document.size;
    CGFloat w = size.height > 0 ? round(h * size.width / size.height) : h;
    [_leftHandView setFrame:NSMakeRect(round(left + board * HRLeftHandCentre - w / 2.0), 8.0, w, h)];
    [_rightHandView setFrame:NSMakeRect(round(left + board * HRRightHandCentre - w / 2.0), 8.0, w, h)];
}

- (BOOL)isOpaque { return _theme != nil; }

/* The keyboard's ground, so the two read as one. */
- (void)drawRect:(NSRect)dirtyRect
{
    if (!_theme) return;
    [_theme.background setFill];
    NSRectFill(dirtyRect);
}

- (void)setTheme:(HRTheme *)theme
{
    _theme = theme;
    [self sync];
    [self setNeedsDisplay:YES];
}

- (void)setLitFingers:(NSIndexSet *)litFingers
{
    if ([_litFingers isEqualToIndexSet:litFingers]) return;
    _litFingers = [litFingers copy] ?: [NSIndexSet indexSet];
    [self sync];
}

- (NSArray *)pathIdentifiersOfFinger:(HRFinger)finger left:(BOOL)left
{
    if (finger == HRFingerThumb) return @[ @"thumb" ];
    if (left && finger <= HRFingerLeftIndex) return @[ HRFingerPaths[finger] ];
    if (!left && finger >= HRFingerRightIndex && finger <= HRFingerRightLittle) {
        return @[ HRFingerPaths[HRFingerRightLittle - finger] ];
    }
    return @[];
}

- (void)sync
{
    [self syncHand:_leftHandView left:YES];
    [self syncHand:_rightHandView left:NO];
}

/* Lit fingers take the accent, as the keyboard's lit key does; the rest a
 * wash of their keys' colour. */
- (void)syncHand:(UDSVGView *)hand left:(BOOL)left
{
    for (HRFinger finger = HRFingerLeftLittle; finger <= HRFingerThumb; finger++) {
        BOOL lit = [_litFingers containsIndex:finger];
        NSString *hex = _theme ? [HRTheme hexFromColor:(lit ? _theme.accent : [_theme tintForFinger:finger])] : nil;
        for (NSString *identifier in [self pathIdentifiersOfFinger:finger left:left]) {
            UDSVGNode *path = [hand.document nodeForIdentifier:identifier];
            [path setValue:(hex ?: @"none") forAttribute:@"fill"];
            [path setValue:(lit ? @"0.8" : @"0.3") forAttribute:@"fill-opacity"];
        }
    }
    [hand setNeedsDisplay:YES];
}

@end

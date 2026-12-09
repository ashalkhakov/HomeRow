/*
 * This file is part of HomeRow, a typing tutor for GNUstep and Cocoa.
 * Copyright (C) 2026 Artyom Shalkhakov
 *
 * HomeRow is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free
 * Software Foundation, either version 3 of the License, or (at your option)
 * any later version.  It comes with ABSOLUTELY NO WARRANTY.  See COPYING.
 */
#import <AppKit/AppKit.h>
#import "HRKeyboardLayout.h"

@class UDSVGView;
@class HRTheme;

/* Two hands from the back, under the on-screen keyboard: each under its
 * home keys, each finger tinted the colour of its keys, and the fingers
 * that type the next key lit.
 * Hands.xib; the drawings are HRHandLeft.svg and HRHandRight.svg, whose
 * fingers are the paths #thumb, #index, #middle, #ring and #little.
 *
 * It only shows; it takes no input. */
@interface HRHandsView : NSView

@property (nonatomic, strong) IBOutlet UDSVGView *leftHandView;
@property (nonatomic, strong) IBOutlet UDSVGView *rightHandView;
/* Between the hands: which finger a key is, after a wrong one. */
@property (nonatomic, strong) IBOutlet NSTextField *noteField;

@property (nonatomic, strong) HRTheme *theme;
/* HRFinger values; empty for none. */
@property (nonatomic, copy) NSIndexSet *litFingers;

/* Says `note` between the hands for a few seconds; nil to clear it. */
- (void)showNote:(NSString *)note;
/* `fingers` (HRFinger values) blink a few times, whatever is lit. */
- (void)flashFingers:(NSIndexSet *)fingers;

/* The paths of one hand that draw a finger: none for the other hand's
 * fingers; the thumb is in both. */
- (NSArray *)pathIdentifiersOfFinger:(HRFinger)finger left:(BOOL)left;

/* The height of the hands under a keyboard of a given width. */
+ (CGFloat)heightForWidth:(CGFloat)width;

@end

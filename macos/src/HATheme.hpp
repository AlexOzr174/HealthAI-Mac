#pragma once

#import <AppKit/AppKit.h>

@interface HAFlippedView : NSView
@end

NSColor *HAAccentColor(void);
NSColor *HASoftFillColor(void);
NSImage *HABadgeIcon(NSString *symbol, NSColor *tint);
NSView *HAPageHeader(NSString *title, NSString *subtitle, NSString *symbol, NSColor *tint);
NSView *HACardView(void);
NSTextField *HATextLabel(NSString *text, CGFloat size, NSFontWeight weight);
NSTextField *HACaption(NSString *text);
NSButton *HAPrimaryButton(NSString *title, id target, SEL action);
NSButton *HASecondaryButton(NSString *title, id target, SEL action);
NSView *HAFormRow(NSString *label, NSView *field);
NSView *HAMetricCard(NSString *title, NSString *value, NSString *hint, NSColor *tint);
NSView *HAProgressRow(NSString *title, double value, double goal, NSColor *tint);
NSView *HAChatBubble(BOOL fromUser, NSString *text, NSTextField **labelOut);
void HAPinWidth(NSView *view, NSView *parent);
void HAScrollToBottom(NSScrollView *scroll);
NSStackView *HAColumnStack(NSArray<NSView *> *views);

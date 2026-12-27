#import "HATheme.hpp"

@implementation HAFlippedView
- (BOOL)isFlipped {
    return YES;
}
@end

NSColor *HAAccentColor(void) {
    return [NSColor colorWithCalibratedRed:0.12 green:0.62 blue:0.45 alpha:1.0];
}

NSColor *HASoftFillColor(void) {
    return [NSColor.controlBackgroundColor colorWithAlphaComponent:0.92];
}

static NSImage *HASymbolImage(NSString *symbol) {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:symbol];
    if (!image) {
        image = [NSImage imageWithSystemSymbolName:@"circle.fill" accessibilityDescription:symbol];
    }
    return image;
}

NSImage *HABadgeIcon(NSString *symbol, NSColor *tint) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(22, 22)
                                    flipped:NO
                             drawingHandler:^BOOL(NSRect dst) {
                                 NSBezierPath *bg = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(dst, 0.5, 0.5)
                                                                                    xRadius:7
                                                                                    yRadius:7];
                                 [tint setFill];
                                 [bg fill];
                                 NSImage *glyph = HASymbolImage(symbol);
                                 NSImageSymbolConfiguration *config =
                                     [NSImageSymbolConfiguration configurationWithPointSize:11
                                                                                    weight:NSFontWeightSemibold
                                                                                     scale:NSImageSymbolScaleMedium];
                                 glyph = [glyph imageWithSymbolConfiguration:config] ?: glyph;
                                 NSRect glyphRect = NSMakeRect(4, 4, 14, 14);
                                 [glyph drawInRect:glyphRect
                                          fromRect:NSZeroRect
                                         operation:NSCompositingOperationSourceOver
                                          fraction:1.0
                                    respectFlipped:YES
                                             hints:@{NSImageHintInterpolation : @(NSImageInterpolationHigh)}];
                                 return YES;
                             }];
    [image setTemplate:NO];
    return image;
}

NSTextField *HATextLabel(NSString *text, CGFloat size, NSFontWeight weight) {
    NSTextField *label = [NSTextField labelWithString:text ?: @""];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.maximumNumberOfLines = 0;
    label.alignment = NSTextAlignmentLeft;
    return label;
}

NSTextField *HACaption(NSString *text) {
    NSTextField *label = HATextLabel(text, 13, NSFontWeightRegular);
    label.textColor = NSColor.secondaryLabelColor;
    return label;
}

NSView *HAPageHeader(NSString *title, NSString *subtitle, NSString *symbol, NSColor *tint) {
    NSImageView *icon = [[NSImageView alloc] init];
    icon.image = HABadgeIcon(symbol, tint ?: HAAccentColor());
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon.widthAnchor constraintEqualToConstant:28].active = YES;
    [icon.heightAnchor constraintEqualToConstant:28].active = YES;

    NSTextField *titleLabel = HATextLabel(title, 26, NSFontWeightSemibold);
    NSTextField *subtitleLabel = HACaption(subtitle ?: @"");
    NSStackView *text = [NSStackView stackViewWithViews:@[ titleLabel, subtitleLabel ]];
    text.orientation = NSUserInterfaceLayoutOrientationVertical;
    text.alignment = NSLayoutAttributeLeading;
    text.spacing = 3;

    NSStackView *row = [NSStackView stackViewWithViews:@[ icon, text ]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 12;
    return row;
}

NSView *HACardView(void) {
    NSBox *box = [[NSBox alloc] init];
    box.boxType = NSBoxCustom;
    box.titlePosition = NSNoTitle;
    box.cornerRadius = 16;
    box.borderWidth = 1;
    box.borderColor = [NSColor.separatorColor colorWithAlphaComponent:0.55];
    box.fillColor = HASoftFillColor();
    box.contentViewMargins = NSMakeSize(16, 14);
    return box;
}

NSButton *HAPrimaryButton(NSString *title, id target, SEL action) {
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.bezelStyle = NSBezelStyleRounded;
    button.controlSize = NSControlSizeLarge;
    button.bezelColor = HAAccentColor();
    return button;
}

NSButton *HASecondaryButton(NSString *title, id target, SEL action) {
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.bezelStyle = NSBezelStyleRounded;
    button.controlSize = NSControlSizeLarge;
    return button;
}

NSView *HAFormRow(NSString *label, NSView *field) {
    NSTextField *caption = HATextLabel(label, 13, NSFontWeightMedium);
    caption.alignment = NSTextAlignmentRight;
    caption.textColor = NSColor.secondaryLabelColor;
    caption.translatesAutoresizingMaskIntoConstraints = NO;
    [caption.widthAnchor constraintEqualToConstant:148].active = YES;
    field.translatesAutoresizingMaskIntoConstraints = NO;
    if ([field isKindOfClass:NSControl.class]) {
        [(NSControl *)field setFont:[NSFont systemFontOfSize:13]];
    }
    [field.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;
    NSStackView *row = [NSStackView stackViewWithViews:@[ caption, field ]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 12;
    return row;
}

NSView *HAMetricCard(NSString *title, NSString *value, NSString *hint, NSColor *tint) {
    NSView *card = HACardView();
    NSTextField *titleLabel = HACaption(title);
    NSTextField *valueLabel = HATextLabel(value, 22, NSFontWeightSemibold);
    valueLabel.textColor = tint ?: HAAccentColor();
    NSTextField *hintLabel = HACaption(hint ?: @"");
    NSStackView *stack = [NSStackView stackViewWithViews:@[ titleLabel, valueLabel, hintLabel ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
    ]];
    return card;
}

@interface HABarView : NSView
@property(nonatomic) double ratio;
@property(nonatomic, strong) NSColor *tint;
@end

@implementation HABarView
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    NSBezierPath *track = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:4 yRadius:4];
    [[NSColor.separatorColor colorWithAlphaComponent:0.35] setFill];
    [track fill];
    CGFloat width = MAX(0, MIN(1.0, self.ratio)) * self.bounds.size.width;
    if (width > 0) {
        NSRect fill = NSMakeRect(0, 0, width, self.bounds.size.height);
        NSBezierPath *bar = [NSBezierPath bezierPathWithRoundedRect:fill xRadius:4 yRadius:4];
        [(self.tint ?: HAAccentColor()) setFill];
        [bar fill];
    }
}
@end

NSView *HAProgressRow(NSString *title, double value, double goal, NSColor *tint) {
    NSTextField *left = HATextLabel(title, 13, NSFontWeightMedium);
    NSString *rightText = goal > 0 ? [NSString stringWithFormat:@"%.0f / %.0f", value, goal]
                                   : [NSString stringWithFormat:@"%.0f", value];
    NSTextField *right = HACaption(rightText);
    right.alignment = NSTextAlignmentRight;
    NSStackView *labels = [NSStackView stackViewWithViews:@[ left, right ]];
    labels.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    labels.distribution = NSStackViewDistributionFill;
    HABarView *bar = [[HABarView alloc] init];
    bar.ratio = goal > 0 ? value / goal : 0;
    bar.tint = tint;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [bar.heightAnchor constraintEqualToConstant:8].active = YES;
    NSStackView *stack = [NSStackView stackViewWithViews:@[ labels, bar ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 6;
    [bar.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    [labels.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    return stack;
}

NSView *HAChatBubble(BOOL fromUser, NSString *text, NSTextField **labelOut) {
    NSBox *bubble = [[NSBox alloc] init];
    bubble.boxType = NSBoxCustom;
    bubble.titlePosition = NSNoTitle;
    bubble.cornerRadius = 14;
    bubble.borderWidth = 0;
    bubble.fillColor = fromUser ? HAAccentColor() : [NSColor.labelColor colorWithAlphaComponent:0.10];
    bubble.borderWidth = fromUser ? 0 : 1;
    bubble.borderColor = [NSColor.separatorColor colorWithAlphaComponent:0.45];
    bubble.contentViewMargins = NSMakeSize(12, 8);
    NSTextField *label = HATextLabel(text ?: @"", 13.5, NSFontWeightRegular);
    label.textColor = fromUser ? NSColor.whiteColor : NSColor.labelColor;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [bubble addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:bubble.topAnchor constant:8],
        [label.leadingAnchor constraintEqualToAnchor:bubble.leadingAnchor constant:12],
        [label.trailingAnchor constraintEqualToAnchor:bubble.trailingAnchor constant:-12],
        [label.bottomAnchor constraintEqualToAnchor:bubble.bottomAnchor constant:-8],
        [bubble.widthAnchor constraintLessThanOrEqualToConstant:520],
    ]];
    if (labelOut) {
        *labelOut = label;
    }
    NSView *spacer = [[NSView alloc] init];
    [spacer setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView *row = [NSStackView stackViewWithViews:fromUser ? @[ spacer, bubble ] : @[ bubble, spacer ]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeTop;
    row.spacing = 8;
    return row;
}

void HAPinWidth(NSView *view, NSView *parent) {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [view.widthAnchor constraintEqualToAnchor:parent.widthAnchor].active = YES;
}

void HAScrollToBottom(NSScrollView *scroll) {
    if (!scroll.documentView) {
        return;
    }
    [scroll.documentView layoutSubtreeIfNeeded];
    NSClipView *clip = scroll.contentView;
    CGFloat maxY = MAX(0, scroll.documentView.frame.size.height - clip.bounds.size.height);
    [clip scrollToPoint:NSMakePoint(0, maxY)];
    [scroll reflectScrolledClipView:clip];
}

NSStackView *HAColumnStack(NSArray<NSView *> *views) {
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 14;
    for (NSView *view in views) {
        HAPinWidth(view, stack);
    }
    return stack;
}

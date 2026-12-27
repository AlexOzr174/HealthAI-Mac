#import "HAMainController.hpp"

#import "HABootstrap.hpp"
#import "HACalculator.hpp"
#import "HADatabase.hpp"
#import "HAPaths.hpp"
#import "HAServices.hpp"
#import "HAVision.hpp"
#import "HAModels.hpp"
#import "HAModules.hpp"
#import "HACatalog.hpp"
#import "HATheme.hpp"

static NSString *HAMealTitle(NSString *type) {
    if ([type isEqualToString:@"breakfast"]) return @"Завтрак";
    if ([type isEqualToString:@"lunch"]) return @"Обед";
    if ([type isEqualToString:@"dinner"]) return @"Ужин";
    return @"Перекус";
}

static NSString *HAMealSymbol(NSString *type) {
    if ([type isEqualToString:@"breakfast"]) return @"sunrise.fill";
    if ([type isEqualToString:@"lunch"]) return @"sun.max.fill";
    if ([type isEqualToString:@"dinner"]) return @"moon.fill";
    return @"leaf.fill";
}

static NSColor *HAMealTint(NSString *type) {
    if ([type isEqualToString:@"breakfast"]) return NSColor.systemOrangeColor;
    if ([type isEqualToString:@"lunch"]) return NSColor.systemYellowColor;
    if ([type isEqualToString:@"dinner"]) return NSColor.systemIndigoColor;
    return NSColor.systemGreenColor;
}

static NSString *HAGoalTitle(NSString *goal) {
    if ([goal isEqualToString:@"lose"]) return @"Похудение";
    if ([goal isEqualToString:@"gain"]) return @"Набор массы";
    if ([goal isEqualToString:@"healthy"]) return @"Здоровое питание";
    return @"Поддержание веса";
}

static NSView *HAInsetCard(NSView *inner) {
    NSView *card = HACardView();
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
        [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
    ]];
    return card;
}

@interface HABarChartView : NSView
@property(nonatomic, copy) NSArray<NSDictionary *> *rows;
@property(nonatomic) double target;
@end

@implementation HABarChartView
- (BOOL)isFlipped {
    return YES;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    [HASoftFillColor() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12] fill];
    if (self.rows.count == 0) {
        return;
    }
    BOOL empty = YES;
    for (NSDictionary *row in self.rows) {
        if ([row[@"calories"] doubleValue] > 0) {
            empty = NO;
            break;
        }
    }
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height - 28;
    CGFloat barW = MAX(14, (width - 28) / self.rows.count - 10);
    double maxValue = MAX(self.target, 1);
    for (NSDictionary *row in self.rows) {
        maxValue = MAX(maxValue, [row[@"calories"] doubleValue]);
    }
    for (NSUInteger i = 0; i < self.rows.count; ++i) {
        double value = [self.rows[i][@"calories"] doubleValue];
        CGFloat barH = (CGFloat)(value / maxValue * (height - 16));
        NSRect bar = NSMakeRect(16 + i * (barW + 10), height - barH, barW, barH);
        NSColor *tint = (value > self.target && self.target > 0) ? NSColor.systemOrangeColor : HAAccentColor();
        [tint setFill];
        [[NSBezierPath bezierPathWithRoundedRect:bar xRadius:5 yRadius:5] fill];
        NSString *day = self.rows[i][@"day"] ?: @"";
        if (day.length >= 10) {
            day = [day substringFromIndex:5];
        }
        NSDictionary *attrs = @{
            NSFontAttributeName : [NSFont systemFontOfSize:10],
            NSForegroundColorAttributeName : NSColor.secondaryLabelColor
        };
        NSSize size = [day sizeWithAttributes:attrs];
        [day drawAtPoint:NSMakePoint(NSMidX(bar) - size.width / 2.0, height + 6) withAttributes:attrs];
    }
    if (empty) {
        NSDictionary *attrs = @{
            NSFontAttributeName : [NSFont systemFontOfSize:13],
            NSForegroundColorAttributeName : NSColor.secondaryLabelColor
        };
        [@"Пока нет записей за эти дни" drawAtPoint:NSMakePoint(16, 16) withAttributes:attrs];
    }
    if (self.target > 0 && !empty) {
        CGFloat y = height - (CGFloat)(self.target / maxValue * (height - 16));
        [NSColor.systemRedColor setStroke];
        NSBezierPath *line = [NSBezierPath bezierPath];
        line.lineWidth = 1.5;
        [line moveToPoint:NSMakePoint(10, y)];
        [line lineToPoint:NSMakePoint(width - 10, y)];
        [line stroke];
    }
}
@end

@interface HAMainController () <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSTextFieldDelegate>
@end

@implementation HAMainController {
    NSArray<NSDictionary *> *_nav;
    NSTableView *_sidebar;
    NSView *_contentHost;
    NSString *_pageId;
    NSDate *_diaryDay;
    NSString *_photoPath;
    NSDictionary *_photoResult;
    NSScrollView *_chatScroll;
    NSStackView *_chatStack;
    NSTextField *_chatInput;
    NSButton *_chatSend;
    NSTextField *_assistantLabel;
    NSMutableString *_pendingChars;
    NSMutableString *_visibleAnswer;
    NSMutableString *_fullAnswer;
    NSTimer *_typeTimer;
    NSTimer *_thinkTimer;
    NSInteger _thinkStep;
    BOOL _chatBusy;
    BOOL _streamDone;
    BOOL _thinkShown;
    NSTextField *_calcAge;
    NSTextField *_calcHeight;
    NSTextField *_calcWeight;
    NSPopUpButton *_calcGender;
    NSPopUpButton *_calcActivity;
    NSPopUpButton *_calcGoal;
    NSTextField *_calcResult;
    NSTextField *_profileName;
    NSTextField *_profileAge;
    NSTextField *_profileHeight;
    NSTextField *_profileWeight;
    NSPopUpButton *_profileGender;
    NSPopUpButton *_profileActivity;
    NSPopUpButton *_profileGoal;
    NSTextField *_profileStatus;
    NSSearchField *_productSearch;
    NSTableView *_productTable;
    NSArray<NSDictionary *> *_productRows;
    NSSearchField *_recipeSearch;
    NSTableView *_recipeTable;
    NSArray<NSDictionary *> *_recipeRows;
    NSTextView *_recipeDetails;
    NSTableView *_diaryTable;
    NSArray<NSDictionary *> *_diaryRows;
    NSTextField *_diaryTitle;
    NSDate *_plannerWeek;
    NSMutableDictionary<NSString *, NSPopUpButton *> *_plannerPopups;
    NSTextView *_plannerShopping;
    BOOL _recipeShowAll;
    NSButton *_ketoBox;
    NSButton *_paleoBox;
    NSButton *_ifBox;
    NSPopUpButton *_pevznerPopup;
    NSTextField *_dietStatus;
    NSTextField *_dietAdvice;
    NSButton *_notifyEnabled;
    NSTextField *_notifyBreakfast;
    NSTextField *_notifyLunch;
    NSTextField *_notifyDinner;
    NSTextField *_notifyWaterMorning;
    NSTextField *_notifyWater;
    NSTextField *_notifyWaterAfternoon;
    NSTextField *_notifyWaterEvening;
    NSTextField *_notifyStatus;
    NSSecureTextField *_apiKeyField;
    NSPopUpButton *_apiService;
    NSTextField *_servicesStatus;
    NSWindow *_modelWindow;
    NSProgressIndicator *_modelBar;
    NSTextField *_modelTitle;
    NSTextField *_modelBody;
    BOOL _modelBusy;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _nav = @[
        @{@"id" : @"dashboard", @"title" : @"Дашборд", @"symbol" : @"square.grid.2x2.fill", @"tint" : HAAccentColor()},
        @{@"id" : @"profile", @"title" : @"Профиль", @"symbol" : @"person.crop.circle.fill", @"tint" : NSColor.systemIndigoColor},
        @{@"id" : @"calculator", @"title" : @"Калькулятор", @"symbol" : @"function", @"tint" : NSColor.systemOrangeColor},
        @{@"id" : @"diary", @"title" : @"Дневник", @"symbol" : @"book.fill", @"tint" : NSColor.systemBlueColor},
        @{@"id" : @"planner", @"title" : @"Планировщик", @"symbol" : @"calendar", @"tint" : NSColor.systemPurpleColor},
        @{@"id" : @"recipes", @"title" : @"Рецепты", @"symbol" : @"fork.knife", @"tint" : NSColor.systemRedColor},
        @{@"id" : @"products", @"title" : @"Продукты", @"symbol" : @"leaf.fill", @"tint" : NSColor.systemGreenColor},
        @{@"id" : @"photo", @"title" : @"Фото еды", @"symbol" : @"camera.fill", @"tint" : NSColor.systemPinkColor},
        @{@"id" : @"chat", @"title" : @"AI нутрициолог", @"symbol" : @"bubble.left.and.bubble.right.fill", @"tint" : NSColor.systemTealColor},
        @{@"id" : @"analytics", @"title" : @"Аналитика", @"symbol" : @"chart.bar.fill", @"tint" : NSColor.systemTealColor},
        @{@"id" : @"achievements", @"title" : @"Достижения", @"symbol" : @"star.circle.fill", @"tint" : NSColor.systemYellowColor},
        @{@"id" : @"notifications", @"title" : @"Уведомления", @"symbol" : @"bell.fill", @"tint" : NSColor.systemOrangeColor},
        @{@"id" : @"diets", @"title" : @"Диеты", @"symbol" : @"cross.case.fill", @"tint" : HAAccentColor()},
        @{@"id" : @"services", @"title" : @"Сервисы", @"symbol" : @"slider.horizontal.3", @"tint" : NSColor.systemGrayColor},
    ];
    _diaryDay = NSDate.date;
    _plannerWeek = NSDate.date;
    _pageId = @"dashboard";
    _pendingChars = [NSMutableString string];
    _visibleAnswer = [NSMutableString string];
    _fullAnswer = [NSMutableString string];
    HAClearChat();
    [self buildSplit];
    if (!HAHasUser()) {
        [self showPage:@"onboarding"];
        [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    } else {
        [self showPage:@"dashboard"];
    }
}

- (void)buildSplit {
    NSViewController *sideVC = [[NSViewController alloc] init];
    NSVisualEffectView *side = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, 248, 760)];
    side.material = NSVisualEffectMaterialSidebar;
    side.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    sideVC.view = side;

    NSImageView *logo = [[NSImageView alloc] init];
    logo.image = HABadgeIcon(@"heart.fill", HAAccentColor());
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    NSTextField *brand = HATextLabel(@"HealthAI", 20, NSFontWeightSemibold);
    NSTextField *subtitle = HACaption(@"Питание и привычки");
    brand.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    [side addSubview:logo];
    [side addSubview:brand];
    [side addSubview:subtitle];

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    _sidebar = [[NSTableView alloc] init];
    _sidebar.headerView = nil;
    _sidebar.rowHeight = 32;
    _sidebar.intercellSpacing = NSMakeSize(0, 2);
    _sidebar.selectionHighlightStyle = NSTableViewSelectionHighlightStyleSourceList;
    _sidebar.backgroundColor = NSColor.clearColor;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"nav"];
    col.width = 220;
    [_sidebar addTableColumn:col];
    _sidebar.dataSource = self;
    _sidebar.delegate = self;
    scroll.documentView = _sidebar;
    [side addSubview:scroll];

    [NSLayoutConstraint activateConstraints:@[
        [logo.topAnchor constraintEqualToAnchor:side.topAnchor constant:20],
        [logo.leadingAnchor constraintEqualToAnchor:side.leadingAnchor constant:16],
        [logo.widthAnchor constraintEqualToConstant:28],
        [logo.heightAnchor constraintEqualToConstant:28],
        [brand.centerYAnchor constraintEqualToAnchor:logo.centerYAnchor constant:-7],
        [brand.leadingAnchor constraintEqualToAnchor:logo.trailingAnchor constant:10],
        [subtitle.topAnchor constraintEqualToAnchor:brand.bottomAnchor constant:1],
        [subtitle.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:logo.bottomAnchor constant:18],
        [scroll.leadingAnchor constraintEqualToAnchor:side.leadingAnchor constant:8],
        [scroll.trailingAnchor constraintEqualToAnchor:side.trailingAnchor constant:-8],
        [scroll.bottomAnchor constraintEqualToAnchor:side.bottomAnchor constant:-10],
    ]];

    NSViewController *contentVC = [[NSViewController alloc] init];
    _contentHost = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 760)];
    contentVC.view = _contentHost;

    NSSplitViewItem *sideItem = [NSSplitViewItem sidebarWithViewController:sideVC];
    sideItem.minimumThickness = 230;
    sideItem.maximumThickness = 260;
    sideItem.holdingPriority = NSLayoutPriorityDefaultHigh;
    NSSplitViewItem *contentItem = [NSSplitViewItem splitViewItemWithViewController:contentVC];
    contentItem.minimumThickness = 720;
    contentItem.holdingPriority = NSLayoutPriorityDefaultLow;
    [self addSplitViewItem:sideItem];
    [self addSplitViewItem:contentItem];
    self.splitView.autosaveName = nil;
    [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView == _sidebar) return (NSInteger)_nav.count;
    if (tableView == _productTable) return (NSInteger)_productRows.count;
    if (tableView == _recipeTable) return (NSInteger)_recipeRows.count;
    if (tableView == _diaryTable) return (NSInteger)_diaryRows.count;
    return 0;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    (void)tableColumn;
    NSString *ident = tableView == _sidebar ? @"nav" : (tableView == _diaryTable ? @"meal" : @"row");
    NSTableCellView *cell = [tableView makeViewWithIdentifier:ident owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] init];
        cell.identifier = ident;
        NSTextField *text = HATextLabel(@"", 13, NSFontWeightRegular);
        text.translatesAutoresizingMaskIntoConstraints = NO;
        text.maximumNumberOfLines = 1;
        text.lineBreakMode = NSLineBreakByTruncatingTail;
        cell.textField = text;
        [cell addSubview:text];
        NSImageView *image = [[NSImageView alloc] init];
        image.translatesAutoresizingMaskIntoConstraints = NO;
        cell.imageView = image;
        [cell addSubview:image];
        [NSLayoutConstraint activateConstraints:@[
            [image.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:8],
            [image.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
            [image.widthAnchor constraintEqualToConstant:22],
            [image.heightAnchor constraintEqualToConstant:22],
            [text.leadingAnchor constraintEqualToAnchor:image.trailingAnchor constant:10],
            [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-8],
            [text.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        ]];
    }
    if (tableView == _sidebar) {
        NSDictionary *item = _nav[(NSUInteger)row];
        cell.textField.stringValue = item[@"title"];
        cell.textField.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        cell.imageView.image = HABadgeIcon(item[@"symbol"], item[@"tint"]);
    } else if (tableView == _productTable) {
        NSDictionary *item = _productRows[(NSUInteger)row];
        cell.imageView.image = HABadgeIcon(@"leaf.fill", NSColor.systemGreenColor);
        cell.textField.stringValue = [NSString stringWithFormat:@"%@    %.0f ккал / 100 г", item[@"name"], [item[@"calories"] doubleValue]];
    } else if (tableView == _recipeTable) {
        NSDictionary *item = _recipeRows[(NSUInteger)row];
        cell.imageView.image = HABadgeIcon(@"fork.knife", NSColor.systemRedColor);
        cell.textField.stringValue = item[@"name"] ?: @"";
    } else if (tableView == _diaryTable) {
        NSDictionary *item = _diaryRows[(NSUInteger)row];
        cell.imageView.image = HABadgeIcon(HAMealSymbol(item[@"meal_type"]), HAMealTint(item[@"meal_type"]));
        cell.textField.stringValue = [NSString stringWithFormat:@"%@  ·  %@  ·  %.0f г  ·  %.0f ккал",
                                      HAMealTitle(item[@"meal_type"]), item[@"name"],
                                      [item[@"amount"] doubleValue], [item[@"calories"] doubleValue]];
    }
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    NSTableView *table = notification.object;
    if (table == _sidebar && table.selectedRow >= 0) {
        [self showPage:_nav[(NSUInteger)table.selectedRow][@"id"]];
    } else if (table == _recipeTable && table.selectedRow >= 0) {
        NSDictionary *recipe = _recipeRows[(NSUInteger)table.selectedRow];
        _recipeDetails.string = HARecipeCardText(recipe);
    }
}

- (void)showPage:(NSString *)pageId {
    _pageId = pageId;
    for (NSView *sub in _contentHost.subviews.copy) {
        [sub removeFromSuperview];
    }
    NSView *page = [self viewForPage:pageId];
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [_contentHost addSubview:page];
    [NSLayoutConstraint activateConstraints:@[
        [page.topAnchor constraintEqualToAnchor:_contentHost.topAnchor constant:24],
        [page.leadingAnchor constraintEqualToAnchor:_contentHost.leadingAnchor constant:28],
        [page.trailingAnchor constraintEqualToAnchor:_contentHost.trailingAnchor constant:-28],
        [page.bottomAnchor constraintEqualToAnchor:_contentHost.bottomAnchor constant:-22],
    ]];
}

- (NSView *)viewForPage:(NSString *)pageId {
    if ([pageId isEqualToString:@"onboarding"]) return [self onboardingPage];
    if ([pageId isEqualToString:@"dashboard"]) return [self dashboardPage];
    if ([pageId isEqualToString:@"profile"]) return [self profilePage];
    if ([pageId isEqualToString:@"calculator"]) return [self calculatorPage];
    if ([pageId isEqualToString:@"diary"]) return [self diaryPage];
    if ([pageId isEqualToString:@"planner"]) return [self plannerPage];
    if ([pageId isEqualToString:@"recipes"]) return [self recipesPage];
    if ([pageId isEqualToString:@"products"]) return [self productsPage];
    if ([pageId isEqualToString:@"photo"]) return [self photoPage];
    if ([pageId isEqualToString:@"chat"]) return [self chatPage];
    if ([pageId isEqualToString:@"analytics"]) return [self analyticsPage];
    if ([pageId isEqualToString:@"achievements"]) return [self achievementsPage];
    if ([pageId isEqualToString:@"notifications"]) return [self notificationsPage];
    if ([pageId isEqualToString:@"diets"]) return [self dietsPage];
    return [self servicesPage];
}

- (NSView *)wrap:(NSView *)inner {
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    HAFlippedView *doc = [[HAFlippedView alloc] init];
    doc.translatesAutoresizingMaskIntoConstraints = NO;
    [doc addSubview:inner];
    scroll.documentView = doc;
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:doc.topAnchor],
        [inner.leadingAnchor constraintEqualToAnchor:doc.leadingAnchor],
        [inner.trailingAnchor constraintEqualToAnchor:doc.trailingAnchor],
        [inner.bottomAnchor constraintEqualToAnchor:doc.bottomAnchor],
        [doc.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
    ]];
    return scroll;
}

- (NSStackView *)column:(NSArray<NSView *> *)views {
    return HAColumnStack(views);
}

- (NSScrollView *)listScroll:(NSTableView *)table height:(CGFloat)height {
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = table;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll.heightAnchor constraintGreaterThanOrEqualToConstant:height].active = YES;
    return scroll;
}

- (void)styleField:(NSView *)field width:(CGFloat)width {
    field.translatesAutoresizingMaskIntoConstraints = NO;
    if ([field isKindOfClass:NSControl.class]) {
        [(NSControl *)field setFont:[NSFont systemFontOfSize:13]];
    }
    [field.widthAnchor constraintEqualToConstant:width].active = YES;
}

- (NSView *)dashboardPage {
    NSDictionary *user = HALoadUser();
    NSString *name = user[@"name"] ?: @"друг";
    double eaten = 0, protein = 0, fat = 0, carbs = 0;
    NSArray *meals = HAMealsOnDay(HATodayString());
    for (NSDictionary *meal in meals) {
        eaten += [meal[@"calories"] doubleValue];
        protein += [meal[@"protein"] doubleValue];
        fat += [meal[@"fat"] doubleValue];
        carbs += [meal[@"carbs"] doubleValue];
    }
    const double target = [user[@"target_calories"] doubleValue];
    ha::Macros goal = {};
    try {
        goal = ha::calculateMacros(target > 0 ? target : 2000);
    } catch (...) {
    }
    const int water = HASyncWater();
    NSStackView *metrics = [NSStackView stackViewWithViews:@[
        HAMetricCard(@"Цель", [NSString stringWithFormat:@"%.0f", target], @"ккал в день", HAAccentColor()),
        HAMetricCard(@"Съедено", [NSString stringWithFormat:@"%.0f", eaten], @"ккал сегодня", NSColor.systemBlueColor),
        HAMetricCard(@"Осталось", [NSString stringWithFormat:@"%.0f", MAX(0, target - eaten)], @"ккал до нормы", NSColor.systemOrangeColor),
        HAMetricCard(@"Вода", [NSString stringWithFormat:@"%d / 8", water], @"стаканов", NSColor.systemTealColor),
    ]];
    metrics.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    metrics.distribution = NSStackViewDistributionFillEqually;
    metrics.spacing = 12;

    NSStackView *macros = [NSStackView stackViewWithViews:@[
        HAProgressRow(@"Белки", protein, goal.protein, NSColor.systemRedColor),
        HAProgressRow(@"Жиры", fat, goal.fat, NSColor.systemOrangeColor),
        HAProgressRow(@"Углеводы", carbs, goal.carbs, NSColor.systemBlueColor),
    ]];
    macros.orientation = NSUserInterfaceLayoutOrientationVertical;
    macros.spacing = 12;
    macros.alignment = NSLayoutAttributeLeading;
    for (NSView *row in macros.arrangedSubviews) {
        HAPinWidth(row, macros);
    }

    NSStackView *actions = [NSStackView stackViewWithViews:@[
        HAPrimaryButton(@"+ стакан воды", self, @selector(addWater:)),
        HASecondaryButton(@"Открыть дневник", self, @selector(openDiary:)),
    ]];
    actions.spacing = 10;

    return [self wrap:[self column:@[
        HAPageHeader([NSString stringWithFormat:@"Здравствуйте, %@", name],
                     @"Сводка дня по вашей норме, дневнику и воде.",
                     @"square.grid.2x2.fill", HAAccentColor()),
        metrics,
        HAInsetCard(macros),
        actions,
    ]]];
}

- (void)addWater:(id)sender {
    (void)sender;
    HASetWater(HASyncWater() + 1);
    HARefreshAchievements();
    [self showPage:@"dashboard"];
}

- (void)openDiary:(id)sender {
    (void)sender;
    [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:3] byExtendingSelection:NO];
}

- (NSPopUpButton *)popup:(NSArray<NSArray<NSString *> *> *)items selected:(NSString *)selected {
    NSPopUpButton *popup = [[NSPopUpButton alloc] init];
    for (NSArray<NSString *> *item in items) {
        [popup addItemWithTitle:item[1]];
        popup.lastItem.representedObject = item[0];
        if ([item[0] isEqualToString:selected]) {
            [popup selectItem:popup.lastItem];
        }
    }
    [self styleField:popup width:260];
    return popup;
}

- (NSView *)profilePage {
    NSDictionary *user = HALoadUser();
    _profileName = [[NSTextField alloc] init];
    _profileName.stringValue = user[@"name"] ?: @"";
    _profileAge = [[NSTextField alloc] init];
    _profileAge.stringValue = [NSString stringWithFormat:@"%@", user[@"age"] ?: @30];
    _profileHeight = [[NSTextField alloc] init];
    _profileHeight.stringValue = [NSString stringWithFormat:@"%@", user[@"height"] ?: @170];
    _profileWeight = [[NSTextField alloc] init];
    _profileWeight.stringValue = [NSString stringWithFormat:@"%@", user[@"weight"] ?: @70];
    _profileGender = [self popup:@[ @[ @"male", @"Мужской" ], @[ @"female", @"Женский" ] ] selected:user[@"gender"] ?: @"male"];
    _profileActivity = [self popup:@[
        @[ @"sedentary", @"Сидячий" ], @[ @"light", @"Лёгкая" ], @[ @"moderate", @"Умеренная" ],
        @[ @"active", @"Высокая" ], @[ @"very_active", @"Очень высокая" ]
    ] selected:user[@"activity_level"] ?: @"moderate"];
    _profileGoal = [self popup:@[
        @[ @"lose", @"Похудение" ], @[ @"maintain", @"Поддержание" ],
        @[ @"gain", @"Набор массы" ], @[ @"healthy", @"Здоровое питание" ]
    ] selected:user[@"goal"] ?: @"maintain"];
    _profileStatus = HACaption(user.count ? [NSString stringWithFormat:@"Норма сейчас: %.0f ккал", [user[@"target_calories"] doubleValue]]
                                          : @"Заполните профиль, чтобы рассчитать норму.");
    for (NSTextField *field in @[ _profileName, _profileAge, _profileHeight, _profileWeight ]) {
        [self styleField:field width:260];
    }
    NSStackView *form = [self column:@[
        HAFormRow(@"Имя", _profileName),
        HAFormRow(@"Пол", _profileGender),
        HAFormRow(@"Возраст", _profileAge),
        HAFormRow(@"Рост, см", _profileHeight),
        HAFormRow(@"Вес, кг", _profileWeight),
        HAFormRow(@"Активность", _profileActivity),
        HAFormRow(@"Цель", _profileGoal),
        HAPrimaryButton(@"Сохранить профиль", self, @selector(saveProfile:)),
        _profileStatus,
    ]];
    BOOL onboarding = [_pageId isEqualToString:@"onboarding"];
    return [self wrap:[self column:@[
        HAPageHeader(onboarding ? @"Добро пожаловать" : @"Профиль",
                     onboarding ? @"Заполните данные, чтобы рассчитать норму калорий и открыть приложение."
                                : @"Данные профиля используются для нормы калорий.",
                     onboarding ? @"hand.wave.fill" : @"person.crop.circle.fill",
                     NSColor.systemIndigoColor),
        HAInsetCard(form),
    ]]];
}

- (void)saveProfile:(id)sender {
    (void)sender;
    NSError *error = nil;
    try {
        NSDictionary *payload = @{
            @"name" : _profileName.stringValue.length ? _profileName.stringValue : @"Пользователь",
            @"gender" : _profileGender.selectedItem.representedObject ?: @"male",
            @"age" : @(_profileAge.stringValue.intValue),
            @"height" : @(ha::parseDecimal(_profileHeight.stringValue.UTF8String)),
            @"weight" : @(ha::parseDecimal(_profileWeight.stringValue.UTF8String)),
            @"activity_level" : _profileActivity.selectedItem.representedObject ?: @"moderate",
            @"goal" : _profileGoal.selectedItem.representedObject ?: @"maintain",
            @"diet_type" : HALoadUser()[@"diet_type"] ?: @"",
        };
        if (!HASaveUser(payload, &error)) {
            _profileStatus.stringValue = error.localizedDescription ?: @"Не удалось сохранить";
            return;
        }
        NSDictionary *user = HALoadUser();
        HARecordWeight([user[@"weight"] doubleValue]);
        _profileStatus.stringValue = [NSString stringWithFormat:@"Сохранено. Норма: %.0f ккал", [user[@"target_calories"] doubleValue]];
        if ([_pageId isEqualToString:@"onboarding"]) {
            [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
            [self showPage:@"dashboard"];
        }
    } catch (const std::exception &ex) {
        _profileStatus.stringValue = [NSString stringWithUTF8String:ex.what()];
    }
}

- (NSView *)onboardingPage {
    return [self profilePage];
}

- (NSView *)calculatorPage {
    NSDictionary *user = HALoadUser();
    _calcGender = [self popup:@[ @[ @"male", @"Мужской" ], @[ @"female", @"Женский" ] ] selected:user[@"gender"] ?: @"male"];
    _calcAge = [[NSTextField alloc] init];
    _calcAge.stringValue = [NSString stringWithFormat:@"%@", user[@"age"] ?: @30];
    _calcHeight = [[NSTextField alloc] init];
    _calcHeight.stringValue = [NSString stringWithFormat:@"%@", user[@"height"] ?: @178];
    _calcWeight = [[NSTextField alloc] init];
    _calcWeight.stringValue = [NSString stringWithFormat:@"%@", user[@"weight"] ?: @85];
    _calcActivity = [self popup:@[
        @[ @"sedentary", @"Сидячий" ], @[ @"light", @"Лёгкая" ], @[ @"moderate", @"Умеренная" ],
        @[ @"active", @"Высокая" ], @[ @"very_active", @"Очень высокая" ]
    ] selected:user[@"activity_level"] ?: @"moderate"];
    _calcGoal = [self popup:@[
        @[ @"lose", @"Похудение" ], @[ @"maintain", @"Поддержание" ],
        @[ @"gain", @"Набор массы" ], @[ @"healthy", @"Здоровое питание" ]
    ] selected:user[@"goal"] ?: @"lose"];
    _calcResult = HATextLabel(@"Нажмите «Рассчитать».", 14, NSFontWeightRegular);
    for (NSTextField *field in @[ _calcAge, _calcHeight, _calcWeight ]) {
        [self styleField:field width:260];
    }
    NSStackView *form = [self column:@[
        HAFormRow(@"Пол", _calcGender),
        HAFormRow(@"Возраст", _calcAge),
        HAFormRow(@"Рост, см", _calcHeight),
        HAFormRow(@"Вес, кг", _calcWeight),
        HAFormRow(@"Активность", _calcActivity),
        HAFormRow(@"Цель", _calcGoal),
        HAPrimaryButton(@"Рассчитать", self, @selector(runCalculator:)),
        _calcResult,
        HACaption(@"BMR — базовый обмен: сколько калорий тело тратит за сутки в полном покое."),
        HACaption(@"TDEE — суточный расход: BMR, умноженный на коэффициент вашей активности."),
        HACaption(@"Норма — итоговые калории под цель: похудение −15%, набор массы +15%, поддержание без изменений."),
        HACaption(@"БЖУ — белки, жиры и углеводы. Их граммы считаются от итоговой нормы калорий."),
        HACaption(@"Коэффициенты активности: сидячий 1,2 · лёгкая 1,375 · умеренная 1,55 · высокая 1,725 · очень высокая 1,9."),
    ]];
    return [self wrap:[self column:@[
        HAPageHeader(@"Калькулятор калорий",
                     @"Сначала считаем базовый обмен и суточный расход, затем норму под вашу цель.",
                     @"function", NSColor.systemOrangeColor),
        HAInsetCard(form),
    ]]];
}

- (void)runCalculator:(id)sender {
    (void)sender;
    try {
        const double height = ha::parseDecimal(_calcHeight.stringValue.UTF8String);
        const double weight = ha::parseDecimal(_calcWeight.stringValue.UTF8String);
        const int age = _calcAge.intValue;
        ha::validateAnthropometrics(age, height, weight);
        NSString *gender = _calcGender.selectedItem.representedObject;
        NSString *activity = _calcActivity.selectedItem.representedObject;
        NSString *goal = _calcGoal.selectedItem.representedObject;
        const double bmr = ha::calculateBMR(gender.UTF8String, age, height, weight);
        const double tdee = ha::calculateTDEE(bmr, activity.UTF8String);
        const double target = ha::calculateTargetCalories(tdee, goal.UTF8String);
        const ha::Macros macros = ha::calculateMacros(target);
        _calcResult.stringValue = [NSString stringWithFormat:
                                   @"Базовый обмен (BMR): %.0f ккал\n"
                                   @"Это энергия, которую тело тратит за сутки в покое.\n\n"
                                   @"Суточный расход (TDEE): %.0f ккал\n"
                                   @"Это базовый обмен с учётом вашей активности.\n\n"
                                   @"Норма под цель «%@»: %.0f ккал\n\n"
                                   @"Белки %.1f г · Жиры %.1f г · Углеводы %.1f г\n"
                                   @"БЖУ — белки, жиры и углеводы от этой нормы.",
                                   bmr, tdee, HAGoalTitle(goal), target, macros.protein, macros.fat, macros.carbs];
    } catch (const std::exception &ex) {
        _calcResult.stringValue = [NSString stringWithUTF8String:ex.what()];
    }
}

- (NSString *)diaryDayString {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    return [fmt stringFromDate:_diaryDay];
}

- (NSView *)diaryPage {
    _diaryRows = HAMealsOnDay([self diaryDayString]);
    _diaryTitle = HATextLabel([self diaryDayString], 13, NSFontWeightMedium);
    _diaryTable = [[NSTableView alloc] init];
    _diaryTable.headerView = nil;
    _diaryTable.rowHeight = 36;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"meal"];
    col.width = 680;
    [_diaryTable addTableColumn:col];
    _diaryTable.dataSource = self;
    _diaryTable.delegate = self;
    _diaryTable.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    NSScrollView *scroll = [self listScroll:_diaryTable height:360];
    NSStackView *buttons = [NSStackView stackViewWithViews:@[
        HASecondaryButton(@"Предыдущий день", self, @selector(prevDay:)),
        HASecondaryButton(@"Следующий день", self, @selector(nextDay:)),
        HAPrimaryButton(@"Добавить еду", self, @selector(addMeal:)),
        HASecondaryButton(@"Удалить выбранное", self, @selector(deleteMeal:)),
    ]];
    buttons.spacing = 8;
    return [self wrap:[self column:@[
        HAPageHeader(@"Дневник питания", @"Записи выбранного дня и быстрый переход по датам.", @"book.fill", NSColor.systemBlueColor),
        _diaryTitle,
        buttons,
        scroll,
    ]]];
}

- (void)prevDay:(id)sender {
    (void)sender;
    _diaryDay = [_diaryDay dateByAddingTimeInterval:-24 * 60 * 60];
    [self showPage:@"diary"];
}

- (void)nextDay:(id)sender {
    (void)sender;
    if ([[self diaryDayString] isEqualToString:HATodayString()]) {
        return;
    }
    _diaryDay = [_diaryDay dateByAddingTimeInterval:24 * 60 * 60];
    [self showPage:@"diary"];
}

- (void)addMeal:(id)sender {
    (void)sender;
    NSArray *products = HAProducts(@"");
    if (products.count == 0) {
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Добавить приём пищи";
    alert.informativeText = @"Продукт считается на 100 г, порция пересчитывается по весу.";
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 120)];
    NSPopUpButton *type = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 88, 320, 26)];
    [type addItemsWithTitles:@[ @"Завтрак", @"Обед", @"Ужин", @"Перекус" ]];
    NSPopUpButton *product = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 52, 320, 26)];
    for (NSDictionary *item in products) {
        [product addItemWithTitle:item[@"name"]];
        product.lastItem.representedObject = item;
    }
    NSTextField *grams = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 16, 320, 24)];
    grams.stringValue = @"100";
    grams.placeholderString = @"Граммы";
    [box addSubview:type];
    [box addSubview:product];
    [box addSubview:grams];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"Сохранить"];
    [alert addButtonWithTitle:@"Отмена"];
    if ([alert runModal] != NSAlertFirstButtonReturn) {
        return;
    }
    NSDictionary *chosen = product.selectedItem.representedObject;
    const double amount = MAX(1.0, grams.doubleValue);
    const double factor = amount / 100.0;
    NSArray *types = @[ @"breakfast", @"lunch", @"dinner", @"snack" ];
    NSDictionary *meal = @{
        @"product_id" : chosen[@"id"],
        @"meal_type" : types[(NSUInteger)type.indexOfSelectedItem],
        @"name" : chosen[@"name"],
        @"amount" : @(amount),
        @"calories" : @([chosen[@"calories"] doubleValue] * factor),
        @"protein" : @([chosen[@"protein"] doubleValue] * factor),
        @"fat" : @([chosen[@"fat"] doubleValue] * factor),
        @"carbs" : @([chosen[@"carbs"] doubleValue] * factor),
    };
    NSError *error = nil;
    HAAddMeal(meal, [self diaryDayString], &error);
    [self showPage:@"diary"];
}

- (void)deleteMeal:(id)sender {
    (void)sender;
    if (_diaryTable.selectedRow < 0) {
        return;
    }
    HADeleteMeal([_diaryRows[(NSUInteger)_diaryTable.selectedRow][@"id"] intValue]);
    [self showPage:@"diary"];
}

- (NSArray<NSDictionary *> *)plannerChoicesForMeal:(NSString *)mealType {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *recipe in HARecipesForActiveDiet()) {
        if ([recipe[@"category"] isEqualToString:mealType]) {
            [rows addObject:recipe];
        }
    }
    return rows.count ? rows : HARecipesForActiveDiet();
}

- (NSPopUpButton *)plannerPopupForDay:(NSInteger)day meal:(NSString *)meal selectedId:(int)selectedId {
    NSPopUpButton *popup = [[NSPopUpButton alloc] init];
    [popup addItemWithTitle:@"Не выбрано"];
    popup.lastItem.representedObject = @{};
    NSArray *choices = [self plannerChoicesForMeal:meal];
    for (NSDictionary *recipe in choices) {
        [popup addItemWithTitle:[NSString stringWithFormat:@"%@ · %.0f ккал", recipe[@"name"], [recipe[@"calories"] doubleValue]]];
        popup.lastItem.representedObject = recipe;
        if ([recipe[@"id"] intValue] == selectedId) {
            [popup selectItem:popup.lastItem];
        }
    }
    [popup.widthAnchor constraintGreaterThanOrEqualToConstant:280].active = YES;
    return popup;
}

- (NSString *)plannerShoppingText:(NSString *)weekStart {
    NSMutableString *text = [NSMutableString stringWithString:@"Список покупок по сохранённому плану:\n"];
    NSArray *shop = HAShoppingList(weekStart);
    if (shop.count == 0) {
        [text appendString:@"Пока пусто. Выберите блюда и нажмите «Сохранить план»."];
        return text;
    }
    for (NSDictionary *row in shop) {
        [text appendFormat:@"• %@ — %.0f г\n", row[@"product"], [row[@"amount"] doubleValue]];
    }
    return text;
}

- (NSView *)plannerPage {
    NSString *week = HAWeekStartForDate(_plannerWeek);
    NSArray *days = @[ @"Понедельник", @"Вторник", @"Среда", @"Четверг", @"Пятница", @"Суббота", @"Воскресенье" ];
    NSArray *meals = @[ @"breakfast", @"lunch", @"dinner", @"snack" ];
    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
    for (NSDictionary *item in HALoadWeekPlan(week)) {
        NSString *key = [NSString stringWithFormat:@"%d-%@", [item[@"day_of_week"] intValue], item[@"meal_type"]];
        saved[key] = item;
    }
    _plannerPopups = [NSMutableDictionary dictionary];
    NSMutableArray *views = [NSMutableArray array];
    NSDictionary *diet = HAActiveDietSummary();
    [views addObject:HAPageHeader(@"Планировщик на неделю",
                                  @"Блюда выбираете вы. Автозаполнение только предлагает варианты по вашей диете, их можно поменять.",
                                  @"calendar", NSColor.systemPurpleColor)];
    [views addObject:HACaption([NSString stringWithFormat:@"Неделя с %@. Сейчас открыты рецепты для «%@».", week, diet[@"title"]])];
    NSStackView *buttons = [NSStackView stackViewWithViews:@[
        HASecondaryButton(@"Предыдущая неделя", self, @selector(prevWeek:)),
        HASecondaryButton(@"Следующая неделя", self, @selector(nextWeek:)),
        HASecondaryButton(@"Автозаполнение", self, @selector(buildWeek:)),
        HAPrimaryButton(@"Сохранить план", self, @selector(savePlanner:)),
    ]];
    buttons.spacing = 8;
    [views addObject:buttons];
    for (NSInteger day = 0; day < 7; ++day) {
        NSMutableArray *dayViews = [NSMutableArray arrayWithObject:HATextLabel(days[(NSUInteger)day], 16, NSFontWeightSemibold)];
        for (NSString *meal in meals) {
            NSString *key = [NSString stringWithFormat:@"%ld-%@", (long)day, meal];
            int selectedId = [saved[key][@"recipe_id"] intValue];
            NSPopUpButton *popup = [self plannerPopupForDay:day meal:meal selectedId:selectedId];
            _plannerPopups[key] = popup;
            [dayViews addObject:HAFormRow(HAMealTitle(meal), popup)];
        }
        [views addObject:HAInsetCard([self column:dayViews])];
    }
    _plannerShopping = [[NSTextView alloc] init];
    _plannerShopping.editable = NO;
    _plannerShopping.font = [NSFont systemFontOfSize:13];
    _plannerShopping.string = [self plannerShoppingText:week];
    _plannerShopping.textContainerInset = NSMakeSize(10, 10);
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _plannerShopping;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    [scroll.heightAnchor constraintGreaterThanOrEqualToConstant:160].active = YES;
    [views addObject:scroll];
    return [self wrap:[self column:views]];
}

- (void)prevWeek:(id)sender {
    (void)sender;
    _plannerWeek = [_plannerWeek dateByAddingTimeInterval:-7 * 24 * 60 * 60];
    [self showPage:@"planner"];
}

- (void)nextWeek:(id)sender {
    (void)sender;
    _plannerWeek = [_plannerWeek dateByAddingTimeInterval:7 * 24 * 60 * 60];
    [self showPage:@"planner"];
}

- (void)buildWeek:(id)sender {
    (void)sender;
    NSArray *meals = @[ @"breakfast", @"lunch", @"dinner", @"snack" ];
    for (NSInteger day = 0; day < 7; ++day) {
        for (NSString *meal in meals) {
            NSString *key = [NSString stringWithFormat:@"%ld-%@", (long)day, meal];
            NSPopUpButton *popup = _plannerPopups[key];
            NSArray *choices = [self plannerChoicesForMeal:meal];
            if (choices.count == 0 || popup.numberOfItems < 2) {
                continue;
            }
            NSDictionary *recipe = choices[(NSUInteger)day % choices.count];
            for (NSMenuItem *item in popup.itemArray) {
                NSDictionary *value = item.representedObject;
                if ([value[@"id"] intValue] == [recipe[@"id"] intValue]) {
                    [popup selectItem:item];
                    break;
                }
            }
        }
    }
}

- (void)savePlanner:(id)sender {
    (void)sender;
    NSMutableArray *items = [NSMutableArray array];
    NSArray *meals = @[ @"breakfast", @"lunch", @"dinner", @"snack" ];
    for (NSInteger day = 0; day < 7; ++day) {
        for (NSString *meal in meals) {
            NSString *key = [NSString stringWithFormat:@"%ld-%@", (long)day, meal];
            NSDictionary *recipe = _plannerPopups[key].selectedItem.representedObject;
            if ([recipe[@"id"] intValue] <= 0) {
                continue;
            }
            [items addObject:@{
                @"day_of_week" : @(day),
                @"meal_type" : meal,
                @"recipe_id" : recipe[@"id"],
                @"custom_meal" : recipe[@"name"] ?: @"",
                @"calories" : recipe[@"calories"] ?: @0,
            }];
        }
    }
    HAReplaceWeekPlan(HAWeekStartForDate(_plannerWeek), items, nil);
    [self showPage:@"planner"];
}

- (NSView *)recipesPage {
    _recipeSearch = [[NSSearchField alloc] init];
    _recipeSearch.delegate = self;
    _recipeSearch.target = self;
    _recipeSearch.action = @selector(searchChanged:);
    _recipeSearch.placeholderString = @"Поиск рецепта";
    [self styleField:_recipeSearch width:320];
    _recipeRows = _recipeShowAll ? HARecipes(_recipeSearch.stringValue) : HARecipesForActiveDiet();
    _recipeTable = [[NSTableView alloc] init];
    _recipeTable.headerView = nil;
    _recipeTable.rowHeight = 36;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"recipe"];
    col.width = 320;
    [_recipeTable addTableColumn:col];
    _recipeTable.dataSource = self;
    _recipeTable.delegate = self;
    _recipeTable.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    NSScrollView *left = [self listScroll:_recipeTable height:460];
    _recipeDetails = [[NSTextView alloc] init];
    _recipeDetails.editable = NO;
    _recipeDetails.font = [NSFont systemFontOfSize:13];
    _recipeDetails.textContainerInset = NSMakeSize(10, 10);
    NSScrollView *right = [[NSScrollView alloc] init];
    right.documentView = _recipeDetails;
    right.hasVerticalScroller = YES;
    right.borderType = NSBezelBorder;
    right.translatesAutoresizingMaskIntoConstraints = NO;
    [right.heightAnchor constraintGreaterThanOrEqualToConstant:460].active = YES;
    NSView *split = [[NSView alloc] init];
    split.translatesAutoresizingMaskIntoConstraints = NO;
    [split addSubview:left];
    [split addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [left.leadingAnchor constraintEqualToAnchor:split.leadingAnchor],
        [left.topAnchor constraintEqualToAnchor:split.topAnchor],
        [left.bottomAnchor constraintEqualToAnchor:split.bottomAnchor],
        [left.widthAnchor constraintEqualToAnchor:split.widthAnchor multiplier:0.42],
        [right.leadingAnchor constraintEqualToAnchor:left.trailingAnchor constant:12],
        [right.trailingAnchor constraintEqualToAnchor:split.trailingAnchor],
        [right.topAnchor constraintEqualToAnchor:split.topAnchor],
        [right.bottomAnchor constraintEqualToAnchor:split.bottomAnchor],
        [split.heightAnchor constraintGreaterThanOrEqualToConstant:460],
    ]];
    NSStackView *actions = [NSStackView stackViewWithViews:@[
        HASecondaryButton(@"Рецепты моей диеты", self, @selector(showDietRecipes:)),
        HASecondaryButton(@"Все рецепты", self, @selector(showAllRecipes:)),
        HASecondaryButton(@"Рекомендации", self, @selector(showRecommended:)),
        HAPrimaryButton(@"Сгенерировать рецепт", self, @selector(generateRecipe:)),
    ]];
    actions.spacing = 8;
    NSDictionary *diet = HAActiveDietSummary();
    return [self wrap:[self column:@[
        HAPageHeader(@"Рецепты",
                     [NSString stringWithFormat:@"Сейчас показаны блюда для «%@». В карточке есть продукты, граммы и шаги приготовления.", diet[@"title"]],
                     @"fork.knife", NSColor.systemRedColor),
        _recipeSearch,
        actions,
        split,
    ]]];
}

- (void)showDietRecipes:(id)sender {
    (void)sender;
    _recipeShowAll = NO;
    _recipeRows = HARecipesForActiveDiet();
    [_recipeTable reloadData];
    if (_recipeRows.count > 0) {
        [_recipeTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    }
}

- (void)showAllRecipes:(id)sender {
    (void)sender;
    _recipeShowAll = YES;
    _recipeRows = HARecipes(@"");
    [_recipeTable reloadData];
}

- (void)showRecommended:(id)sender {
    (void)sender;
    _recipeShowAll = NO;
    _recipeRows = HARecommendRecipes();
    [_recipeTable reloadData];
    if (_recipeRows.count > 0) {
        [_recipeTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    }
}

- (void)generateRecipe:(id)sender {
    (void)sender;
    NSDictionary *recipe = HAGenerateRecipe(@"lunch");
    if (recipe.count == 0) {
        return;
    }
    HASaveGeneratedRecipe(recipe, nil);
    _recipeRows = HARecipes(@"");
    [_recipeTable reloadData];
    _recipeDetails.string = HARecipeCardText(HARecipes(recipe[@"name"]).firstObject ?: recipe);
}

- (NSView *)productsPage {
    _productSearch = [[NSSearchField alloc] init];
    _productSearch.delegate = self;
    _productSearch.target = self;
    _productSearch.action = @selector(searchChanged:);
    _productSearch.placeholderString = @"Поиск продукта";
    [self styleField:_productSearch width:320];
    _productRows = HAProducts(@"");
    _productTable = [[NSTableView alloc] init];
    _productTable.headerView = nil;
    _productTable.rowHeight = 36;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"product"];
    col.width = 700;
    [_productTable addTableColumn:col];
    _productTable.dataSource = self;
    _productTable.delegate = self;
    _productTable.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    NSScrollView *scroll = [self listScroll:_productTable height:480];
    return [self wrap:[self column:@[
        HAPageHeader(@"Продукты",
                     [NSString stringWithFormat:@"Справочник калорийности на 100 грамм. Сейчас в базе %lu продуктов.", (unsigned long)HAProducts(@"").count],
                     @"leaf.fill", NSColor.systemGreenColor),
        _productSearch,
        scroll,
    ]]];
}

- (void)applySearch {
    if ([_pageId isEqualToString:@"products"] && _productSearch) {
        _productRows = HAProducts(_productSearch.stringValue);
        [_productTable reloadData];
    } else if ([_pageId isEqualToString:@"recipes"] && _recipeSearch) {
        NSString *query = _recipeSearch.stringValue.lowercaseString ?: @"";
        NSMutableArray *filtered = [NSMutableArray array];
        for (NSDictionary *recipe in (_recipeShowAll ? HARecipes(@"") : HARecipesForActiveDiet())) {
            if (query.length == 0 || [[recipe[@"name"] lowercaseString] containsString:query]) {
                [filtered addObject:recipe];
            }
        }
        _recipeRows = filtered;
        [_recipeTable reloadData];
    }
}

- (void)searchChanged:(id)sender {
    (void)sender;
    [self applySearch];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    if (notification.object == _chatInput) {
        return;
    }
    [self applySearch];
}

- (NSView *)photoPage {
    NSMutableArray *views = [NSMutableArray arrayWithObjects:
                             HAPageHeader(@"Фото еды",
                                          @"Распознавание идёт через Vision на процессоре M. Если на снимке нет еды, приложение так и скажет.",
                                          @"camera.fill", NSColor.systemPinkColor),
                             HAPrimaryButton(@"Выбрать фото", self, @selector(choosePhoto:)),
                             nil];
    if (_photoPath.length) {
        NSImageView *image = [[NSImageView alloc] init];
        image.image = [[NSImage alloc] initWithContentsOfFile:_photoPath];
        image.imageScaling = NSImageScaleProportionallyUpOrDown;
        image.wantsLayer = YES;
        image.layer.cornerRadius = 14;
        image.layer.masksToBounds = YES;
        [image.widthAnchor constraintEqualToConstant:320].active = YES;
        [image.heightAnchor constraintEqualToConstant:220].active = YES;
        [views addObject:HAInsetCard(image)];
        [views addObject:HAPrimaryButton(@"Проанализировать", self, @selector(analyzePhoto:))];
    }
    if (_photoResult) {
        BOOL noFood = [_photoResult[@"no_food"] boolValue];
        NSString *text = noFood
            ? @"Еды на фото нет\nНа этом снимке модель не нашла еду. Можно выбрать другое фото или нажать «Неверно», если еда всё же есть."
            : [NSString stringWithFormat:@"%@\n%.0f ккал · %.0f г\nУверенность: %.0f%%\n%@",
                                         _photoResult[@"name"], [_photoResult[@"calories"] doubleValue],
                                         [_photoResult[@"grams"] doubleValue],
                                         [_photoResult[@"confidence"] doubleValue] * 100.0,
                                         _photoResult[@"note"] ?: @""];
        [views addObject:HAInsetCard(HATextLabel(text, 14, NSFontWeightRegular))];
        [views addObject:HASecondaryButton(@"Неверно", self, @selector(correctPhoto:))];
        if (!noFood) {
            [views addObject:HAPrimaryButton(@"Добавить в дневник", self, @selector(addPhotoMeal:))];
        }
    }
    return [self wrap:[self column:views]];
}

- (void)choosePhoto:(id)sender {
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[ @"jpg", @"jpeg", @"png", @"heic" ];
    panel.canChooseFiles = YES;
    if ([panel runModal] == NSModalResponseOK) {
        _photoPath = panel.URL.path;
        _photoResult = nil;
        [self showPage:@"photo"];
    }
}

- (void)analyzePhoto:(id)sender {
    (void)sender;
    NSError *error = nil;
    _photoResult = HAClassifyFoodPhoto(_photoPath, &error);
    if (!_photoResult) {
        _photoResult = @{@"name" : @"Не удалось распознать", @"calories" : @0, @"grams" : @0, @"confidence" : @0,
                         @"note" : error.localizedDescription ?: @""};
    }
    [self showPage:@"photo"];
}

- (void)correctPhoto:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Исправить распознавание";
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 70)];
    NSPopUpButton *product = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 36, 300, 26)];
    for (NSDictionary *item in HAProducts(@"")) {
        [product addItemWithTitle:item[@"name"]];
        product.lastItem.representedObject = item;
    }
    NSTextField *grams = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 6, 300, 24)];
    grams.stringValue = @"100";
    [box addSubview:product];
    [box addSubview:grams];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"Сохранить"];
    [alert addButtonWithTitle:@"Отмена"];
    if ([alert runModal] != NSAlertFirstButtonReturn) {
        return;
    }
    NSDictionary *chosen = product.selectedItem.representedObject;
    const double amount = MAX(1.0, grams.doubleValue);
    const double factor = amount / 100.0;
    NSDictionary *row = @{
        @"image_path" : _photoPath ?: @"",
        @"predicted_name" : _photoResult[@"name"] ?: @"",
        @"correct_name" : chosen[@"name"],
        @"product_id" : chosen[@"id"],
        @"grams" : @(amount),
        @"calories" : @([chosen[@"calories"] doubleValue] * factor),
        @"protein" : @([chosen[@"protein"] doubleValue] * factor),
        @"fat" : @([chosen[@"fat"] doubleValue] * factor),
        @"carbs" : @([chosen[@"carbs"] doubleValue] * factor),
        @"feature_print" : _photoResult[@"feature_print"] ?: [NSData data],
    };
    HASavePhotoCorrection(row, nil);
    _photoResult = @{
        @"source" : @"feedback",
        @"name" : chosen[@"name"],
        @"grams" : @(amount),
        @"calories" : row[@"calories"],
        @"protein" : row[@"protein"],
        @"fat" : row[@"fat"],
        @"carbs" : row[@"carbs"],
        @"confidence" : @1,
        @"feature_print" : row[@"feature_print"],
        @"note" : @"Исправление сохранено. Похожее фото в следующий раз возьмёт этот ответ.",
    };
    [self showPage:@"photo"];
}

- (void)addPhotoMeal:(id)sender {
    (void)sender;
    if (!_photoResult || [_photoResult[@"no_food"] boolValue]) {
        return;
    }
    HAAddMeal(@{
        @"product_id" : _photoResult[@"product_id"] ?: @0,
        @"meal_type" : @"snack",
        @"name" : _photoResult[@"name"] ?: @"Еда",
        @"amount" : _photoResult[@"grams"] ?: @100,
        @"calories" : _photoResult[@"calories"] ?: @0,
        @"protein" : _photoResult[@"protein"] ?: @0,
        @"fat" : _photoResult[@"fat"] ?: @0,
        @"carbs" : _photoResult[@"carbs"] ?: @0,
    }, HATodayString(), nil);
    [self showPage:@"diary"];
    [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:3] byExtendingSelection:NO];
}

- (void)addChatBubbleUser:(BOOL)fromUser text:(NSString *)text captureAssistant:(BOOL)capture {
    NSTextField *label = nil;
    NSView *row = HAChatBubble(fromUser, text, &label);
    [_chatStack addArrangedSubview:row];
    HAPinWidth(row, _chatStack);
    if (capture) {
        _assistantLabel = label;
    }
    HAScrollToBottom(_chatScroll);
}

- (NSView *)chatPage {
    _chatStack = [[NSStackView alloc] init];
    _chatStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    _chatStack.alignment = NSLayoutAttributeLeading;
    _chatStack.spacing = 10;
    _chatStack.translatesAutoresizingMaskIntoConstraints = NO;

    HAFlippedView *doc = [[HAFlippedView alloc] init];
    doc.translatesAutoresizingMaskIntoConstraints = NO;
    [doc addSubview:_chatStack];

    _chatScroll = [[NSScrollView alloc] init];
    _chatScroll.hasVerticalScroller = YES;
    _chatScroll.drawsBackground = NO;
    _chatScroll.borderType = NSNoBorder;
    _chatScroll.documentView = doc;
    _chatScroll.translatesAutoresizingMaskIntoConstraints = NO;

    NSArray *history = HAChatHistory();
    if (history.count == 0 && !_chatBusy) {
        [self addChatBubbleUser:NO text:@"Задайте вопрос о питании. Ответ появится здесь по мере того, как модель думает и пишет." captureAssistant:NO];
    }
    for (NSDictionary *item in history) {
        BOOL user = [item[@"role"] isEqualToString:@"user"];
        [self addChatBubbleUser:user text:item[@"content"] captureAssistant:NO];
    }
    if (_chatBusy) {
        NSString *text = _visibleAnswer.length ? _visibleAnswer : [self thinkingText];
        [self addChatBubbleUser:NO text:text captureAssistant:YES];
    }

    _chatInput = [[NSTextField alloc] init];
    _chatInput.placeholderString = @"Ваш вопрос о питании";
    _chatInput.delegate = self;
    _chatInput.enabled = !_chatBusy;
    _chatSend = HAPrimaryButton(@"Отправить", self, @selector(sendChat:));
    _chatSend.enabled = !_chatBusy;
    NSStackView *row = [NSStackView stackViewWithViews:@[ _chatInput, _chatSend ]];
    row.spacing = 10;
    [_chatInput setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSView *page = [[NSView alloc] init];
    NSView *header = HAPageHeader(@"AI нутрициолог",
                                  @"Локальный чат. Пока модель думает, это видно в сообщении, затем ответ печатается по буквам.",
                                  @"bubble.left.and.bubble.right.fill", NSColor.systemTealColor);
    header.translatesAutoresizingMaskIntoConstraints = NO;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [page addSubview:header];
    [page addSubview:_chatScroll];
    [page addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:page.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:page.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:page.trailingAnchor],
        [_chatScroll.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:14],
        [_chatScroll.leadingAnchor constraintEqualToAnchor:page.leadingAnchor],
        [_chatScroll.trailingAnchor constraintEqualToAnchor:page.trailingAnchor],
        [_chatScroll.bottomAnchor constraintEqualToAnchor:row.topAnchor constant:-12],
        [row.leadingAnchor constraintEqualToAnchor:page.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:page.trailingAnchor],
        [row.bottomAnchor constraintEqualToAnchor:page.bottomAnchor],
        [_chatInput.heightAnchor constraintEqualToConstant:32],
        [doc.widthAnchor constraintEqualToAnchor:_chatScroll.contentView.widthAnchor],
        [_chatStack.topAnchor constraintEqualToAnchor:doc.topAnchor constant:8],
        [_chatStack.leadingAnchor constraintEqualToAnchor:doc.leadingAnchor constant:4],
        [_chatStack.trailingAnchor constraintEqualToAnchor:doc.trailingAnchor constant:-4],
        [_chatStack.bottomAnchor constraintEqualToAnchor:doc.bottomAnchor constant:-8],
    ]];
    dispatch_async(dispatch_get_main_queue(), ^{
        HAScrollToBottom(self->_chatScroll);
    });
    return page;
}

- (NSString *)thinkingText {
    NSArray *dots = @[ @"Думает", @"Думает.", @"Думает..", @"Думает..." ];
    return dots[(NSUInteger)(_thinkStep % 4)];
}

- (void)refreshThinking {
    if (!_chatBusy || _thinkShown || !_assistantLabel) {
        return;
    }
    _thinkStep += 1;
    _assistantLabel.stringValue = [self thinkingText];
    HAScrollToBottom(_chatScroll);
}

- (void)startTypewriter {
    if (_typeTimer) {
        return;
    }
    _typeTimer = [NSTimer scheduledTimerWithTimeInterval:0.016
                                                  target:self
                                                selector:@selector(typeNextCharacter:)
                                                userInfo:nil
                                                 repeats:YES];
}

- (void)typeNextCharacter:(NSTimer *)timer {
    (void)timer;
    if (_pendingChars.length == 0) {
        if (_streamDone) {
            [self finishChatIfReady];
        }
        return;
    }
    if (!_thinkShown) {
        _thinkShown = YES;
        [_visibleAnswer setString:@""];
        [_thinkTimer invalidate];
        _thinkTimer = nil;
    }
    NSRange range = [_pendingChars rangeOfComposedCharacterSequenceAtIndex:0];
    NSString *piece = [_pendingChars substringWithRange:range];
    [_pendingChars deleteCharactersInRange:range];
    [_visibleAnswer appendString:piece];
    if (_assistantLabel && [_pageId isEqualToString:@"chat"]) {
        _assistantLabel.stringValue = _visibleAnswer;
        HAScrollToBottom(_chatScroll);
    }
}

- (void)finishChatIfReady {
    if (!_streamDone || _pendingChars.length) {
        return;
    }
    [_typeTimer invalidate];
    _typeTimer = nil;
    [_thinkTimer invalidate];
    _thinkTimer = nil;
    NSString *answer = [_fullAnswer stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (answer.length == 0) {
        answer = @"Локальная модель чата сейчас недоступна.";
    }
    HAAppendChat(@"assistant", answer);
    _chatBusy = NO;
    _streamDone = NO;
    _thinkShown = NO;
    _chatSend.enabled = YES;
    _chatInput.enabled = YES;
    if ([_pageId isEqualToString:@"chat"]) {
        if (_assistantLabel) {
            _assistantLabel.stringValue = answer;
        }
        HAScrollToBottom(_chatScroll);
        [_chatInput.window makeFirstResponder:_chatInput];
    }
}

- (void)sendChat:(id)sender {
    (void)sender;
    if (_chatBusy) {
        return;
    }
    NSString *text = [_chatInput.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0) {
        return;
    }
    _chatInput.stringValue = @"";
    HAAppendChat(@"user", text);
    if (_chatStack.arrangedSubviews.count == 1 && HAChatHistory().count == 1) {
        for (NSView *view in _chatStack.arrangedSubviews.copy) {
            [_chatStack removeArrangedSubview:view];
            [view removeFromSuperview];
        }
    }
    [self addChatBubbleUser:YES text:text captureAssistant:NO];
    [_visibleAnswer setString:@""];
    [_fullAnswer setString:@""];
    [_pendingChars setString:@""];
    _chatBusy = YES;
    _streamDone = NO;
    _thinkShown = NO;
    _thinkStep = 0;
    _chatSend.enabled = NO;
    _chatInput.enabled = NO;
    [self addChatBubbleUser:NO text:[self thinkingText] captureAssistant:YES];
    [_thinkTimer invalidate];
    _thinkTimer = [NSTimer scheduledTimerWithTimeInterval:0.38
                                                   target:self
                                                 selector:@selector(refreshThinking)
                                                 userInfo:nil
                                                  repeats:YES];
    [self startTypewriter];

    NSDictionary *user = HALoadUser();
    NSString *context = [NSString stringWithFormat:@"имя %@, норма %.0f ккал, цель %@",
                         user[@"name"] ?: @"", [user[@"target_calories"] doubleValue], user[@"goal"] ?: @""];
    NSArray *history = HAChatHistory();
    if (history.count > 0) {
        history = [history subarrayWithRange:NSMakeRange(0, history.count - 1)];
    }
    HAOllamaChatStream(text, context, history, ^(NSString *delta, BOOL done, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error && self->_fullAnswer.length == 0) {
                [self->_pendingChars appendString:error.localizedDescription ?: @"Локальная модель чата сейчас недоступна."];
                [self->_fullAnswer appendString:error.localizedDescription ?: @"Локальная модель чата сейчас недоступна."];
            } else if (delta.length) {
                [self->_pendingChars appendString:delta];
                [self->_fullAnswer appendString:delta];
            }
            if (done) {
                self->_streamDone = YES;
            }
        });
    });
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    (void)textView;
    if (control == _chatInput && commandSelector == @selector(insertNewline:)) {
        [self sendChat:nil];
        return YES;
    }
    return NO;
}

- (NSView *)analyticsPage {
    NSMutableArray *views = [NSMutableArray arrayWithObject:
                             HAPageHeader(@"Аналитика за 7 дней", @"Калории по дням относительно вашей нормы.", @"chart.bar.fill", NSColor.systemTealColor)];
    const double target = [HALoadUser()[@"target_calories"] doubleValue];
    NSArray *stats = HAWeekStats();
    HABarChartView *chart = [[HABarChartView alloc] initWithFrame:NSMakeRect(0, 0, 720, 210)];
    chart.rows = stats;
    chart.target = target;
    [chart.heightAnchor constraintEqualToConstant:210].active = YES;
    [views addObject:chart];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *row in stats) {
        [rows addObject:HAProgressRow(row[@"day"], [row[@"calories"] doubleValue], target, HAAccentColor())];
    }
    NSStackView *list = [self column:rows];
    [views addObject:HAInsetCard(list)];
    [views addObject:HACaption(HAPredictWeight()[@"message"] ?: @"")];
    return [self wrap:[self column:views]];
}

- (NSView *)achievementsPage {
    NSMutableArray *views = [NSMutableArray arrayWithObjects:
                             HAPageHeader(@"Достижения",
                                          @"Награда открывается сама, когда вы выполняете условие. Ниже видно, что уже сделано и чего не хватает.",
                                          @"star.circle.fill", NSColor.systemYellowColor),
                             HACaption(@"Опыт дают записи в дневнике и открытые достижения. Каждые 100 очков опыта повышают уровень."),
                             nil];
    for (NSDictionary *item in HAAchievements()) {
        BOOL unlocked = [item[@"unlocked"] boolValue];
        NSImageView *icon = [[NSImageView alloc] init];
        icon.image = HABadgeIcon(unlocked ? @"star.fill" : @"lock.fill", unlocked ? NSColor.systemYellowColor : NSColor.systemGrayColor);
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [icon.widthAnchor constraintEqualToConstant:28].active = YES;
        [icon.heightAnchor constraintEqualToConstant:28].active = YES;
        NSStackView *text = [NSStackView stackViewWithViews:@[
            HATextLabel(item[@"title"] ?: @"", 15, NSFontWeightSemibold),
            HACaption([NSString stringWithFormat:@"Условие: %@", item[@"details"] ?: @""]),
            HACaption(item[@"progress"] ?: (unlocked ? @"Открыто" : @"Ещё нет")),
        ]];
        text.orientation = NSUserInterfaceLayoutOrientationVertical;
        text.alignment = NSLayoutAttributeLeading;
        text.spacing = 4;
        NSStackView *row = [NSStackView stackViewWithViews:@[ icon, text ]];
        row.alignment = NSLayoutAttributeTop;
        row.spacing = 12;
        [views addObject:HAInsetCard(row)];
    }
    return [self wrap:[self column:views]];
}

- (BOOL)validClockTime:(NSString *)value {
    NSArray *parts = [value componentsSeparatedByString:@":"];
    if (parts.count != 2) {
        return NO;
    }
    NSInteger hour = [parts[0] integerValue];
    NSInteger minute = [parts[1] integerValue];
    NSString *hourText = parts[0];
    NSString *minuteText = parts[1];
    return hourText.length > 0 && minuteText.length == 2 && hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
}

- (NSView *)notificationsPage {
    NSDictionary *config = HANotificationConfig();
    _notifyEnabled = [NSButton checkboxWithTitle:@"Включить напоминания" target:nil action:nil];
    _notifyEnabled.state = [config[@"enabled"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _notifyBreakfast = [[NSTextField alloc] init];
    _notifyBreakfast.stringValue = config[@"breakfast"] ?: @"08:00";
    _notifyLunch = [[NSTextField alloc] init];
    _notifyLunch.stringValue = config[@"lunch"] ?: @"13:00";
    _notifyDinner = [[NSTextField alloc] init];
    _notifyDinner.stringValue = config[@"dinner"] ?: @"19:00";
    _notifyWaterMorning = [[NSTextField alloc] init];
    _notifyWaterMorning.stringValue = config[@"water_morning"] ?: @"08:30";
    _notifyWater = [[NSTextField alloc] init];
    _notifyWater.stringValue = config[@"water"] ?: @"12:00";
    _notifyWaterAfternoon = [[NSTextField alloc] init];
    _notifyWaterAfternoon.stringValue = config[@"water_afternoon"] ?: @"15:30";
    _notifyWaterEvening = [[NSTextField alloc] init];
    _notifyWaterEvening.stringValue = config[@"water_evening"] ?: @"18:00";
    for (NSTextField *field in @[ _notifyBreakfast, _notifyLunch, _notifyDinner, _notifyWaterMorning, _notifyWater, _notifyWaterAfternoon, _notifyWaterEvening ]) {
        field.placeholderString = @"ЧЧ:ММ";
        [self styleField:field width:120];
    }
    _notifyStatus = HACaption(@"Время — это часы суток, а не срок «через сколько часов».");
    NSStackView *form = [self column:@[
        _notifyEnabled,
        HACaption(@"Пишите время как на часах. 12:00 — это полдень, а 15:30 — половина четвёртого дня."),
        HAFormRow(@"Завтрак в", _notifyBreakfast),
        HAFormRow(@"Обед в", _notifyLunch),
        HAFormRow(@"Ужин в", _notifyDinner),
        HAFormRow(@"Вода утром в", _notifyWaterMorning),
        HAFormRow(@"Вода днём в", _notifyWater),
        HAFormRow(@"Вода в 15:30", _notifyWaterAfternoon),
        HAFormRow(@"Вода вечером в", _notifyWaterEvening),
        HACaption(@"Например, 15:30 значит: в 15:30 придёт уведомление «Пора выпить стакан воды»."),
        HAPrimaryButton(@"Сохранить напоминания", self, @selector(saveNotifications:)),
        _notifyStatus,
    ]];
    return [self wrap:[self column:@[
        HAPageHeader(@"Уведомления", @"Каждое поле — точное время суток, когда придёт напоминание.", @"bell.fill", NSColor.systemOrangeColor),
        HAInsetCard(form),
    ]]];
}

- (void)saveNotifications:(id)sender {
    (void)sender;
    NSArray *times = @[
        _notifyBreakfast.stringValue ?: @"",
        _notifyLunch.stringValue ?: @"",
        _notifyDinner.stringValue ?: @"",
        _notifyWaterMorning.stringValue ?: @"",
        _notifyWater.stringValue ?: @"",
        _notifyWaterAfternoon.stringValue ?: @"",
        _notifyWaterEvening.stringValue ?: @"",
    ];
    for (NSString *time in times) {
        if (![self validClockTime:time]) {
            _notifyStatus.stringValue = @"Проверьте время. Нужен формат ЧЧ:ММ, например 15:30.";
            return;
        }
    }
    HASaveNotificationConfig(@{
        @"enabled" : @(_notifyEnabled.state == NSControlStateValueOn),
        @"breakfast" : _notifyBreakfast.stringValue,
        @"lunch" : _notifyLunch.stringValue,
        @"dinner" : _notifyDinner.stringValue,
        @"water_morning" : _notifyWaterMorning.stringValue,
        @"water" : _notifyWater.stringValue,
        @"water_afternoon" : _notifyWaterAfternoon.stringValue,
        @"water_evening" : _notifyWaterEvening.stringValue,
    });
    HAScheduleNotifications();
    _notifyStatus.stringValue = [NSString stringWithFormat:@"Сохранено. Вода в %@ придёт именно в это время суток.", _notifyWaterAfternoon.stringValue];
}

- (NSDictionary *)currentDietSelection {
    return @{
        @"pevzner" : _pevznerPopup.selectedItem.representedObject ?: @"pevzner_15",
        @"keto" : @(_ketoBox.state == NSControlStateValueOn),
        @"paleo" : @(_paleoBox.state == NSControlStateValueOn),
        @"if" : @(_ifBox.state == NSControlStateValueOn),
    };
}

- (NSString *)dietAdviceText:(NSDictionary *)settings {
    NSDictionary *summary = HADietSummary(settings);
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@. %@\nМожно: %@\nЛучше избегать: %@\nДополнительно: %@\n\nРекомендуемые блюда:\n",
                             summary[@"title"], summary[@"details"], summary[@"allowed"], summary[@"avoid"], summary[@"modes"]];
    NSArray *recipes = HARecipesMatchingDiet(settings);
    NSUInteger limit = MIN((NSUInteger)8, recipes.count);
    if (limit == 0) {
        [text appendString:@"Пока нет подходящих рецептов."];
    }
    for (NSUInteger i = 0; i < limit; ++i) {
        NSDictionary *recipe = recipes[i];
        [text appendFormat:@"• %@ — %.0f ккал\n", recipe[@"name"], [recipe[@"calories"] doubleValue]];
    }
    [text appendString:@"\nПолные рецепты с продуктами и шагами открываются на странице «Рецепты»."];
    return text;
}

- (void)refreshDietAdvice {
    _dietAdvice.stringValue = [self dietAdviceText:[self currentDietSelection]];
}

- (NSView *)dietsPage {
    NSDictionary *saved = HALoadSpecialDiets();
    if (saved.count == 0) {
        NSString *profileDiet = HALoadUser()[@"diet_type"];
        saved = @{@"pevzner" : profileDiet.length ? profileDiet : @"pevzner_15", @"keto" : @NO, @"paleo" : @NO, @"if" : @NO};
    }
    _pevznerPopup = [[NSPopUpButton alloc] init];
    _pevznerPopup.target = self;
    _pevznerPopup.action = @selector(dietChanged:);
    for (NSDictionary *diet in HAPevznerDiets()) {
        [_pevznerPopup addItemWithTitle:[NSString stringWithFormat:@"%@ — %@", diet[@"title"], diet[@"details"]]];
        _pevznerPopup.lastItem.representedObject = diet[@"id"];
        if ([diet[@"id"] isEqualToString:saved[@"pevzner"]]) {
            [_pevznerPopup selectItem:_pevznerPopup.lastItem];
        }
    }
    [_pevznerPopup.widthAnchor constraintGreaterThanOrEqualToConstant:420].active = YES;
    _ketoBox = [NSButton checkboxWithTitle:@"Кето" target:self action:@selector(dietChanged:)];
    _paleoBox = [NSButton checkboxWithTitle:@"Палео" target:self action:@selector(dietChanged:)];
    _ifBox = [NSButton checkboxWithTitle:@"Интервальное голодание 16/8" target:self action:@selector(dietChanged:)];
    _ketoBox.state = [saved[@"keto"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _paleoBox.state = [saved[@"paleo"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _ifBox.state = [saved[@"if"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _dietStatus = HACaption([NSString stringWithFormat:@"Диета сохраняется в вашем профиле, в базе приложения:\n%@", HADatabasePath()]);
    _dietAdvice = HATextLabel([self dietAdviceText:saved], 13, NSFontWeightRegular);
    NSMutableArray *views = [NSMutableArray arrayWithObjects:
                             HAPageHeader(@"Диеты", @"Выберите стол, сохраните его в профиль и сразу увидите рекомендации и блюда.", @"cross.case.fill", HAAccentColor()),
                             HAInsetCard([self column:@[
                                 HATextLabel(@"Столы Певзнера", 16, NSFontWeightMedium),
                                 _pevznerPopup,
                                 HATextLabel(@"Специальные режимы", 16, NSFontWeightMedium),
                                 _ketoBox, _paleoBox, _ifBox,
                                 HAPrimaryButton(@"Сохранить диеты", self, @selector(saveDiets:)),
                                 _dietStatus,
                             ]]),
                             HAInsetCard(_dietAdvice),
                             nil];
    return [self wrap:[self column:views]];
}

- (void)dietChanged:(id)sender {
    (void)sender;
    [self refreshDietAdvice];
}

- (void)saveDiets:(id)sender {
    (void)sender;
    if (!HAHasUser()) {
        _dietStatus.stringValue = @"Сначала заполните профиль, иначе диету некуда сохранить.";
        return;
    }
    NSDictionary *settings = [self currentDietSelection];
    HASaveSpecialDiets(settings);
    NSDictionary *summary = HADietSummary(settings);
    _dietStatus.stringValue = [NSString stringWithFormat:@"Сохранено в профиль: %@. Файл базы:\n%@", summary[@"title"], HADatabasePath()];
    [self refreshDietAdvice];
}

- (NSView *)servicesPage {
    NSDictionary *models = HAVerifyModels();
    NSDictionary *api = HALoadAPIStatus();
    _servicesStatus = HATextLabel([NSString stringWithFormat:@"%@\n%@\nБаза: %@",
                                   models[@"message"], api[@"message"], HADatabasePath()],
                                  13, NSFontWeightRegular);
    _apiService = [[NSPopUpButton alloc] init];
    [_apiService addItemsWithTitles:@[ @"USDA", @"Edamam", @"Spoonacular" ]];
    _apiKeyField = [[NSSecureTextField alloc] init];
    _apiKeyField.placeholderString = @"Ключ API";
    [self styleField:_apiKeyField width:280];
    NSStackView *actions = [NSStackView stackViewWithViews:@[
        HAPrimaryButton(@"Проверить модели", self, @selector(verifyModels:)),
        HASecondaryButton(@"Скачать и запустить модели", self, @selector(bootstrapModels:)),
        HASecondaryButton(@"Проверить обновления", self, @selector(checkUpdates:)),
    ]];
    actions.spacing = 8;
    NSStackView *exports = [NSStackView stackViewWithViews:@[
        HASecondaryButton(@"Экспорт CSV", self, @selector(exportCSV:)),
        HASecondaryButton(@"Экспорт PDF", self, @selector(exportPDF:)),
    ]];
    exports.spacing = 8;
    NSStackView *form = [self column:@[
        _servicesStatus,
        actions,
        exports,
        HAFormRow(@"Сервис", _apiService),
        HAFormRow(@"Ключ API", _apiKeyField),
        HAPrimaryButton(@"Сохранить ключ", self, @selector(saveAPIKey:)),
    ]];
    return [self wrap:[self column:@[
        HAPageHeader(@"Сервисы", @"Модели, обновления, экспорт и ключи внешних сервисов.", @"slider.horizontal.3", NSColor.systemGrayColor),
        HAInsetCard(form),
    ]]];
}

- (void)showModelWindowTitle:(NSString *)title body:(NSString *)body percent:(NSInteger)percent busy:(BOOL)busy {
    if (!_modelWindow) {
        _modelWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 500, 210)
                                                   styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
        _modelWindow.title = @"Модели HealthAI";
        _modelWindow.releasedWhenClosed = NO;
        NSView *content = _modelWindow.contentView;
        _modelTitle = [NSTextField labelWithString:@""];
        _modelTitle.font = [NSFont systemFontOfSize:18 weight:NSFontWeightSemibold];
        _modelTitle.frame = NSMakeRect(24, 160, 452, 26);
        _modelBody = [NSTextField wrappingLabelWithString:@""];
        _modelBody.font = [NSFont systemFontOfSize:13];
        _modelBody.textColor = NSColor.secondaryLabelColor;
        _modelBody.frame = NSMakeRect(24, 88, 452, 64);
        _modelBar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(24, 56, 452, 16)];
        _modelBar.minValue = 0;
        _modelBar.maxValue = 100;
        _modelBar.indeterminate = NO;
        NSButton *close = [NSButton buttonWithTitle:@"Закрыть" target:self action:@selector(closeModelWindow:)];
        close.frame = NSMakeRect(376, 16, 100, 28);
        [content addSubview:_modelTitle];
        [content addSubview:_modelBody];
        [content addSubview:_modelBar];
        [content addSubview:close];
    }
    _modelTitle.stringValue = title ?: @"";
    _modelBody.stringValue = body ?: @"";
    _modelBar.doubleValue = percent;
    _modelBusy = busy;
    [_modelWindow center];
    [_modelWindow makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)closeModelWindow:(id)sender {
    (void)sender;
    if (_modelBusy) {
        return;
    }
    [_modelWindow orderOut:nil];
}

- (void)downloadModelsIntoWindow {
    [self showModelWindowTitle:@"Модели сейчас будут загружаться"
                          body:@"Проверка показала, что модели ещё не готовы. HealthAI скачивает и запускает их сам."
                       percent:4
                          busy:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL ok = HAPrepareWorkspace(^(NSInteger percent, NSString *message) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showModelWindowTitle:@"Загрузка моделей"
                                      body:message ?: @"Идёт подготовка моделей..."
                                   percent:percent
                                      busy:YES];
                self->_servicesStatus.stringValue = message ?: @"";
            });
        }, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *check = HAVerifyModels();
            NSString *body = ok ? [NSString stringWithFormat:@"Модели загружены.\n%@", check[@"message"]]
                                : (error.localizedDescription ?: check[@"message"] ?: @"Не удалось подготовить модели");
            [self showModelWindowTitle:ok ? @"Модели загружены" : @"Модели подготовлены не полностью"
                                  body:body
                               percent:ok ? 100 : 0
                                  busy:NO];
            self->_servicesStatus.stringValue = check[@"message"];
        });
    });
}

- (void)verifyModels:(id)sender {
    (void)sender;
    [self showModelWindowTitle:@"Проверяю модели" body:@"Сейчас откроется результат проверки." percent:8 busy:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *files = HAInspectWorkspace();
        NSDictionary *check = HAVerifyModels();
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([check[@"ok"] boolValue] && [files[@"database_ok"] boolValue]) {
                [self showModelWindowTitle:@"Модели загружены"
                                      body:check[@"message"]
                                   percent:100
                                      busy:NO];
                self->_servicesStatus.stringValue = check[@"message"];
                return;
            }
            [self downloadModelsIntoWindow];
        });
    });
}

- (void)bootstrapModels:(id)sender {
    (void)sender;
    [self downloadModelsIntoWindow];
}

- (void)exportCSV:(id)sender {
    (void)sender;
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = @"healthai_meals.csv";
    if ([panel runModal] != NSModalResponseOK) {
        return;
    }
    NSError *error = nil;
    BOOL ok = HAExportMealsCSV(panel.URL.path, &error);
    _servicesStatus.stringValue = ok ? @"CSV сохранён" : (error.localizedDescription ?: @"Не удалось сохранить CSV");
}

- (void)exportPDF:(id)sender {
    (void)sender;
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = @"healthai_report.pdf";
    if ([panel runModal] != NSModalResponseOK) {
        return;
    }
    NSError *error = nil;
    BOOL ok = HAExportMealsPDF(panel.URL.path, &error);
    _servicesStatus.stringValue = ok ? @"PDF сохранён" : (error.localizedDescription ?: @"Не удалось сохранить PDF");
}

- (void)saveAPIKey:(id)sender {
    (void)sender;
    NSArray *ids = @[ @"usda", @"edamam", @"spoonacular" ];
    NSError *error = nil;
    BOOL ok = HASaveAPIKey(ids[(NSUInteger)_apiService.indexOfSelectedItem], _apiKeyField.stringValue, &error);
    _apiKeyField.stringValue = @"";
    _servicesStatus.stringValue = ok ? HALoadAPIStatus()[@"message"] : (error.localizedDescription ?: @"Не удалось сохранить ключ");
}

- (void)checkUpdates:(id)sender {
    (void)sender;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *result = HACheckUpdates();
        dispatch_async(dispatch_get_main_queue(), ^{
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"Обновления";
            alert.informativeText = result[@"message"] ?: @"";
            [alert addButtonWithTitle:@"OK"];
            if ([result[@"update"] boolValue]) {
                [alert addButtonWithTitle:@"Открыть страницу"];
            }
            if ([alert runModal] == NSAlertSecondButtonReturn) {
                [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:result[@"url"]]];
            }
        });
    });
}

@end

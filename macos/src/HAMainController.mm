#import "HAMainController.hpp"

#import "HACalculator.hpp"
#import "HADatabase.hpp"
#import "HAPaths.hpp"
#import "HAServices.hpp"
#import "HAVision.hpp"
#import "HAModels.hpp"
#import "HAModules.hpp"

static NSTextField *HALabel(NSString *text, CGFloat size, NSFontWeight weight) {
    NSTextField *label = [NSTextField labelWithString:text ?: @""];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.maximumNumberOfLines = 0;
    return label;
}

static NSButton *HAButton(NSString *title, id target, SEL action) {
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.bezelStyle = NSBezelStyleRounded;
    return button;
}

static NSView *HACard(void) {
    NSBox *box = [[NSBox alloc] init];
    box.boxType = NSBoxCustom;
    box.titlePosition = NSNoTitle;
    box.cornerRadius = 10;
    box.borderWidth = 1;
    box.borderColor = NSColor.separatorColor;
    box.fillColor = NSColor.controlBackgroundColor;
    box.contentViewMargins = NSMakeSize(14, 12);
    return box;
}

static NSString *HAMealTitle(NSString *type) {
    if ([type isEqualToString:@"breakfast"]) return @"Завтрак";
    if ([type isEqualToString:@"lunch"]) return @"Обед";
    if ([type isEqualToString:@"dinner"]) return @"Ужин";
    return @"Перекус";
}

static NSString *HAGoalTitle(NSString *goal) {
    if ([goal isEqualToString:@"lose"]) return @"Похудение";
    if ([goal isEqualToString:@"gain"]) return @"Набор массы";
    if ([goal isEqualToString:@"healthy"]) return @"Здоровое питание";
    return @"Поддержание веса";
}

@interface HABarChartView : NSView
@property(nonatomic, copy) NSArray<NSDictionary *> *rows;
@property(nonatomic) double target;
@end

@implementation HABarChartView
- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    [[NSColor.controlBackgroundColor colorWithAlphaComponent:0.2] setFill];
    NSRectFill(self.bounds);
    if (self.rows.count == 0) {
        return;
    }
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height - 24;
    CGFloat barW = MAX(12, (width - 20) / self.rows.count - 8);
    double maxValue = MAX(self.target, 1);
    for (NSDictionary *row in self.rows) {
        maxValue = MAX(maxValue, [row[@"calories"] doubleValue]);
    }
    for (NSUInteger i = 0; i < self.rows.count; ++i) {
        double value = [self.rows[i][@"calories"] doubleValue];
        CGFloat barH = (CGFloat)(value / maxValue * (height - 8));
        NSRect bar = NSMakeRect(12 + i * (barW + 8), 18, barW, barH);
        [(value > self.target && self.target > 0 ? NSColor.systemOrangeColor : NSColor.systemTealColor) setFill];
        NSRectFill(bar);
    }
    if (self.target > 0) {
        CGFloat y = 18 + (CGFloat)(self.target / maxValue * (height - 8));
        [NSColor.systemRedColor setStroke];
        NSBezierPath *line = [NSBezierPath bezierPath];
        [line moveToPoint:NSMakePoint(8, y)];
        [line lineToPoint:NSMakePoint(width - 8, y)];
        [line stroke];
    }
}
@end

@interface HAMainController () <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@end

@implementation HAMainController {
    NSArray<NSDictionary *> *_nav;
    NSTableView *_sidebar;
    NSView *_contentHost;
    NSString *_pageId;
    NSDate *_diaryDay;
    NSString *_photoPath;
    NSDictionary *_photoResult;
    NSTextView *_chatView;
    NSTextField *_chatInput;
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
    NSTextView *_plannerText;
    NSButton *_ketoBox;
    NSButton *_paleoBox;
    NSButton *_ifBox;
    NSPopUpButton *_pevznerPopup;
    NSButton *_notifyEnabled;
    NSTextField *_notifyBreakfast;
    NSTextField *_notifyLunch;
    NSTextField *_notifyDinner;
    NSTextField *_notifyWater;
    NSSecureTextField *_apiKeyField;
    NSPopUpButton *_apiService;
    NSTextField *_servicesStatus;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _nav = @[
        @{@"id" : @"dashboard", @"title" : @"Дашборд", @"symbol" : @"square.grid.2x2"},
        @{@"id" : @"profile", @"title" : @"Профиль", @"symbol" : @"person"},
        @{@"id" : @"calculator", @"title" : @"Калькулятор", @"symbol" : @"function"},
        @{@"id" : @"diary", @"title" : @"Дневник", @"symbol" : @"book"},
        @{@"id" : @"planner", @"title" : @"Планировщик", @"symbol" : @"calendar"},
        @{@"id" : @"recipes", @"title" : @"Рецепты", @"symbol" : @"fork.knife"},
        @{@"id" : @"products", @"title" : @"Продукты", @"symbol" : @"carrot"},
        @{@"id" : @"photo", @"title" : @"Фото еды", @"symbol" : @"camera"},
        @{@"id" : @"chat", @"title" : @"AI нутрициолог", @"symbol" : @"bubble.left.and.bubble.right"},
        @{@"id" : @"analytics", @"title" : @"Аналитика", @"symbol" : @"chart.bar"},
        @{@"id" : @"achievements", @"title" : @"Достижения", @"symbol" : @"rosette"},
        @{@"id" : @"notifications", @"title" : @"Уведомления", @"symbol" : @"bell"},
        @{@"id" : @"diets", @"title" : @"Диеты", @"symbol" : @"cross.case"},
        @{@"id" : @"services", @"title" : @"Сервисы", @"symbol" : @"gearshape"},
    ];
    _diaryDay = NSDate.date;
    _plannerWeek = NSDate.date;
    _pageId = @"dashboard";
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
    NSVisualEffectView *side = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, 240, 760)];
    side.material = NSVisualEffectMaterialSidebar;
    side.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    sideVC.view = side;

    NSTextField *brand = HALabel(@"HealthAI", 20, NSFontWeightSemibold);
    NSTextField *subtitle = HALabel(@"Питание и привычки", 12, NSFontWeightRegular);
    subtitle.textColor = NSColor.secondaryLabelColor;
    brand.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    [side addSubview:brand];
    [side addSubview:subtitle];

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    _sidebar = [[NSTableView alloc] init];
    _sidebar.headerView = nil;
    _sidebar.rowHeight = 30;
    _sidebar.selectionHighlightStyle = NSTableViewSelectionHighlightStyleSourceList;
    _sidebar.backgroundColor = NSColor.clearColor;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"nav"];
    col.width = 210;
    [_sidebar addTableColumn:col];
    _sidebar.dataSource = self;
    _sidebar.delegate = self;
    scroll.documentView = _sidebar;
    [side addSubview:scroll];

    [NSLayoutConstraint activateConstraints:@[
        [brand.topAnchor constraintEqualToAnchor:side.topAnchor constant:18],
        [brand.leadingAnchor constraintEqualToAnchor:side.leadingAnchor constant:16],
        [subtitle.topAnchor constraintEqualToAnchor:brand.bottomAnchor constant:2],
        [subtitle.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:14],
        [scroll.leadingAnchor constraintEqualToAnchor:side.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:side.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:side.bottomAnchor],
    ]];

    NSViewController *contentVC = [[NSViewController alloc] init];
    _contentHost = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 760)];
    contentVC.view = _contentHost;

    NSSplitViewItem *sideItem = [NSSplitViewItem sidebarWithViewController:sideVC];
    sideItem.minimumThickness = 220;
    sideItem.maximumThickness = 280;
    NSSplitViewItem *contentItem = [NSSplitViewItem splitViewItemWithViewController:contentVC];
    [self addSplitViewItem:sideItem];
    [self addSplitViewItem:contentItem];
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
    NSTableCellView *cell = [tableView makeViewWithIdentifier:@"cell" owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] init];
        cell.identifier = @"cell";
        NSTextField *text = HALabel(@"", 13, NSFontWeightRegular);
        text.translatesAutoresizingMaskIntoConstraints = NO;
        cell.textField = text;
        [cell addSubview:text];
        NSImageView *image = [[NSImageView alloc] init];
        image.translatesAutoresizingMaskIntoConstraints = NO;
        cell.imageView = image;
        [cell addSubview:image];
        [NSLayoutConstraint activateConstraints:@[
            [image.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:6],
            [image.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
            [image.widthAnchor constraintEqualToConstant:16],
            [image.heightAnchor constraintEqualToConstant:16],
            [text.leadingAnchor constraintEqualToAnchor:image.trailingAnchor constant:8],
            [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-6],
            [text.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        ]];
    }
    if (tableView == _sidebar) {
        NSDictionary *item = _nav[(NSUInteger)row];
        cell.textField.stringValue = item[@"title"];
        cell.imageView.image = [NSImage imageWithSystemSymbolName:item[@"symbol"] accessibilityDescription:item[@"title"]];
    } else if (tableView == _productTable) {
        NSDictionary *item = _productRows[(NSUInteger)row];
        cell.imageView.image = nil;
        cell.textField.stringValue = [NSString stringWithFormat:@"%@  ·  %.0f ккал / 100 г", item[@"name"], [item[@"calories"] doubleValue]];
    } else if (tableView == _recipeTable) {
        NSDictionary *item = _recipeRows[(NSUInteger)row];
        cell.imageView.image = nil;
        cell.textField.stringValue = [NSString stringWithFormat:@"%@  ·  %.0f ккал", item[@"name"], [item[@"calories"] doubleValue]];
    } else if (tableView == _diaryTable) {
        NSDictionary *item = _diaryRows[(NSUInteger)row];
        cell.imageView.image = nil;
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
        _recipeDetails.string = [NSString stringWithFormat:@"%@\n\n%@\n\n%@\n\n%.0f ккал · Б %.1f · Ж %.1f · У %.1f · %d мин",
                                 recipe[@"name"], recipe[@"details"], recipe[@"instructions"],
                                 [recipe[@"calories"] doubleValue], [recipe[@"protein"] doubleValue],
                                 [recipe[@"fat"] doubleValue], [recipe[@"carbs"] doubleValue],
                                 [recipe[@"prep_time"] intValue]];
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
        [page.topAnchor constraintEqualToAnchor:_contentHost.topAnchor constant:20],
        [page.leadingAnchor constraintEqualToAnchor:_contentHost.leadingAnchor constant:22],
        [page.trailingAnchor constraintEqualToAnchor:_contentHost.trailingAnchor constant:-22],
        [page.bottomAnchor constraintEqualToAnchor:_contentHost.bottomAnchor constant:-20],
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
    NSView *doc = [[NSView alloc] init];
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
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    return stack;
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
    NSView *card = HACard();
    NSTextField *stats = HALabel([NSString stringWithFormat:
                                  @"Цель: %.0f ккал\nСъедено сегодня: %.0f ккал\nОсталось: %.0f ккал\nБЖУ: %.1f / %.1f / %.1f г\nНорма БЖУ: %.1f / %.1f / %.1f г",
                                  target, eaten, MAX(0, target - eaten), protein, fat, carbs,
                                  goal.protein, goal.fat, goal.carbs],
                                 14, NSFontWeightRegular);
    stats.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stats];
    [NSLayoutConstraint activateConstraints:@[
        [stats.topAnchor constraintEqualToAnchor:card.topAnchor constant:8],
        [stats.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8],
        [stats.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],
        [stats.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-8],
    ]];
    NSTextField *waterLabel = HALabel([NSString stringWithFormat:@"Вода сегодня: %d / 8", water], 14, NSFontWeightMedium);
    NSStackView *stack = [self column:@[
        HALabel([NSString stringWithFormat:@"Здравствуйте, %@", name], 26, NSFontWeightSemibold),
        HALabel(@"Сводка дня по вашей норме и дневнику.", 13, NSFontWeightRegular),
        card,
        waterLabel,
        HAButton(@"+ стакан", self, @selector(addWater:)),
        HAButton(@"Открыть дневник", self, @selector(openDiary:)),
    ]];
    return [self wrap:stack];
}

- (void)addWater:(id)sender {
    (void)sender;
    HASetWater(HASyncWater() + 1);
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
    _profileStatus = HALabel(user.count ? [NSString stringWithFormat:@"Норма сейчас: %.0f ккал", [user[@"target_calories"] doubleValue]]
                                        : @"Заполните профиль, чтобы рассчитать норму.",
                             13, NSFontWeightRegular);
    for (NSTextField *field in @[ _profileName, _profileAge, _profileHeight, _profileWeight ]) {
        field.translatesAutoresizingMaskIntoConstraints = NO;
        [field.widthAnchor constraintEqualToConstant:260].active = YES;
    }
    return [self wrap:[self column:@[
        HALabel([_pageId isEqualToString:@"onboarding"] ? @"Добро пожаловать" : @"Профиль", 26, NSFontWeightSemibold),
        [_pageId isEqualToString:@"onboarding"]
            ? HALabel(@"Заполните данные, чтобы рассчитать норму калорий и открыть приложение.", 13, NSFontWeightRegular)
            : HALabel(@"Данные профиля используются для нормы калорий.", 13, NSFontWeightRegular),
        HALabel(@"Имя", 12, NSFontWeightRegular), _profileName,
        HALabel(@"Пол", 12, NSFontWeightRegular), _profileGender,
        HALabel(@"Возраст", 12, NSFontWeightRegular), _profileAge,
        HALabel(@"Рост, см", 12, NSFontWeightRegular), _profileHeight,
        HALabel(@"Вес, кг", 12, NSFontWeightRegular), _profileWeight,
        HALabel(@"Активность", 12, NSFontWeightRegular), _profileActivity,
        HALabel(@"Цель", 12, NSFontWeightRegular), _profileGoal,
        HAButton(@"Сохранить профиль", self, @selector(saveProfile:)),
        _profileStatus,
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
    NSView *profile = [self profilePage];
    return profile;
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
    _calcResult = HALabel(@"Нажмите «Рассчитать».", 14, NSFontWeightRegular);
    for (NSTextField *field in @[ _calcAge, _calcHeight, _calcWeight ]) {
        [field.widthAnchor constraintEqualToConstant:220].active = YES;
    }
    return [self wrap:[self column:@[
        HALabel(@"Калькулятор калорий", 26, NSFontWeightSemibold),
        HALabel(@"Формула Миффлина — Сан Жеора, как в основной версии.", 13, NSFontWeightRegular),
        _calcGender, _calcAge, _calcHeight, _calcWeight, _calcActivity, _calcGoal,
        HAButton(@"Рассчитать", self, @selector(runCalculator:)),
        _calcResult,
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
                                   @"BMR: %.1f ккал\nTDEE: %.1f ккал\nЦель (%@): %.0f ккал\nБелки %.1f г · Жиры %.1f г · Углеводы %.1f г",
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
    _diaryTitle = HALabel([NSString stringWithFormat:@"Дневник · %@", [self diaryDayString]], 26, NSFontWeightSemibold);
    _diaryTable = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 700, 280)];
    _diaryTable.headerView = nil;
    _diaryTable.rowHeight = 32;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"meal"];
    col.width = 680;
    [_diaryTable addTableColumn:col];
    _diaryTable.dataSource = self;
    _diaryTable.delegate = self;
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _diaryTable;
    scroll.hasVerticalScroller = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll.heightAnchor constraintEqualToConstant:280].active = YES;
    [scroll.widthAnchor constraintEqualToConstant:700].active = YES;
    NSStackView *buttons = [NSStackView stackViewWithViews:@[
        HAButton(@"Предыдущий день", self, @selector(prevDay:)),
        HAButton(@"Следующий день", self, @selector(nextDay:)),
        HAButton(@"Добавить еду", self, @selector(addMeal:)),
        HAButton(@"Удалить выбранное", self, @selector(deleteMeal:)),
    ]];
    return [self column:@[ _diaryTitle, buttons, scroll ]];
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

- (NSString *)plannerTextForWeek:(NSString *)weekStart {
    NSArray *days = @[ @"Понедельник", @"Вторник", @"Среда", @"Четверг", @"Пятница", @"Суббота", @"Воскресенье" ];
    NSMutableString *text = [NSMutableString stringWithFormat:@"Неделя с %@\n\n", weekStart];
    NSArray *plan = HALoadWeekPlan(weekStart);
    if (plan.count == 0) {
        [text appendString:@"План ещё не сохранён. Нажмите «Собрать неделю».\n"];
    }
    for (NSDictionary *item in plan) {
        NSInteger day = [item[@"day_of_week"] integerValue];
        NSString *dayName = (day >= 0 && day < (NSInteger)days.count) ? days[(NSUInteger)day] : @"День";
        NSString *mealName = item[@"custom_meal"];
        if (mealName.length == 0) {
            mealName = HARecipeById([item[@"recipe_id"] intValue])[@"name"] ?: @"Блюдо";
        }
        [text appendFormat:@"%@ · %@ · %@ · %.0f ккал\n",
                           dayName, HAMealTitle(item[@"meal_type"]), mealName, [item[@"calories"] doubleValue]];
    }
    [text appendString:@"\nСписок покупок:\n"];
    NSArray *shop = HAShoppingList(weekStart);
    if (shop.count == 0) {
        [text appendString:@"Пока пусто.\n"];
    }
    for (NSDictionary *row in shop) {
        [text appendFormat:@"• %@ — %.0f г\n", row[@"product"], [row[@"amount"] doubleValue]];
    }
    return text;
}

- (NSView *)plannerPage {
    NSString *week = HAWeekStartForDate(_plannerWeek);
    _plannerText = [[NSTextView alloc] init];
    _plannerText.editable = NO;
    _plannerText.font = [NSFont systemFontOfSize:13];
    _plannerText.string = [self plannerTextForWeek:week];
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _plannerText;
    scroll.hasVerticalScroller = YES;
    [scroll.widthAnchor constraintEqualToConstant:720].active = YES;
    [scroll.heightAnchor constraintEqualToConstant:420].active = YES;
    NSStackView *buttons = [NSStackView stackViewWithViews:@[
        HAButton(@"Предыдущая неделя", self, @selector(prevWeek:)),
        HAButton(@"Следующая неделя", self, @selector(nextWeek:)),
        HAButton(@"Собрать неделю", self, @selector(buildWeek:)),
    ]];
    return [self column:@[ HALabel(@"Планировщик на неделю", 26, NSFontWeightSemibold), buttons, scroll ]];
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
    NSArray *recipes = HARecommendRecipes();
    if (recipes.count == 0) {
        return;
    }
    NSMutableArray *items = [NSMutableArray array];
    NSArray *meals = @[ @"breakfast", @"lunch", @"dinner" ];
    for (NSInteger day = 0; day < 7; ++day) {
        for (NSUInteger m = 0; m < meals.count; ++m) {
            NSDictionary *recipe = recipes[(NSUInteger)(day * 3 + (NSInteger)m) % recipes.count];
            [items addObject:@{
                @"day_of_week" : @(day),
                @"meal_type" : meals[m],
                @"recipe_id" : recipe[@"id"],
                @"custom_meal" : recipe[@"name"],
                @"calories" : recipe[@"calories"],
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
    [_recipeSearch.widthAnchor constraintEqualToConstant:280].active = YES;
    _recipeRows = HARecipes(@"");
    _recipeTable = [[NSTableView alloc] init];
    _recipeTable.headerView = nil;
    _recipeTable.rowHeight = 36;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"recipe"];
    col.width = 320;
    [_recipeTable addTableColumn:col];
    _recipeTable.dataSource = self;
    _recipeTable.delegate = self;
    NSScrollView *left = [[NSScrollView alloc] init];
    left.documentView = _recipeTable;
    left.hasVerticalScroller = YES;
    [left.widthAnchor constraintEqualToConstant:340].active = YES;
    [left.heightAnchor constraintEqualToConstant:460].active = YES;
    _recipeDetails = [[NSTextView alloc] init];
    _recipeDetails.editable = NO;
    _recipeDetails.font = [NSFont systemFontOfSize:13];
    NSScrollView *right = [[NSScrollView alloc] init];
    right.documentView = _recipeDetails;
    right.hasVerticalScroller = YES;
    [right.widthAnchor constraintEqualToConstant:380].active = YES;
    [right.heightAnchor constraintEqualToConstant:460].active = YES;
    NSStackView *split = [NSStackView stackViewWithViews:@[ left, right ]];
    split.spacing = 12;
    NSStackView *actions = [NSStackView stackViewWithViews:@[
        HAButton(@"Рекомендации", self, @selector(showRecommended:)),
        HAButton(@"Сгенерировать рецепт", self, @selector(generateRecipe:)),
    ]];
    return [self column:@[ HALabel(@"Рецепты", 26, NSFontWeightSemibold), _recipeSearch, actions, split ]];
}

- (void)showRecommended:(id)sender {
    (void)sender;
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
    _recipeDetails.string = [NSString stringWithFormat:@"%@\n\n%@\n\n%@\n\n%.0f ккал",
                             recipe[@"name"], recipe[@"details"], recipe[@"instructions"], [recipe[@"calories"] doubleValue]];
}

- (NSView *)productsPage {
    _productSearch = [[NSSearchField alloc] init];
    _productSearch.delegate = self;
    _productSearch.target = self;
    _productSearch.action = @selector(searchChanged:);
    _productSearch.placeholderString = @"Поиск продукта";
    [_productSearch.widthAnchor constraintEqualToConstant:280].active = YES;
    _productRows = HAProducts(@"");
    _productTable = [[NSTableView alloc] init];
    _productTable.headerView = nil;
    _productTable.rowHeight = 32;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"product"];
    col.width = 700;
    [_productTable addTableColumn:col];
    _productTable.dataSource = self;
    _productTable.delegate = self;
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _productTable;
    scroll.hasVerticalScroller = YES;
    [scroll.widthAnchor constraintEqualToConstant:720].active = YES;
    [scroll.heightAnchor constraintEqualToConstant:500].active = YES;
    return [self column:@[ HALabel(@"Продукты", 26, NSFontWeightSemibold), _productSearch, scroll ]];
}

- (void)applySearch {
    if ([_pageId isEqualToString:@"products"] && _productSearch) {
        _productRows = HAProducts(_productSearch.stringValue);
        [_productTable reloadData];
    } else if ([_pageId isEqualToString:@"recipes"] && _recipeSearch) {
        _recipeRows = HARecipes(_recipeSearch.stringValue);
        [_recipeTable reloadData];
    }
}

- (void)searchChanged:(id)sender {
    (void)sender;
    [self applySearch];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    (void)notification;
    [self applySearch];
}

- (NSView *)photoPage {
    NSMutableArray *views = [NSMutableArray arrayWithObjects:
                             HALabel(@"Фото еды", 26, NSFontWeightSemibold),
                             HALabel(@"Распознавание идёт через Vision на процессоре M. Если ответ неверный, нажмите «Неверно».", 13, NSFontWeightRegular),
                             HAButton(@"Выбрать фото", self, @selector(choosePhoto:)),
                             nil];
    if (_photoPath.length) {
        NSImageView *image = [[NSImageView alloc] init];
        image.image = [[NSImage alloc] initWithContentsOfFile:_photoPath];
        image.imageScaling = NSImageScaleProportionallyUpOrDown;
        [image.widthAnchor constraintEqualToConstant:280].active = YES;
        [image.heightAnchor constraintEqualToConstant:200].active = YES;
        [views addObject:image];
        [views addObject:HAButton(@"Проанализировать", self, @selector(analyzePhoto:))];
    }
    if (_photoResult) {
        [views addObject:HALabel([NSString stringWithFormat:@"%@\n%.0f ккал · %.0f г\nУверенность: %.0f%%\n%@",
                                  _photoResult[@"name"], [_photoResult[@"calories"] doubleValue],
                                  [_photoResult[@"grams"] doubleValue],
                                  [_photoResult[@"confidence"] doubleValue] * 100.0,
                                  _photoResult[@"note"] ?: @""],
                                 14, NSFontWeightRegular)];
        [views addObject:HAButton(@"Неверно", self, @selector(correctPhoto:))];
        [views addObject:HAButton(@"Добавить в дневник", self, @selector(addPhotoMeal:))];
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
    if (!_photoResult) {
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

- (NSView *)chatPage {
    _chatView = [[NSTextView alloc] init];
    _chatView.editable = NO;
    _chatView.font = [NSFont systemFontOfSize:13];
    NSMutableString *history = [NSMutableString string];
    for (NSDictionary *item in HAChatHistory()) {
        [history appendFormat:@"%@: %@\n\n", [item[@"role"] isEqualToString:@"user"] ? @"Вы" : @"Нутрициолог", item[@"content"]];
    }
    if (history.length == 0) {
        [history appendString:@"Задайте вопрос о питании. Чат использует локальную модель на порту 11435.\n"];
    }
    _chatView.string = history;
    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.documentView = _chatView;
    scroll.hasVerticalScroller = YES;
    [scroll.widthAnchor constraintEqualToConstant:720].active = YES;
    [scroll.heightAnchor constraintEqualToConstant:460].active = YES;
    _chatInput = [[NSTextField alloc] init];
    _chatInput.placeholderString = @"Ваш вопрос";
    [_chatInput.widthAnchor constraintEqualToConstant:560].active = YES;
    NSStackView *row = [NSStackView stackViewWithViews:@[ _chatInput, HAButton(@"Отправить", self, @selector(sendChat:)) ]];
    return [self column:@[ HALabel(@"AI нутрициолог", 26, NSFontWeightSemibold), scroll, row ]];
}

- (void)sendChat:(id)sender {
    (void)sender;
    NSString *text = [_chatInput.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0) {
        return;
    }
    _chatInput.stringValue = @"";
    HAAppendChat(@"user", text);
    [self showPage:@"chat"];
    NSDictionary *user = HALoadUser();
    NSString *context = [NSString stringWithFormat:@"имя %@, норма %.0f ккал, цель %@",
                         user[@"name"] ?: @"", [user[@"target_calories"] doubleValue], user[@"goal"] ?: @""];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        NSString *answer = HAOllamaChat(text, context, HAChatHistory(), &error);
        if (!answer) {
            answer = error.localizedDescription ?: @"Локальная модель чата сейчас недоступна.";
        }
        HAAppendChat(@"assistant", answer);
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([self->_pageId isEqualToString:@"chat"]) {
                [self showPage:@"chat"];
            }
        });
    });
}

- (NSView *)analyticsPage {
    NSMutableArray *views = [NSMutableArray arrayWithObject:HALabel(@"Аналитика за 7 дней", 26, NSFontWeightSemibold)];
    const double target = [HALoadUser()[@"target_calories"] doubleValue];
    NSArray *stats = HAWeekStats();
    HABarChartView *chart = [[HABarChartView alloc] initWithFrame:NSMakeRect(0, 0, 720, 180)];
    chart.rows = stats;
    chart.target = target;
    [chart.widthAnchor constraintEqualToConstant:720].active = YES;
    [chart.heightAnchor constraintEqualToConstant:180].active = YES;
    [views addObject:chart];
    for (NSDictionary *row in stats) {
        [views addObject:HALabel([NSString stringWithFormat:@"%@  ·  %.0f ккал из %.0f",
                                  row[@"day"], [row[@"calories"] doubleValue], target],
                                 14, NSFontWeightRegular)];
    }
    [views addObject:HALabel(HAPredictWeight()[@"message"] ?: @"", 13, NSFontWeightRegular)];
    return [self wrap:[self column:views]];
}

- (NSView *)achievementsPage {
    NSMutableArray *views = [NSMutableArray arrayWithObject:HALabel(@"Достижения", 26, NSFontWeightSemibold)];
    for (NSDictionary *item in HAAchievements()) {
        NSString *mark = [item[@"unlocked"] boolValue] ? @"Открыто" : @"Ещё нет";
        [views addObject:HALabel([NSString stringWithFormat:@"%@ — %@\n%@", mark, item[@"title"], item[@"details"]],
                                 14, NSFontWeightRegular)];
    }
    return [self wrap:[self column:views]];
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
    _notifyWater = [[NSTextField alloc] init];
    _notifyWater.stringValue = config[@"water"] ?: @"12:00";
    for (NSTextField *field in @[ _notifyBreakfast, _notifyLunch, _notifyDinner, _notifyWater ]) {
        [field.widthAnchor constraintEqualToConstant:120].active = YES;
    }
    return [self wrap:[self column:@[
        HALabel(@"Уведомления", 26, NSFontWeightSemibold),
        HALabel(@"Напоминания приходят через Центр уведомлений macOS.", 13, NSFontWeightRegular),
        _notifyEnabled,
        HALabel(@"Завтрак", 12, NSFontWeightRegular), _notifyBreakfast,
        HALabel(@"Обед", 12, NSFontWeightRegular), _notifyLunch,
        HALabel(@"Ужин", 12, NSFontWeightRegular), _notifyDinner,
        HALabel(@"Вода", 12, NSFontWeightRegular), _notifyWater,
        HAButton(@"Сохранить напоминания", self, @selector(saveNotifications:)),
    ]]];
}

- (void)saveNotifications:(id)sender {
    (void)sender;
    HASaveNotificationConfig(@{
        @"enabled" : @(_notifyEnabled.state == NSControlStateValueOn),
        @"breakfast" : _notifyBreakfast.stringValue ?: @"08:00",
        @"lunch" : _notifyLunch.stringValue ?: @"13:00",
        @"dinner" : _notifyDinner.stringValue ?: @"19:00",
        @"water" : _notifyWater.stringValue ?: @"12:00",
    });
    HAScheduleNotifications();
}

- (NSView *)dietsPage {
    NSDictionary *saved = HALoadSpecialDiets();
    _pevznerPopup = [[NSPopUpButton alloc] init];
    for (NSDictionary *diet in HAPevznerDiets()) {
        [_pevznerPopup addItemWithTitle:[NSString stringWithFormat:@"%@ — %@", diet[@"title"], diet[@"details"]]];
        _pevznerPopup.lastItem.representedObject = diet[@"id"];
        if ([diet[@"id"] isEqualToString:saved[@"pevzner"]]) {
            [_pevznerPopup selectItem:_pevznerPopup.lastItem];
        }
    }
    [_pevznerPopup.widthAnchor constraintEqualToConstant:720].active = YES;
    _ketoBox = [NSButton checkboxWithTitle:@"Кето" target:nil action:nil];
    _paleoBox = [NSButton checkboxWithTitle:@"Палео" target:nil action:nil];
    _ifBox = [NSButton checkboxWithTitle:@"Интервальное голодание 16/8" target:nil action:nil];
    _ketoBox.state = [saved[@"keto"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _paleoBox.state = [saved[@"paleo"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    _ifBox.state = [saved[@"if"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    NSMutableArray *views = [NSMutableArray arrayWithObjects:
                             HALabel(@"Диеты", 26, NSFontWeightSemibold),
                             HALabel(@"Столы Певзнера", 16, NSFontWeightMedium),
                             _pevznerPopup,
                             HALabel(@"Специальные режимы", 16, NSFontWeightMedium),
                             _ketoBox, _paleoBox, _ifBox,
                             HAButton(@"Сохранить диеты", self, @selector(saveDiets:)),
                             nil];
    for (NSDictionary *diet in HAPevznerDiets()) {
        [views addObject:HALabel([NSString stringWithFormat:@"%@. %@", diet[@"title"], diet[@"details"]], 13, NSFontWeightRegular)];
    }
    for (NSDictionary *diet in HASpecialDiets()) {
        [views addObject:HALabel([NSString stringWithFormat:@"%@. %@", diet[@"title"], diet[@"details"]], 13, NSFontWeightRegular)];
    }
    return [self wrap:[self column:views]];
}

- (void)saveDiets:(id)sender {
    (void)sender;
    HASaveSpecialDiets(@{
        @"pevzner" : _pevznerPopup.selectedItem.representedObject ?: @"pevzner_15",
        @"keto" : @(_ketoBox.state == NSControlStateValueOn),
        @"paleo" : @(_paleoBox.state == NSControlStateValueOn),
        @"if" : @(_ifBox.state == NSControlStateValueOn),
    });
}

- (NSView *)servicesPage {
    NSDictionary *models = HAVerifyModels();
    NSDictionary *api = HALoadAPIStatus();
    _servicesStatus = HALabel([NSString stringWithFormat:@"%@\n%@\nБаза: %@",
                               models[@"message"], api[@"message"], HADatabasePath()],
                              13, NSFontWeightRegular);
    _apiService = [[NSPopUpButton alloc] init];
    [_apiService addItemsWithTitles:@[ @"USDA", @"Edamam", @"Spoonacular" ]];
    _apiKeyField = [[NSSecureTextField alloc] init];
    _apiKeyField.placeholderString = @"Ключ API";
    [_apiKeyField.widthAnchor constraintEqualToConstant:280].active = YES;
    return [self wrap:[self column:@[
        HALabel(@"Сервисы", 26, NSFontWeightSemibold),
        _servicesStatus,
        HAButton(@"Проверить модели", self, @selector(verifyModels:)),
        HAButton(@"Скачать и запустить модели", self, @selector(bootstrapModels:)),
        HAButton(@"Проверить обновления", self, @selector(checkUpdates:)),
        HAButton(@"Экспорт CSV", self, @selector(exportCSV:)),
        HAButton(@"Экспорт PDF", self, @selector(exportPDF:)),
        HALabel(@"Ключ внешнего сервиса", 12, NSFontWeightRegular),
        _apiService,
        _apiKeyField,
        HAButton(@"Сохранить ключ", self, @selector(saveAPIKey:)),
    ]]];
}

- (void)verifyModels:(id)sender {
    (void)sender;
    _servicesStatus.stringValue = HAVerifyModels()[@"message"];
}

- (void)bootstrapModels:(id)sender {
    (void)sender;
    _servicesStatus.stringValue = @"Готовлю модели...";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL ok = HAEnsureModels(^(NSInteger percent, NSString *message) {
            (void)percent;
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_servicesStatus.stringValue = message ?: @"";
            });
        }, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_servicesStatus.stringValue = ok ? HAVerifyModels()[@"message"] : (error.localizedDescription ?: @"Не удалось подготовить модели");
        });
    });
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

- (NSView *)simplePage:(NSString *)title text:(NSString *)text {
    return [self wrap:[self column:@[
        HALabel(title, 26, NSFontWeightSemibold),
        HALabel(text, 14, NSFontWeightRegular),
    ]]];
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

#import "HAModules.hpp"
#import "HACatalog.hpp"
#import "HADatabase.hpp"
#import "HAPaths.hpp"

#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>

NSArray<NSDictionary *> *HAPevznerDiets(void) {
    return @[
        @{@"id" : @"pevzner_1", @"title" : @"Стол №1", @"details" : @"Щадящее питание при язвенной болезни и гастрите."},
        @{@"id" : @"pevzner_2", @"title" : @"Стол №2", @"details" : @"Стимуляция пищеварения при пониженной кислотности."},
        @{@"id" : @"pevzner_3", @"title" : @"Стол №3", @"details" : @"Питание при запорах, больше клетчатки и жидкости."},
        @{@"id" : @"pevzner_4", @"title" : @"Стол №4", @"details" : @"Щадящий стол при острых кишечных заболеваниях."},
        @{@"id" : @"pevzner_5", @"title" : @"Стол №5", @"details" : @"Печень и желчевыводящие пути, меньше жареного и жирного."},
        @{@"id" : @"pevzner_6", @"title" : @"Стол №6", @"details" : @"Подагра: меньше пуринов, больше овощей и круп."},
        @{@"id" : @"pevzner_7", @"title" : @"Стол №7", @"details" : @"Заболевания почек, ограничение соли и жидкости."},
        @{@"id" : @"pevzner_8", @"title" : @"Стол №8", @"details" : @"Снижение веса, умеренный дефицит калорий."},
        @{@"id" : @"pevzner_9", @"title" : @"Стол №9", @"details" : @"Контроль углеводов при сахарном диабете."},
        @{@"id" : @"pevzner_10", @"title" : @"Стол №10", @"details" : @"Сердечно-сосудистая система, меньше соли и животных жиров."},
        @{@"id" : @"pevzner_11", @"title" : @"Стол №11", @"details" : @"Повышенная калорийность при истощении."},
        @{@"id" : @"pevzner_12", @"title" : @"Стол №12", @"details" : @"Заболевания нервной системы, спокойный режим питания."},
        @{@"id" : @"pevzner_13", @"title" : @"Стол №13", @"details" : @"Острые инфекции, лёгкая и тёплая пища."},
        @{@"id" : @"pevzner_14", @"title" : @"Стол №14", @"details" : @"Фосфатурия, ограничение молочных продуктов."},
        @{@"id" : @"pevzner_15", @"title" : @"Стол №15", @"details" : @"Общий рациональный стол без специальных ограничений."},
    ];
}

NSArray<NSDictionary *> *HASpecialDiets(void) {
    return @[
        @{@"id" : @"keto", @"title" : @"Кето", @"details" : @"До 20 г углеводов в день, больше жиров и белка."},
        @{@"id" : @"paleo", @"title" : @"Палео", @"details" : @"Мясо, рыба, овощи, фрукты и орехи без злаков и сахара."},
        @{@"id" : @"if", @"title" : @"Интервальное голодание 16/8", @"details" : @"Окно питания 8 часов, остальное время без еды."},
    ];
}

NSDictionary *HALoadSpecialDiets(void) {
    NSData *data = [HALoadSpecialDietsJSON() dataUsingEncoding:NSUTF8StringEncoding];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [json isKindOfClass:NSDictionary.class] ? json : @{};
}

void HASaveSpecialDiets(NSDictionary *settings) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings ?: @{} options:0 error:nil];
    HASaveSpecialDietsJSON([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}");
    HASetDietType(settings[@"pevzner"] ?: @"pevzner_15");
}

NSString *HAWeekStartForDate(NSDate *date) {
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.firstWeekday = 2;
    NSDate *start = nil;
    [cal rangeOfUnit:NSCalendarUnitWeekOfYear startDate:&start interval:NULL forDate:date ?: NSDate.date];
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    return [fmt stringFromDate:start ?: NSDate.date];
}

NSArray<NSDictionary *> *HAShoppingList(NSString *weekStart) {
    NSMutableDictionary *totals = [NSMutableDictionary dictionary];
    for (NSDictionary *item in HALoadWeekPlan(weekStart)) {
        NSDictionary *recipe = HARecipeById([item[@"recipe_id"] intValue]);
        NSData *data = [recipe[@"ingredients"] dataUsingEncoding:NSUTF8StringEncoding];
        NSArray *ings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![ings isKindOfClass:NSArray.class]) {
            continue;
        }
        for (NSDictionary *ing in ings) {
            NSString *name = ing[@"product"];
            if (name.length == 0) {
                continue;
            }
            totals[name] = @([totals[name] doubleValue] + [ing[@"amount"] doubleValue]);
        }
    }
    NSMutableArray *rows = [NSMutableArray array];
    for (NSString *name in [[totals allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        [rows addObject:@{@"product" : name, @"amount" : totals[name]}];
    }
    return rows;
}

NSArray<NSDictionary *> *HARecommendRecipes(void) {
    NSDictionary *user = HALoadUser();
    double target = [user[@"target_calories"] doubleValue] / 3.0;
    NSArray *recipes = HARecipesForActiveDiet();
    return [recipes sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double da = fabs([a[@"calories"] doubleValue] - target);
        double db = fabs([b[@"calories"] doubleValue] - target);
        if (da < db) return NSOrderedAscending;
        if (da > db) return NSOrderedDescending;
        return NSOrderedSame;
    }];
}

NSDictionary *HAGenerateRecipe(NSString *category) {
    NSArray *products = HAProducts(@"");
    if (products.count < 2) {
        return @{};
    }
    NSDictionary *a = products[arc4random_uniform((uint32_t)products.count)];
    NSDictionary *b = products[arc4random_uniform((uint32_t)products.count)];
    double calories = [a[@"calories"] doubleValue] * 1.5 + [b[@"calories"] doubleValue];
    double protein = [a[@"protein"] doubleValue] * 1.5 + [b[@"protein"] doubleValue];
    double fat = [a[@"fat"] doubleValue] * 1.5 + [b[@"fat"] doubleValue];
    double carbs = [a[@"carbs"] doubleValue] * 1.5 + [b[@"carbs"] doubleValue];
    NSArray *ings = @[
        @{@"product" : a[@"name"], @"amount" : @150},
        @{@"product" : b[@"name"], @"amount" : @100},
    ];
    NSData *data = [NSJSONSerialization dataWithJSONObject:ings options:0 error:nil];
    return @{
        @"name" : [NSString stringWithFormat:@"%@ с %@", a[@"name"], [b[@"name"] lowercaseString]],
        @"details" : @"Рецепт собран из продуктов вашей базы.",
        @"category" : category.length ? category : @"lunch",
        @"prep_time" : @25,
        @"calories" : @(calories),
        @"protein" : @(protein),
        @"fat" : @(fat),
        @"carbs" : @(carbs),
        @"ingredients" : [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"[]",
        @"instructions" : @"Подготовьте продукты, соедините и доведите до готовности.",
    };
}

void HARecordWeight(double weight) {
    HAAddWeightSample(weight);
}

NSDictionary *HAPredictWeight(void) {
    NSArray *history = HAWeightHistory();
    NSDictionary *user = HALoadUser();
    if (history.count == 0 && user[@"weight"]) {
        HAAddWeightSample([user[@"weight"] doubleValue]);
        history = HAWeightHistory();
    }
    if (history.count < 2) {
        return @{@"message" : @"Для прогноза нужно хотя бы два измерения веса."};
    }
    double first = [history.firstObject[@"weight"] doubleValue];
    double last = [history.lastObject[@"weight"] doubleValue];
    double delta = (last - first) / (double)(history.count - 1);
    double forecast = last + delta * 7.0;
    return @{
        @"message" : [NSString stringWithFormat:@"Сейчас %.1f кг. Через 7 измерений ожидается около %.1f кг.", last, forecast],
        @"forecast" : @(forecast),
    };
}

static NSString *HANotifyPath(void) {
    NSString *dir = HANotificationsDir();
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"config.json"];
}

static NSDictionary *HANotificationDefaults(void) {
    return @{
        @"enabled" : @YES,
        @"breakfast" : @"08:00",
        @"lunch" : @"13:00",
        @"dinner" : @"19:00",
        @"water_morning" : @"08:30",
        @"water" : @"12:00",
        @"water_afternoon" : @"15:30",
        @"water_evening" : @"18:00",
    };
}

NSDictionary *HANotificationConfig(void) {
    NSData *data = [NSData dataWithContentsOfFile:HANotifyPath()];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSMutableDictionary *merged = [HANotificationDefaults() mutableCopy];
    if ([json isKindOfClass:NSDictionary.class]) {
        [merged addEntriesFromDictionary:json];
    }
    return merged;
}

void HASaveNotificationConfig(NSDictionary *config) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:config ?: @{} options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToFile:HANotifyPath() atomically:YES];
}

void HAScheduleNotifications(void) {
    NSDictionary *config = HANotificationConfig();
    if (![config[@"enabled"] boolValue]) {
        return;
    }
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound)
                          completionHandler:^(BOOL granted, NSError *error) {
                              (void)granted;
                              (void)error;
                          }];
    [center removeAllPendingNotificationRequests];
    NSDictionary *titles = @{
        @"breakfast" : @"Пора завтракать",
        @"lunch" : @"Пора обедать",
        @"dinner" : @"Пора ужинать",
        @"water_morning" : @"Пора выпить стакан воды",
        @"water" : @"Пора выпить стакан воды",
        @"water_afternoon" : @"Пора выпить стакан воды",
        @"water_evening" : @"Пора выпить стакан воды",
    };
    for (NSString *key in titles) {
        NSString *time = config[key];
        NSArray *parts = [time componentsSeparatedByString:@":"];
        if (parts.count != 2) {
            continue;
        }
        NSInteger hour = [parts[0] integerValue];
        NSInteger minute = [parts[1] integerValue];
        if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
            continue;
        }
        NSDateComponents *comps = [[NSDateComponents alloc] init];
        comps.hour = hour;
        comps.minute = minute;
        UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
        content.title = @"HealthAI";
        content.body = [NSString stringWithFormat:@"%@. Напоминание на %02ld:%02ld.", titles[key], (long)hour, (long)minute];
        UNCalendarNotificationTrigger *trigger = [UNCalendarNotificationTrigger triggerWithDateMatchingComponents:comps repeats:YES];
        UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:key content:content trigger:trigger];
        [center addNotificationRequest:request withCompletionHandler:nil];
    }
}

BOOL HAExportMealsCSV(NSString *path, NSError **error) {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    NSString *end = HATodayString();
    NSString *start = [fmt stringFromDate:[NSDate dateWithTimeIntervalSinceNow:-29 * 24 * 60 * 60]];
    NSMutableString *csv = [NSMutableString stringWithString:@"date,meal,name,grams,calories,protein,fat,carbs\n"];
    for (NSDictionary *meal in HAMealsBetween(start, end)) {
        [csv appendFormat:@"%@,%@,%@,%.0f,%.1f,%.1f,%.1f,%.1f\n",
                          meal[@"day"], meal[@"meal_type"], meal[@"name"],
                          [meal[@"amount"] doubleValue], [meal[@"calories"] doubleValue],
                          [meal[@"protein"] doubleValue], [meal[@"fat"] doubleValue], [meal[@"carbs"] doubleValue]];
    }
    return [csv writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error];
}

BOOL HAExportMealsPDF(NSString *path, NSError **error) {
    NSMutableString *text = [NSMutableString stringWithString:@"HealthAI: отчёт по питанию\n\n"];
    NSDictionary *user = HALoadUser();
    [text appendFormat:@"Пользователь: %@\nНорма: %.0f ккал\n\n", user[@"name"] ?: @"", [user[@"target_calories"] doubleValue]];
    for (NSDictionary *row in HAWeekStats()) {
        [text appendFormat:@"%@  %.0f ккал\n", row[@"day"], [row[@"calories"] doubleValue]];
    }
    NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 500, 700)];
    view.string = text;
    NSData *pdf = [view dataWithPDFInsideRect:view.bounds];
    BOOL ok = [pdf writeToFile:path options:NSDataWritingAtomic error:error];
    return ok;
}

NSDictionary *HALoadAPIStatus(void) {
    NSString *text = [NSString stringWithContentsOfFile:HASettingsPath() encoding:NSUTF8StringEncoding error:nil] ?: @"";
    BOOL usda = [text containsString:@"USDA_API_KEY="] && ![text containsString:@"USDA_API_KEY=\n"];
    BOOL edamam = [text containsString:@"EDAMAM_APP_KEY="];
    BOOL spoon = [text containsString:@"SPOONACULAR_API_KEY="];
    return @{
        @"usda" : @(usda),
        @"edamam" : @(edamam),
        @"spoonacular" : @(spoon),
        @"message" : [NSString stringWithFormat:@"USDA: %@, Edamam: %@, Spoonacular: %@",
                                                usda ? @"ключ сохранён" : @"нет ключа",
                                                edamam ? @"ключ сохранён" : @"нет ключа",
                                                spoon ? @"ключ сохранён" : @"нет ключа"],
    };
}

BOOL HASaveAPIKey(NSString *service, NSString *value, NSError **error) {
    NSDictionary *keys = @{
        @"usda" : @"USDA_API_KEY",
        @"edamam" : @"EDAMAM_APP_KEY",
        @"spoonacular" : @"SPOONACULAR_API_KEY",
    };
    NSString *key = keys[service.lowercaseString];
    if (!key || value.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.API" code:1 userInfo:@{NSLocalizedDescriptionKey : @"Укажите сервис и ключ"}];
        }
        return NO;
    }
    NSString *path = HASettingsPath();
    NSString *existing = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] ?: @"";
    NSMutableArray *lines = [[existing componentsSeparatedByString:@"\n"] mutableCopy];
    BOOL replaced = NO;
    for (NSUInteger i = 0; i < lines.count; ++i) {
        if ([lines[i] hasPrefix:[key stringByAppendingString:@"="]]) {
            lines[i] = [NSString stringWithFormat:@"%@=%@", key, value];
            replaced = YES;
        }
    }
    if (!replaced) {
        [lines addObject:[NSString stringWithFormat:@"%@=%@", key, value]];
    }
    return [[lines componentsJoinedByString:@"\n"] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error];
}

#import "HACatalog.hpp"
#import "HADatabase.hpp"
#import "HAModules.hpp"
#import "HAPaths.hpp"

#include <cstdio>
#include <cstdlib>

static int fail(const char *message) {
    std::fprintf(stderr, "FAIL %s\n", message);
    return 1;
}

int main(void) {
    @autoreleasepool {
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_modules_test"];
        [NSFileManager.defaultManager removeItemAtPath:root error:nil];
        setenv("HEALTHAI_ROOT", root.UTF8String, 1);
        [NSFileManager.defaultManager createDirectoryAtPath:[root stringByAppendingPathComponent:@"database"]
                               withIntermediateDirectories:YES
                                                attributes:nil
                                                     error:nil];

        NSError *error = nil;
        if (!HAOpenDatabase(HADatabasePath(), &error)) {
            return fail("open database");
        }
        if (!HASaveUser(@{
                @"name" : @"test_user",
                @"gender" : @"male",
                @"age" : @30,
                @"height" : @178,
                @"weight" : @85,
                @"activity_level" : @"moderate",
                @"goal" : @"lose",
                @"diet_type" : @"",
            },
                        &error)) {
            return fail("save user");
        }

        if (HAPevznerDiets().count != 15) {
            return fail("pevzner count");
        }
        if (HASpecialDiets().count != 3) {
            return fail("special diets");
        }
        HASaveSpecialDiets(@{@"pevzner" : @"pevzner_5", @"keto" : @YES, @"paleo" : @NO, @"if" : @NO});
        if (![HALoadSpecialDiets()[@"pevzner"] isEqualToString:@"pevzner_5"]) {
            return fail("save diets");
        }
        if (![HALoadUser()[@"diet_type"] isEqualToString:@"pevzner_5"]) {
            return fail("diet type");
        }
        if (HAProducts(@"").count < 40) {
            return fail("catalog products");
        }
        if (HARecipes(@"").count < 30) {
            return fail("catalog recipes");
        }
        NSDictionary *sample = HARecipes(@"Треска").firstObject;
        if ([sample[@"instructions"] length] < 40 || [sample[@"ingredients"] length] < 10) {
            return fail("recipe details");
        }
        if (HARecipesMatchingDiet(@{@"pevzner" : @"pevzner_1"}).count == 0) {
            return fail("diet recipes");
        }
        if (HAAchievements().count < 10) {
            return fail("achievements");
        }

        NSArray *recipes = HARecommendRecipes();
        if (recipes.count == 0) {
            return fail("recipes");
        }
        NSString *week = HAWeekStartForDate(NSDate.date);
        NSMutableArray *plan = [NSMutableArray array];
        for (NSInteger day = 0; day < 7; ++day) {
            NSDictionary *recipe = recipes[(NSUInteger)day % recipes.count];
            [plan addObject:@{
                @"day_of_week" : @(day),
                @"meal_type" : @"lunch",
                @"recipe_id" : recipe[@"id"],
                @"custom_meal" : recipe[@"name"],
                @"calories" : recipe[@"calories"],
            }];
        }
        if (!HAReplaceWeekPlan(week, plan, &error) || HALoadWeekPlan(week).count != 7) {
            return fail("week plan");
        }
        if (HAShoppingList(week).count == 0) {
            return fail("shopping list");
        }

        NSDictionary *generated = HAGenerateRecipe(@"lunch");
        if (generated.count == 0 || !HASaveGeneratedRecipe(generated, &error)) {
            return fail("generate recipe");
        }

        HARecordWeight(85);
        HARecordWeight(84.4);
        if (![HAPredictWeight()[@"forecast"] isKindOfClass:NSNumber.class]) {
            return fail("weight forecast");
        }

        HASaveNotificationConfig(@{@"enabled" : @NO, @"breakfast" : @"08:00", @"lunch" : @"13:00", @"dinner" : @"19:00", @"water" : @"12:00"});
        if ([HANotificationConfig()[@"enabled"] boolValue]) {
            return fail("notifications");
        }

        NSString *csv = [root stringByAppendingPathComponent:@"meals.csv"];
        NSString *pdf = [root stringByAppendingPathComponent:@"report.pdf"];
        if (!HAExportMealsCSV(csv, &error) || !HAExportMealsPDF(pdf, &error)) {
            return fail("export");
        }
        if (!HASaveAPIKey(@"usda", @"test-key", &error)) {
            return fail("api key");
        }
        if (![HALoadAPIStatus()[@"usda"] boolValue]) {
            return fail("api status");
        }

        HACloseDatabase();
        std::printf("modules ok\n");
        return 0;
    }
}

#import "HACalculator.hpp"
#import "HADatabase.hpp"
#import "HAModules.hpp"
#import "HAPaths.hpp"

#include <cstdio>
#include <cstdlib>

static int fail(const char *message) {
    std::fprintf(stderr, "STRESS FAIL %s\n", message);
    return 1;
}

int main(void) {
    @autoreleasepool {
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_stress_test"];
        [NSFileManager.defaultManager removeItemAtPath:root error:nil];
        setenv("HEALTHAI_ROOT", root.UTF8String, 1);
        [NSFileManager.defaultManager createDirectoryAtPath:[root stringByAppendingPathComponent:@"database"]
                               withIntermediateDirectories:YES
                                                attributes:nil
                                                     error:nil];
        NSError *error = nil;
        if (!HAOpenDatabase(HADatabasePath(), &error)) {
            return fail("open");
        }
        if (!HASaveUser(@{
                @"name" : @"stress",
                @"gender" : @"male",
                @"age" : @30,
                @"height" : @178,
                @"weight" : @85,
                @"activity_level" : @"moderate",
                @"goal" : @"lose",
                @"diet_type" : @"",
            },
                        &error)) {
            return fail("user");
        }

        for (int i = 0; i < 400; ++i) {
            try {
                const double bmr = ha::calculateBMR("male", 30, 178, 85);
                const double tdee = ha::calculateTDEE(bmr, "moderate");
                const double target = ha::calculateTargetCalories(tdee, "lose");
                if (std::abs(target - 2395) > 1.0) {
                    return fail("calories");
                }
            } catch (...) {
                return fail("calculator");
            }
            NSArray *products = HAProducts(i % 2 ? @"бан" : @"");
            if (products.count == 0) {
                return fail("products");
            }
            NSDictionary *product = products.firstObject;
            NSDictionary *meal = @{
                @"product_id" : product[@"id"],
                @"meal_type" : @"snack",
                @"name" : product[@"name"],
                @"amount" : @100,
                @"calories" : product[@"calories"],
                @"protein" : product[@"protein"],
                @"fat" : product[@"fat"],
                @"carbs" : product[@"carbs"],
            };
            if (!HAAddMeal(meal, HATodayString(), &error)) {
                return fail("add meal");
            }
            NSArray *today = HAMealsOnDay(HATodayString());
            if (today.count == 0) {
                return fail("meals");
            }
            HADeleteMeal([today.lastObject[@"id"] intValue]);
            HASetWater(i % 9);
            if (HASyncWater() != i % 9) {
                return fail("water");
            }
            if (i % 40 == 0) {
                NSArray *recipes = HARecommendRecipes();
                NSMutableArray *plan = [NSMutableArray array];
                for (NSInteger day = 0; day < 7; ++day) {
                    NSDictionary *recipe = recipes[(NSUInteger)day % recipes.count];
                    [plan addObject:@{
                        @"day_of_week" : @(day),
                        @"meal_type" : @"dinner",
                        @"recipe_id" : recipe[@"id"],
                        @"custom_meal" : recipe[@"name"],
                        @"calories" : recipe[@"calories"],
                    }];
                }
                HAReplaceWeekPlan(HAWeekStartForDate(NSDate.date), plan, &error);
                if (HAShoppingList(HAWeekStartForDate(NSDate.date)).count == 0) {
                    return fail("shopping");
                }
                HARecordWeight(85.0 - (i / 40) * 0.1);
            }
        }

        NSString *csv = [root stringByAppendingPathComponent:@"stress.csv"];
        if (!HAExportMealsCSV(csv, &error)) {
            return fail("csv");
        }
        HACloseDatabase();
        std::printf("stress ok\n");
        return 0;
    }
}

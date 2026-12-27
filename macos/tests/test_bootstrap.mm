#import "HABootstrap.hpp"
#import "HACatalog.hpp"
#import "HADatabase.hpp"
#import "HAModels.hpp"
#import "HAPaths.hpp"

#include <cstdio>
#include <cstdlib>
#include <sys/stat.h>

static int fail(const char *message) {
    std::fprintf(stderr, "FAIL %s\n", message);
    return 1;
}

int main(void) {
    @autoreleasepool {
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_bootstrap_test"];
        [fm removeItemAtPath:root error:nil];
        setenv("HEALTHAI_ROOT", root.UTF8String, 1);
        setenv("HEALTHAI_SKIP_MODEL_BOOTSTRAP", "1", 1);

        NSError *error = nil;
        if (!HAPrepareLocalFiles(nil, &error)) {
            return fail("first prepare");
        }
        if (![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"database/healthai.db"]] ||
            ![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"models/ollama"]] ||
            ![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"runtime/ollama"]] ||
            ![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"notifications/config.json"]]) {
            return fail("first launch files");
        }
        if (!HACatalogIsComplete()) {
            return fail("catalog filled");
        }

        if (!HASaveUser(@{
                @"name" : @"bootstrap_user",
                @"gender" : @"female",
                @"age" : @28,
                @"height" : @165,
                @"weight" : @60,
                @"activity_level" : @"moderate",
                @"goal" : @"maintain",
                @"diet_type" : @"",
            },
                        &error)) {
            return fail("save user");
        }
        if (!HAAddMeal(@{
                @"name" : @"Тестовый обед",
                @"meal_type" : @"lunch",
                @"amount" : @100,
                @"calories" : @200,
                @"protein" : @10,
                @"fat" : @5,
                @"carbs" : @20,
            },
                       HATodayString(), &error)) {
            return fail("save meal");
        }

        NSDictionary *recipe = HARecipes(@"Индейка на пару с брокколи").firstObject;
        NSString *marker = @"МАРКЕР КАТАЛОГА НЕ ПЕРЕЗАПИСЫВАТЬ ПРИ ПОВТОРНОМ ЗАПУСКЕ";
        if (recipe[@"name"] == nil) {
            return fail("sample recipe missing");
        }
        HACatalogUpsertRecipe(@{
            @"name" : recipe[@"name"],
            @"details" : recipe[@"details"] ?: @"",
            @"category" : recipe[@"category"] ?: @"dinner",
            @"prep_time" : recipe[@"prep_time"] ?: @30,
            @"calories" : recipe[@"calories"] ?: @280,
            @"protein" : recipe[@"protein"] ?: @40,
            @"fat" : recipe[@"fat"] ?: @8,
            @"carbs" : recipe[@"carbs"] ?: @8,
            @"ingredients" : recipe[@"ingredients"] ?: @"[]",
            @"instructions" : marker,
            @"suitable_diets" : recipe[@"suitable_diets"] ?: @"[]",
        });
        NSDictionary *marked = HARecipes(@"Индейка на пару с брокколи").firstObject;
        if (![marked[@"instructions"] isEqualToString:marker]) {
            std::fprintf(stderr, "marker now: %s\n", [marked[@"instructions"] UTF8String] ?: "");
            return fail("marker not saved");
        }
        if (!HACatalogIsComplete()) {
            return fail("marker made catalog incomplete");
        }
        HACloseDatabase();

        error = nil;
        if (!HAPrepareLocalFiles(nil, &error)) {
            return fail("second prepare");
        }
        if (![HALoadUser()[@"name"] isEqualToString:@"bootstrap_user"]) {
            return fail("profile kept");
        }
        if (HAMealsOnDay(HATodayString()).count != 1) {
            return fail("diary kept");
        }
        NSDictionary *kept = HARecipes(@"Индейка на пару с брокколи").firstObject;
        if (![kept[@"instructions"] isEqualToString:marker]) {
            return fail("full catalog rewritten");
        }

        HACatalogUpsertRecipe(@{
            @"name" : recipe[@"name"],
            @"details" : recipe[@"description"] ?: @"",
            @"category" : recipe[@"category"] ?: @"dinner",
            @"prep_time" : recipe[@"prep_time"] ?: @30,
            @"calories" : recipe[@"calories"] ?: @280,
            @"protein" : recipe[@"protein"] ?: @40,
            @"fat" : recipe[@"fat"] ?: @8,
            @"carbs" : recipe[@"carbs"] ?: @8,
            @"ingredients" : recipe[@"ingredients"] ?: @"[]",
            @"instructions" : @"коротко",
            @"suitable_diets" : recipe[@"suitable_diets"] ?: @"[]",
        });
        if (HACatalogIsComplete()) {
            return fail("short recipe still complete");
        }
        HAEnsureCatalog();
        if (!HACatalogIsComplete()) {
            return fail("empty catalog filled");
        }
        HACloseDatabase();

        NSString *runtime = [root stringByAppendingPathComponent:@"runtime/ollama/ollama"];
        [@"not-ollama" writeToFile:runtime atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chmod(runtime.fileSystemRepresentation, 0644);
        if (HARuntimeFilesOK()) {
            return fail("non executable ollama accepted");
        }
        [fm removeItemAtPath:runtime error:nil];
        if (HARuntimeFilesOK()) {
            return fail("missing ollama accepted");
        }

        NSString *broken = [root stringByAppendingPathComponent:@"database/healthai.db"];
        [@"это не sqlite" writeToFile:broken atomically:YES encoding:NSUTF8StringEncoding error:nil];
        error = nil;
        if (HAOpenDatabase(broken, &error) || HADatabaseIntegrityOK(broken, nil)) {
            return fail("corrupt database accepted");
        }
        NSString *stillBroken = [NSString stringWithContentsOfFile:broken encoding:NSUTF8StringEncoding error:nil];
        if (![stillBroken isEqualToString:@"это не sqlite"]) {
            return fail("corrupt database overwritten");
        }

        NSString *legacy = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_legacy_test"];
        NSString *dest = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_migrate_test"];
        [fm removeItemAtPath:legacy error:nil];
        [fm removeItemAtPath:dest error:nil];
        [fm createDirectoryAtPath:[legacy stringByAppendingPathComponent:@"database"]
      withIntermediateDirectories:YES
                       attributes:nil
                            error:nil];
        [@"legacy-db" writeToFile:[legacy stringByAppendingPathComponent:@"database/healthai.db"]
                       atomically:YES
                         encoding:NSUTF8StringEncoding
                            error:nil];
        [fm createDirectoryAtPath:[legacy stringByAppendingPathComponent:@"notifications"]
      withIntermediateDirectories:YES
                       attributes:nil
                            error:nil];
        [@"{\"enabled\":false}" writeToFile:[legacy stringByAppendingPathComponent:@"notifications/config.json"]
                                atomically:YES
                                  encoding:NSUTF8StringEncoding
                                     error:nil];
        [@"USDA_API_KEY=old" writeToFile:[legacy stringByAppendingPathComponent:@"settings.env"]
                              atomically:YES
                                encoding:NSUTF8StringEncoding
                                   error:nil];
        [fm createDirectoryAtPath:[legacy stringByAppendingPathComponent:@"models/ollama"]
      withIntermediateDirectories:YES
                       attributes:nil
                            error:nil];
        [@"weights" writeToFile:[legacy stringByAppendingPathComponent:@"models/ollama/keep.txt"]
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:nil];
        if (!HAMigrateLegacyRoot(legacy, dest)) {
            return fail("migrate");
        }
        if (![fm fileExistsAtPath:[dest stringByAppendingPathComponent:@"database/healthai.db"]] ||
            ![fm fileExistsAtPath:[dest stringByAppendingPathComponent:@"settings.env"]] ||
            [fm fileExistsAtPath:[dest stringByAppendingPathComponent:@"models/ollama/keep.txt"]]) {
            return fail("migrate contents");
        }
        if (![fm fileExistsAtPath:[legacy stringByAppendingPathComponent:@"database/healthai.db"]]) {
            return fail("legacy deleted");
        }

        std::printf("bootstrap ok\n");
        return 0;
    }
}

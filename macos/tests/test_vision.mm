#import <Foundation/Foundation.h>
#import "HADatabase.hpp"
#import "HAPaths.hpp"
#import "HAVision.hpp"

#include <stdlib.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "usage: test_vision image\n");
            return 2;
        }
        if (NSProcessInfo.processInfo.environment[@"HEALTHAI_ROOT"].length == 0) {
            NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_vision_test"];
            setenv("HEALTHAI_ROOT", root.UTF8String, 1);
        }
        NSError *error = nil;
        if (!HAOpenDatabase(HADatabasePath(), &error)) {
            fprintf(stderr, "db error\n");
            return 1;
        }
        NSString *path = [NSString stringWithUTF8String:argv[1]];
        NSDictionary *result = HAClassifyFoodPhoto(path, &error);
        if (!result) {
            fprintf(stderr, "vision error: %s\n", error.localizedDescription.UTF8String);
            return 1;
        }
        printf("%s | %s | %.0f kcal | %.2f\n",
               [result[@"name"] UTF8String],
               [result[@"label"] UTF8String] ?: "",
               [result[@"calories"] doubleValue],
               [result[@"confidence"] doubleValue]);
        HACloseDatabase();
    }
    return 0;
}

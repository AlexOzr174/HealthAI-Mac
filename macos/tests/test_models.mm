#import "HAModels.hpp"
#import "HAPaths.hpp"

#include <cstdio>
#include <cstdlib>

int main(void) {
    @autoreleasepool {
        if (NSProcessInfo.processInfo.environment[@"HEALTHAI_ROOT"].length == 0) {
            NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_models_test"];
            setenv("HEALTHAI_ROOT", root.UTF8String, 1);
        }
        NSError *error = nil;
        BOOL ok = HAEnsureModels(^(NSInteger percent, NSString *message) {
            std::printf("%ld %s\n", (long)percent, message.UTF8String ?: "");
            std::fflush(stdout);
        }, &error);
        NSDictionary *check = HAVerifyModels();
        std::printf("%s\n", [check[@"message"] UTF8String]);
        if (!ok || ![check[@"ok"] boolValue]) {
            std::fprintf(stderr, "models failed: %s\n", error.localizedDescription.UTF8String ?: "");
            HAStopModels();
            return 1;
        }
        std::printf("models ok\n");
        HAStopModels();
        return 0;
    }
}

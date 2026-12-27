#import "HAPaths.hpp"

#import <Security/Security.h>

// Эти функции есть в Security.framework, но не объявлены в публичных заголовках SDK.
extern "C" {
Boolean SecTranslocateIsTranslocatedURL(CFURLRef path, bool *isTranslocated, CFErrorRef _Nullable * _Nullable error);
CFURLRef _Nullable SecTranslocateCreateOriginalPathForURL(CFURLRef translocatedPath, CFErrorRef _Nullable * _Nullable error);
}

static BOOL HAIsApplicationsFolder(NSString *path) {
    NSString *standard = path.stringByStandardizingPath;
    if ([standard isEqualToString:@"/Applications"]) {
        return YES;
    }
    NSString *homeApps = [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"].stringByStandardizingPath;
    return [standard isEqualToString:homeApps];
}

static BOOL HAHasLegacyDatabase(NSString *path) {
    if (path.length == 0 || HAIsApplicationsFolder(path)) {
        return NO;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:path isDirectory:&isDir] || !isDir) {
        return NO;
    }
    return [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"database/healthai.db"]];
}

static NSString *HAOriginalBundlePath(void) {
    NSURL *url = NSBundle.mainBundle.bundleURL;
    if (!url) {
        return NSBundle.mainBundle.bundlePath;
    }
    bool translocated = false;
    if (SecTranslocateIsTranslocatedURL((__bridge CFURLRef)url, &translocated, NULL) && translocated) {
        CFURLRef original = SecTranslocateCreateOriginalPathForURL((__bridge CFURLRef)url, NULL);
        if (original) {
            url = CFBridgingRelease(original);
        }
    }
    return url.path ?: NSBundle.mainBundle.bundlePath;
}

static NSString *HAApplicationSupportRoot(void) {
    NSArray<NSURL *> *urls = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                                 inDomains:NSUserDomainMask];
    return [urls.firstObject.path stringByAppendingPathComponent:@"HealthAI"];
}

static NSString *HAFindLegacyRoot(void) {
    NSString *bundlePath = HAOriginalBundlePath();
    NSString *parent = bundlePath.stringByDeletingLastPathComponent;
    if (HAHasLegacyDatabase(parent)) {
        return parent;
    }

    NSString *dir = bundlePath;
    for (int i = 0; i < 10 && dir.length > 1; ++i) {
        if (HAHasLegacyDatabase(dir)) {
            return dir;
        }
        dir = dir.stringByDeletingLastPathComponent;
    }

    NSString *cwd = NSFileManager.defaultManager.currentDirectoryPath;
    if (HAHasLegacyDatabase(cwd)) {
        return cwd;
    }
    return nil;
}

static void HACopyItemIfMissing(NSString *source, NSString *dest) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:source] || [fm fileExistsAtPath:dest]) {
        return;
    }
    [fm createDirectoryAtPath:dest.stringByDeletingLastPathComponent
  withIntermediateDirectories:YES
                   attributes:nil
                        error:nil];
    [fm copyItemAtPath:source toPath:dest error:nil];
}

BOOL HAMigrateLegacyRoot(NSString *legacyRoot, NSString *destRoot) {
    if (legacyRoot.length == 0 || destRoot.length == 0) {
        return NO;
    }
    if ([legacyRoot.stringByStandardizingPath isEqualToString:destRoot.stringByStandardizingPath]) {
        return NO;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *destDB = [destRoot stringByAppendingPathComponent:@"database/healthai.db"];
    NSString *legacyDB = [legacyRoot stringByAppendingPathComponent:@"database/healthai.db"];
    if ([fm fileExistsAtPath:destDB] || ![fm fileExistsAtPath:legacyDB]) {
        return NO;
    }

    [fm createDirectoryAtPath:destRoot withIntermediateDirectories:YES attributes:nil error:nil];
    HACopyItemIfMissing([legacyRoot stringByAppendingPathComponent:@"database"],
                        [destRoot stringByAppendingPathComponent:@"database"]);
    HACopyItemIfMissing([legacyRoot stringByAppendingPathComponent:@"notifications"],
                        [destRoot stringByAppendingPathComponent:@"notifications"]);
    HACopyItemIfMissing([legacyRoot stringByAppendingPathComponent:@"settings.env"],
                        [destRoot stringByAppendingPathComponent:@"settings.env"]);
    return [fm fileExistsAtPath:destDB];
}

BOOL HAMigrateLegacyDataIfNeeded(void) {
    if (NSProcessInfo.processInfo.environment[@"HEALTHAI_ROOT"].length > 0) {
        return NO;
    }
    return HAMigrateLegacyRoot(HAFindLegacyRoot(), HAApplicationSupportRoot());
}

NSString *HAProjectRoot(void) {
    static NSString *cached = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *env = NSProcessInfo.processInfo.environment[@"HEALTHAI_ROOT"];
        NSString *root = env.length > 0 ? env : HAApplicationSupportRoot();
        if (env.length == 0) {
            HAMigrateLegacyDataIfNeeded();
        }
        [NSFileManager.defaultManager createDirectoryAtPath:root
                                withIntermediateDirectories:YES
                                                 attributes:nil
                                                      error:nil];
        cached = root;
    });
    return cached;
}

NSString *HADatabasePath(void) {
    return [HAProjectRoot() stringByAppendingPathComponent:@"database/healthai.db"];
}

NSString *HAModelsDir(void) {
    return [HAProjectRoot() stringByAppendingPathComponent:@"models"];
}

NSString *HARuntimeDir(void) {
    return [HAProjectRoot() stringByAppendingPathComponent:@"runtime/ollama"];
}

NSString *HANotificationsDir(void) {
    return [HAProjectRoot() stringByAppendingPathComponent:@"notifications"];
}

NSString *HASettingsPath(void) {
    return [HAProjectRoot() stringByAppendingPathComponent:@"settings.env"];
}

NSString *HATodayString(void) {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    return [fmt stringFromDate:NSDate.date];
}

NSString *HANowString(void) {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    return [fmt stringFromDate:NSDate.date];
}

NSString *HAWeekStartString(void) {
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.firstWeekday = 2;
    NSDate *start = nil;
    [cal rangeOfUnit:NSCalendarUnitWeekOfYear startDate:&start interval:NULL forDate:NSDate.date];
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    return [fmt stringFromDate:start ?: NSDate.date];
}

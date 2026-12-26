#import "HAPaths.hpp"

static BOOL HALooksLikeRoot(NSString *path) {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    NSString *dbDir = [path stringByAppendingPathComponent:@"database"];
    if (![fm fileExistsAtPath:dbDir isDirectory:&isDir] || !isDir) {
        return NO;
    }
    return [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"main.py"]] ||
           [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"macos"]] ||
           [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"CMakeLists.txt"]] ||
           [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"HealthAI.native"]] ||
           [fm fileExistsAtPath:[path stringByAppendingPathComponent:@"HealthAI.app"]];
}

NSString *HAProjectRoot(void) {
    NSString *env = NSProcessInfo.processInfo.environment[@"HEALTHAI_ROOT"];
    if (env.length > 0) {
        [NSFileManager.defaultManager createDirectoryAtPath:[env stringByAppendingPathComponent:@"database"]
                               withIntermediateDirectories:YES
                                                attributes:nil
                                                     error:nil];
        return env;
    }

    NSString *dir = NSBundle.mainBundle.executablePath.stringByDeletingLastPathComponent;
    for (int i = 0; i < 10 && dir.length > 1; ++i) {
        if (HALooksLikeRoot(dir)) {
            return dir;
        }
        dir = dir.stringByDeletingLastPathComponent;
    }

    NSString *cwd = NSFileManager.defaultManager.currentDirectoryPath;
    if (HALooksLikeRoot(cwd)) {
        return cwd;
    }

    NSArray<NSURL *> *urls = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                                 inDomains:NSUserDomainMask];
    NSString *support = [urls.firstObject.path stringByAppendingPathComponent:@"HealthAI"];
    [NSFileManager.defaultManager createDirectoryAtPath:[support stringByAppendingPathComponent:@"database"]
                           withIntermediateDirectories:YES
                                            attributes:nil
                                                 error:nil];
    return support;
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

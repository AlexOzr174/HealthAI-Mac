#import "HABootstrap.hpp"
#import "HACatalog.hpp"
#import "HADatabase.hpp"
#import "HAModules.hpp"
#import "HAPaths.hpp"
#import "HAVision.hpp"

static void HAProgress(HAModelProgress progress, NSInteger percent, NSString *message) {
    if (progress) {
        progress(percent, message);
    }
}

static BOOL HAEnsureDirectory(NSString *path, BOOL *created) {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if ([fm fileExistsAtPath:path isDirectory:&isDir] && isDir) {
        return YES;
    }
    if (created) {
        *created = YES;
    }
    return [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
}

NSDictionary *HAInspectWorkspace(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL dbExists = [fm fileExistsAtPath:HADatabasePath()];
    NSError *dbError = nil;
    BOOL dbOK = HADatabaseIntegrityOK(HADatabasePath(), &dbError);
    BOOL runtimeOK = HARuntimeFilesOK();
    BOOL modelFiles = HAChatModelFilesPresent();
    NSMutableArray *missing = [NSMutableArray array];
    if (![fm fileExistsAtPath:[HAProjectRoot() stringByAppendingPathComponent:@"database"]]) {
        [missing addObject:@"database"];
    }
    if (!dbExists) {
        [missing addObject:@"database/healthai.db"];
    }
    if (![fm fileExistsAtPath:HANotificationsDir()]) {
        [missing addObject:@"notifications"];
    }
    if (!runtimeOK) {
        [missing addObject:@"runtime/ollama/ollama"];
    }
    if (!modelFiles) {
        [missing addObject:@"models/ollama/qwen2.5:3b"];
    }
    return @{
        @"database_exists" : @(dbExists),
        @"database_ok" : @(dbOK),
        @"runtime_ok" : @(runtimeOK),
        @"model_files" : @(modelFiles),
        @"missing" : missing,
        @"message" : dbOK ? @"Проверка файлов завершена" : (dbError.localizedDescription ?: @"База данных повреждена"),
    };
}

BOOL HAPrepareLocalFiles(HAModelProgress progress, NSError **error) {
    HAProgress(progress, 2, @"Проверяю файлы приложения...");
    HAMigrateLegacyDataIfNeeded();

    BOOL created = NO;
    NSArray *dirs = @[
        [HAProjectRoot() stringByAppendingPathComponent:@"database"],
        [HAModelsDir() stringByAppendingPathComponent:@"ollama"],
        HARuntimeDir(),
        HANotificationsDir(),
    ];
    for (NSString *dir in dirs) {
        if (!HAEnsureDirectory(dir, &created)) {
            if (error) {
                *error = [NSError errorWithDomain:@"HealthAI.Bootstrap"
                                             code:1
                                         userInfo:@{NSLocalizedDescriptionKey : @"Не удалось создать рабочие папки"}];
            }
            return NO;
        }
    }

    NSString *config = [HANotificationsDir() stringByAppendingPathComponent:@"config.json"];
    if (![NSFileManager.defaultManager fileExistsAtPath:config]) {
        created = YES;
        HASaveNotificationConfig(HANotificationConfig());
    }
    if (![NSFileManager.defaultManager fileExistsAtPath:HASettingsPath()]) {
        created = YES;
        [@"" writeToFile:HASettingsPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }

    BOOL dbExists = [NSFileManager.defaultManager fileExistsAtPath:HADatabasePath()];
    if (dbExists) {
        HAProgress(progress, 8, @"Проверяю базу данных...");
        if (!HADatabaseIntegrityOK(HADatabasePath(), error)) {
            return NO;
        }
    } else {
        created = YES;
        HAProgress(progress, 10, @"Создаю недостающую базу данных...");
    }

    if (created) {
        HAProgress(progress, 14, @"Создаю недостающие файлы...");
    } else {
        HAProgress(progress, 14, @"Нужные файлы на месте");
    }

    if (!HAOpenDatabase(HADatabasePath(), error)) {
        return NO;
    }
    if (!HADatabaseTablesPresent()) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Bootstrap"
                                         code:2
                                     userInfo:@{NSLocalizedDescriptionKey : @"В базе нет обязательных таблиц. Дневник не изменён."}];
        }
        return NO;
    }
    if (!HACatalogIsComplete()) {
        HAProgress(progress, 18, @"Дополняю каталог продуктов и рецептов...");
        HAEnsureCatalog();
    }
    if (HAProducts(@"").count == 0 || HARecipes(@"").count == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Bootstrap"
                                         code:3
                                     userInfo:@{NSLocalizedDescriptionKey : @"Каталог продуктов пуст"}];
        }
        return NO;
    }
    HAProgress(progress, 22, created ? @"Недостающие файлы созданы" : @"Целостность файлов в порядке");
    return YES;
}

BOOL HAPrepareWorkspace(HAModelProgress progress, NSError **error) {
    if (!HAPrepareLocalFiles(progress, error)) {
        return NO;
    }
    if ([NSProcessInfo.processInfo.environment[@"HEALTHAI_SKIP_MODEL_BOOTSTRAP"] isEqualToString:@"1"]) {
        HAProgress(progress, 100, @"Проверка файлов завершена");
        return YES;
    }
    NSDictionary *inspect = HAInspectWorkspace();
    if (![inspect[@"runtime_ok"] boolValue] || ![inspect[@"model_files"] boolValue]) {
        HAProgress(progress, 24, @"Скачиваю модели...");
    } else {
        HAProgress(progress, 24, @"Проверяю модели...");
    }
    return HAEnsureModels(progress, error);
}

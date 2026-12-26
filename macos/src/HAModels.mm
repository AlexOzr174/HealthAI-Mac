#import "HAModels.hpp"
#import "HAPaths.hpp"
#import "HAVision.hpp"

#import <AppKit/AppKit.h>
#import <Vision/Vision.h>

static NSTask *gServeTask = nil;
static BOOL gStartedByApp = NO;

static void HAProgress(HAModelProgress progress, NSInteger percent, NSString *message) {
    if (progress) {
        progress(percent, message);
    }
}

static NSString *HAOllamaBinary(void) {
    NSArray *candidates = @[
        [HARuntimeDir() stringByAppendingPathComponent:@"ollama"],
        [HARuntimeDir() stringByAppendingPathComponent:@"extract/ollama"],
    ];
    for (NSString *path in candidates) {
        if ([NSFileManager.defaultManager isExecutableFileAtPath:path]) {
            return path;
        }
    }
    NSString *which = @"/opt/homebrew/bin/ollama";
    if ([NSFileManager.defaultManager isExecutableFileAtPath:which]) {
        return which;
    }
    return nil;
}

static BOOL HAHttpOK(NSString *urlString) {
    NSURL *url = [NSURL URLWithString:urlString];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 2;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                                         NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
                                         ok = error == nil && http.statusCode == 200;
                                         dispatch_semaphore_signal(sem);
                                     }] resume];
    dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
    return ok;
}

static NSDictionary *HAHttpJSON(NSString *urlString, NSString *method, NSDictionary *body, NSTimeInterval timeout) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]];
    request.HTTPMethod = method;
    request.timeoutInterval = timeout;
    [request setValue:@"HealthAI/1.0.0" forHTTPHeaderField:@"User-Agent"];
    if (body) {
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSData *data = nil;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *taskData, NSURLResponse *response, NSError *error) {
                                         data = taskData;
                                         dispatch_semaphore_signal(sem);
                                     }] resume];
    dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
    if (!data) {
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [json isKindOfClass:NSDictionary.class] ? json : nil;
}

static BOOL HAModelPresent(NSString *model) {
    NSDictionary *json = HAHttpJSON(@"http://127.0.0.1:11435/api/tags", @"GET", nil, 5);
    for (NSDictionary *item in json[@"models"]) {
        NSString *name = item[@"name"] ?: @"";
        if ([name isEqualToString:model] || [name hasPrefix:[model stringByAppendingString:@":"]] ||
            [model hasPrefix:[[name componentsSeparatedByString:@":"] firstObject]]) {
            return YES;
        }
    }
    return NO;
}

static BOOL HADownload(NSString *urlString, NSString *dest, HAModelProgress progress, NSInteger from, NSInteger to, NSError **error) {
    [NSFileManager.defaultManager createDirectoryAtPath:dest.stringByDeletingLastPathComponent
                           withIntermediateDirectories:YES
                                            attributes:nil
                                                 error:nil];
    NSURL *url = [NSURL URLWithString:urlString];
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSError *taskError = nil;
    __block NSURL *tempURL = nil;
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession]
        downloadTaskWithURL:url
          completionHandler:^(NSURL *location, NSURLResponse *response, NSError *err) {
              taskError = err;
              if (location) {
                  NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
                  [NSFileManager.defaultManager copyItemAtURL:location toURL:[NSURL fileURLWithPath:tmp] error:nil];
                  tempURL = [NSURL fileURLWithPath:tmp];
              }
              dispatch_semaphore_signal(sem);
          }];
    [task resume];
    while (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 200 * NSEC_PER_MSEC)) != 0) {
        if (task.countOfBytesExpectedToReceive > 0) {
            double frac = (double)task.countOfBytesReceived / (double)task.countOfBytesExpectedToReceive;
            HAProgress(progress, from + (NSInteger)((to - from) * frac),
                       [NSString stringWithFormat:@"Скачивание %@: %d%%", dest.lastPathComponent, (int)(frac * 100)]);
        }
    }
    if (taskError || !tempURL) {
        if (error) {
            *error = taskError ?: [NSError errorWithDomain:@"HealthAI.Models" code:1 userInfo:@{NSLocalizedDescriptionKey : @"Не удалось скачать файл"}];
        }
        return NO;
    }
    [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
    if (![NSFileManager.defaultManager moveItemAtURL:tempURL toURL:[NSURL fileURLWithPath:dest] error:error]) {
        return NO;
    }
    return YES;
}

static NSString *HAFindBinary(NSString *root) {
    NSDirectoryEnumerator *enumerator = [NSFileManager.defaultManager enumeratorAtPath:root];
    for (NSString *rel in enumerator) {
        if ([rel.lastPathComponent isEqualToString:@"ollama"]) {
            NSString *full = [root stringByAppendingPathComponent:rel];
            BOOL isDir = NO;
            if ([NSFileManager.defaultManager fileExistsAtPath:full isDirectory:&isDir] && !isDir) {
                return full;
            }
        }
    }
    return nil;
}

static BOOL HAEnsureBinary(HAModelProgress progress, NSError **error) {
    if (HAOllamaBinary()) {
        HAProgress(progress, 18, @"Ollama уже есть в каталоге приложения");
        return YES;
    }
    HAProgress(progress, 5, @"Скачивание портативного Ollama...");
    NSString *archive = [HARuntimeDir() stringByAppendingPathComponent:@"ollama-darwin.tgz"];
    NSString *url = @"https://github.com/ollama/ollama/releases/download/v0.40.26/ollama-darwin.tgz";
    if (!HADownload(url, archive, progress, 5, 16, error)) {
        return NO;
    }
    HAProgress(progress, 16, @"Распаковка Ollama...");
    NSTask *tar = [[NSTask alloc] init];
    tar.launchPath = @"/usr/bin/tar";
    tar.arguments = @[ @"-xzf", archive, @"-C", HARuntimeDir() ];
    [tar launch];
    [tar waitUntilExit];
    NSString *found = HAFindBinary(HARuntimeDir());
    if (!found) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Models" code:2 userInfo:@{NSLocalizedDescriptionKey : @"В архиве Ollama нет исполняемого файла"}];
        }
        return NO;
    }
    NSString *dest = [HARuntimeDir() stringByAppendingPathComponent:@"ollama"];
    if (![found isEqualToString:dest]) {
        [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
        [NSFileManager.defaultManager copyItemAtPath:found toPath:dest error:nil];
    }
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions : @0755} ofItemAtPath:dest error:nil];
    HAProgress(progress, 20, @"Портативный Ollama готов");
    return YES;
}

static BOOL HAStartServer(HAModelProgress progress, NSError **error) {
    if (HAHttpOK(@"http://127.0.0.1:11435/api/tags")) {
        HAProgress(progress, 35, @"Сервер моделей уже запущен");
        return YES;
    }
    NSString *binary = HAOllamaBinary();
    if (!binary) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Models" code:3 userInfo:@{NSLocalizedDescriptionKey : @"Не найден Ollama"}];
        }
        return NO;
    }
    [NSFileManager.defaultManager createDirectoryAtPath:[HAModelsDir() stringByAppendingPathComponent:@"ollama"]
                           withIntermediateDirectories:YES
                                            attributes:nil
                                                 error:nil];
    NSString *logPath = [HAModelsDir() stringByAppendingPathComponent:@"ollama-serve.log"];
    [NSFileManager.defaultManager createFileAtPath:logPath contents:nil attributes:nil];
    NSFileHandle *log = [NSFileHandle fileHandleForWritingAtPath:logPath];
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = binary;
    task.arguments = @[ @"serve" ];
    task.currentDirectoryPath = binary.stringByDeletingLastPathComponent;
    NSMutableDictionary *env = [NSProcessInfo.processInfo.environment mutableCopy];
    env[@"OLLAMA_MODELS"] = [HAModelsDir() stringByAppendingPathComponent:@"ollama"];
    env[@"OLLAMA_HOST"] = @"127.0.0.1:11435";
    env[@"DYLD_LIBRARY_PATH"] = HARuntimeDir();
    task.environment = env;
    task.standardOutput = log;
    task.standardError = log;
    HAProgress(progress, 28, @"Запуск сервера моделей...");
    [task launch];
    gServeTask = task;
    gStartedByApp = YES;
    for (int i = 0; i < 40; ++i) {
        if (HAHttpOK(@"http://127.0.0.1:11435/api/tags")) {
            HAProgress(progress, 38, @"Сервер моделей готов");
            return YES;
        }
        if (!task.isRunning) {
            break;
        }
        [NSThread sleepForTimeInterval:0.5];
    }
    if (error) {
        *error = [NSError errorWithDomain:@"HealthAI.Models" code:4 userInfo:@{NSLocalizedDescriptionKey : @"Сервер моделей не ответил на порту 11435"}];
    }
    return NO;
}

static BOOL HAPullModel(HAModelProgress progress, NSError **error) {
    if (HAModelPresent(@"qwen2.5:3b")) {
        HAProgress(progress, 75, @"Модель qwen2.5:3b уже загружена");
        return YES;
    }
    HAProgress(progress, 40, @"Загрузка модели qwen2.5:3b...");
    NSDictionary *json = HAHttpJSON(@"http://127.0.0.1:11435/api/pull", @"POST",
                                    @{@"model" : @"qwen2.5:3b", @"stream" : @NO}, 600);
    if (!HAModelPresent(@"qwen2.5:3b")) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Models"
                                         code:5
                                     userInfo:@{NSLocalizedDescriptionKey : json[@"error"] ?: @"Модель qwen2.5:3b не появилась после загрузки"}];
        }
        return NO;
    }
    HAProgress(progress, 78, @"Модель qwen2.5:3b готова");
    return YES;
}

static BOOL HAVerifyVision(NSError **error) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"healthai_vision_probe.png"];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(64, 64)];
    [image lockFocus];
    [[NSColor yellowColor] setFill];
    NSRectFill(NSMakeRect(0, 0, 64, 64));
    [image unlockFocus];
    NSData *tiff = image.TIFFRepresentation;
    NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    [png writeToFile:path atomically:YES];
    VNClassifyImageRequest *request = [[VNClassifyImageRequest alloc] init];
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithURL:[NSURL fileURLWithPath:path] options:@{}];
    NSError *visionError = nil;
    BOOL ok = [handler performRequests:@[ request ] error:&visionError];
    if (!ok && error) {
        *error = visionError;
    }
    return ok;
}

NSDictionary *HAVerifyModels(void) {
    NSString *binary = HAOllamaBinary();
    BOOL arm = NO;
    if (binary) {
        NSTask *task = [[NSTask alloc] init];
        task.launchPath = @"/usr/bin/file";
        task.arguments = @[ binary ];
        NSPipe *pipe = [NSPipe pipe];
        task.standardOutput = pipe;
        [task launch];
        [task waitUntilExit];
        NSString *out = [[NSString alloc] initWithData:[pipe.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding];
        arm = [out containsString:@"arm64"];
    }
    BOOL server = HAHttpOK(@"http://127.0.0.1:11435/api/tags");
    BOOL model = server && HAModelPresent(@"qwen2.5:3b");
    NSError *visionError = nil;
    BOOL vision = HAVerifyVision(&visionError);
    BOOL ok = binary && arm && server && model && vision;
    NSString *message = ok ? @"Модели проверены: Ollama arm64, qwen2.5:3b и Vision готовы."
                           : [NSString stringWithFormat:@"Проверка моделей: Ollama %@, arm64 %@, сервер %@, qwen %@, Vision %@.",
                                                        binary ? @"есть" : @"нет",
                                                        arm ? @"да" : @"нет",
                                                        server ? @"да" : @"нет",
                                                        model ? @"да" : @"нет",
                                                        vision ? @"да" : @"нет"];
    return @{
        @"ok" : @(ok),
        @"binary" : @(binary != nil),
        @"arm64" : @(arm),
        @"server" : @(server),
        @"chat_model" : @(model),
        @"vision" : @(vision),
        @"message" : message,
    };
}

BOOL HAEnsureModels(HAModelProgress progress, NSError **error) {
    if (([NSProcessInfo.processInfo.environment[@"HEALTHAI_SKIP_MODEL_BOOTSTRAP"] isEqualToString:@"1"])) {
        HAProgress(progress, 100, @"Подготовка моделей пропущена");
        return YES;
    }
    HAProgress(progress, 1, @"Проверка моделей приложения...");
    if (!HAEnsureBinary(progress, error)) {
        return NO;
    }
    if (!HAStartServer(progress, error)) {
        return NO;
    }
    if (!HAPullModel(progress, error)) {
        return NO;
    }
    HAProgress(progress, 88, @"Проверка Vision на этом Mac...");
    if (!HAVerifyVision(error)) {
        return NO;
    }
    NSDictionary *check = HAVerifyModels();
    HAProgress(progress, 100, check[@"message"]);
    return [check[@"ok"] boolValue];
}

void HAStopModels(void) {
    if (!gStartedByApp || !gServeTask) {
        return;
    }
    if (gServeTask.isRunning) {
        [gServeTask terminate];
    }
    gServeTask = nil;
    gStartedByApp = NO;
}

BOOL HAModelsReady(void) {
    return [HAVerifyModels()[@"ok"] boolValue];
}

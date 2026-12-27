#import "HAModels.hpp"
#import "HAPaths.hpp"
#import "HAVision.hpp"

#import <AppKit/AppKit.h>
#import <Vision/Vision.h>

#include <sys/stat.h>

static NSTask *gServeTask = nil;
static BOOL gStartedByApp = NO;

static void HAProgress(HAModelProgress progress, NSInteger percent, NSString *message) {
    if (progress) {
        progress(percent, message);
    }
}

static NSString *HAPortableOllamaPath(void) {
    return [HARuntimeDir() stringByAppendingPathComponent:@"ollama"];
}

static BOOL HABinaryIsArm64(NSString *path) {
    if (path.length == 0 || ![NSFileManager.defaultManager isExecutableFileAtPath:path]) {
        return NO;
    }
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/file";
    task.arguments = @[ path ];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSPipe pipe];
    [task launch];
    [task waitUntilExit];
    NSString *out = [[NSString alloc] initWithData:[pipe.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding];
    return [out containsString:@"arm64"];
}

static NSString *HAOllamaBinary(void) {
    NSString *path = HAPortableOllamaPath();
    if (HABinaryIsArm64(path)) {
        return path;
    }
    return nil;
}

BOOL HARuntimeFilesOK(void) {
    return HAOllamaBinary() != nil;
}

BOOL HAChatModelFilesPresent(void) {
    NSString *root = [HAModelsDir() stringByAppendingPathComponent:@"ollama"];
    NSArray *manifests = @[
        [root stringByAppendingPathComponent:@"manifests/registry.ollama.ai/library/qwen2.5/3b"],
        [root stringByAppendingPathComponent:@"manifests-v2/ollama.com/library/qwen2.5/3b"],
    ];
    BOOL hasManifest = NO;
    for (NSString *path in manifests) {
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) {
            hasManifest = YES;
            break;
        }
    }
    if (!hasManifest) {
        return NO;
    }
    NSString *blobs = [root stringByAppendingPathComponent:@"blobs"];
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:blobs error:nil]) {
        if ([name containsString:@"-partial"]) {
            continue;
        }
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:[blobs stringByAppendingPathComponent:name] error:nil];
        if ([attrs fileSize] > 100 * 1024 * 1024) {
            return YES;
        }
    }
    return NO;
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
    if (HARuntimeFilesOK()) {
        HAProgress(progress, 18, @"Ollama на месте");
        return YES;
    }
    NSString *existing = HAFindBinary(HARuntimeDir());
    if (existing && HABinaryIsArm64(existing)) {
        NSString *dest = HAPortableOllamaPath();
        if (![existing isEqualToString:dest]) {
            [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
            [NSFileManager.defaultManager copyItemAtPath:existing toPath:dest error:nil];
        }
        [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions : @0755} ofItemAtPath:dest error:nil];
        if (HARuntimeFilesOK()) {
            HAProgress(progress, 18, @"Ollama на месте");
            return YES;
        }
    }
    [NSFileManager.defaultManager removeItemAtPath:HAPortableOllamaPath() error:nil];
    HAProgress(progress, 5, @"Скачиваю портативный Ollama...");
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
    if (![NSFileManager.defaultManager fileExistsAtPath:logPath]) {
        [NSFileManager.defaultManager createFileAtPath:logPath contents:nil attributes:nil];
    }
    NSFileHandle *log = [NSFileHandle fileHandleForWritingAtPath:logPath];
    [log seekToEndOfFile];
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

static long long HAAllocatedFileBytes(NSString *path) {
    struct stat info;
    if (stat(path.fileSystemRepresentation, &info) != 0) {
        return 0;
    }
    return (long long)info.st_blocks * 512LL;
}

static long long HALocalChatDownloadBytes(void) {
    NSString *blobs = [[HAModelsDir() stringByAppendingPathComponent:@"ollama"] stringByAppendingPathComponent:@"blobs"];
    long long downloaded = 0;
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:blobs error:nil]) {
        if (![name hasPrefix:@"sha256-"] || [name containsString:@"-partial-"]) {
            continue;
        }
        NSString *path = [blobs stringByAppendingPathComponent:name];
        long long allocated = HAAllocatedFileBytes(path);
        if ([name hasSuffix:@"-partial"] || allocated > 50LL * 1024 * 1024) {
            downloaded += allocated;
        }
    }
    return downloaded;
}

static long long HALocalChatDownloadTotal(void) {
    NSString *blobs = [[HAModelsDir() stringByAppendingPathComponent:@"ollama"] stringByAppendingPathComponent:@"blobs"];
    long long total = 0;
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:blobs error:nil]) {
        if (![name hasPrefix:@"sha256-"] || [name containsString:@"-partial-"]) {
            continue;
        }
        NSString *path = [blobs stringByAppendingPathComponent:name];
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
        long long logical = [attrs fileSize];
        if ([name hasSuffix:@"-partial"] || logical > 50LL * 1024 * 1024) {
            total += logical;
        }
    }
    return total;
}

static NSString *HAFormatBytes(long long bytes) {
    if (bytes < 0) {
        bytes = 0;
    }
    if (bytes >= 1000000000LL) {
        return [NSString stringWithFormat:@"%.2f ГБ", bytes / 1000000000.0];
    }
    if (bytes >= 1000000LL) {
        return [NSString stringWithFormat:@"%.0f МБ", bytes / 1000000.0];
    }
    if (bytes >= 1000LL) {
        return [NSString stringWithFormat:@"%.0f КБ", bytes / 1000.0];
    }
    return [NSString stringWithFormat:@"%lld Б", bytes];
}

static const long long HA_MODEL_PULL_TOTAL_BYTES = 1929903008LL;

static NSInteger HAComputePullPercent(long long completed, long long total, NSInteger floorPercent) {
    if (total <= 0) {
        total = HA_MODEL_PULL_TOTAL_BYTES;
    }
    if (completed < 0) {
        completed = 0;
    }
    if (completed > total) {
        completed = total;
    }
    double fraction = total > 0 ? (double)completed / (double)total : 0.0;
    if (fraction < 0) {
        fraction = 0;
    }
    if (fraction > 1) {
        fraction = 1;
    }
    NSInteger percent = 40 + (NSInteger)(34.0 * fraction);
    return percent > floorPercent ? percent : floorPercent;
}

static NSString *HAModelPullProgressMessage(long long completed, long long total, BOOL resume) {
    if (total <= 0) {
        total = HALocalChatDownloadTotal();
    }
    if (total <= 0) {
        total = HA_MODEL_PULL_TOTAL_BYTES;
    }
    if (completed > total) {
        completed = total;
    }
    if (total > 0) {
        if (resume || completed > 0) {
            return [NSString stringWithFormat:@"Продолжаю загрузку: скачано %@ из %@",
                                              HAFormatBytes(completed), HAFormatBytes(total)];
        }
        return [NSString stringWithFormat:@"Скачано %@ из %@", HAFormatBytes(completed), HAFormatBytes(total)];
    }
    return resume ? @"Продолжаю загрузку модели qwen2.5:3b..." : @"Загрузка модели qwen2.5:3b...";
}

static void HAEmitDiskPullProgress(HAModelProgress progress, NSInteger *floorPercent, long long *floorCompleted, BOOL resume) {
    if (!floorPercent || !floorCompleted) {
        return;
    }
    long long downloaded = HALocalChatDownloadBytes();
    if (downloaded > *floorCompleted) {
        *floorCompleted = downloaded;
    }
    long long total = HALocalChatDownloadTotal();
    *floorPercent = HAComputePullPercent(*floorCompleted, total, *floorPercent);
    HAProgress(progress, *floorPercent, HAModelPullProgressMessage(*floorCompleted, total, resume));
}

static NSString *HAPullStatusText(NSString *status) {
    NSString *value = status.lowercaseString ?: @"";
    if ([value containsString:@"manifest"] && [value containsString:@"pull"]) {
        return @"Читаю описание модели...";
    }
    if ([value containsString:@"verifying"]) {
        return @"Проверяю скачанную модель...";
    }
    if ([value containsString:@"writing manifest"]) {
        return @"Сохраняю модель...";
    }
    if ([value containsString:@"removing"]) {
        return @"Убираю временные файлы...";
    }
    if ([value isEqualToString:@"success"]) {
        return @"Модель qwen2.5:3b готова";
    }
    return @"Загрузка модели qwen2.5:3b...";
}

@interface HAPullStream : NSObject <NSURLSessionDataDelegate>
@property(nonatomic, strong) NSMutableData *buffer;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *layers;
@property(nonatomic, copy) HAModelProgress progress;
@property(nonatomic, copy) NSString *lastStatus;
@property(nonatomic, copy) NSString *lastError;
@property(nonatomic, assign) BOOL sawSuccess;
@property(nonatomic, assign) NSInteger lastPercent;
@property(nonatomic, assign) long long lastCompleted;
@property(nonatomic, assign) NSInteger *floorPercent;
@property(nonatomic, assign) long long *floorCompleted;
@property(nonatomic, assign) NSInteger statusCode;
@property(nonatomic, strong) NSError *taskError;
@property(nonatomic, strong) dispatch_semaphore_t finished;
@end

@implementation HAPullStream

- (instancetype)init {
    self = [super init];
    if (self) {
        _buffer = [NSMutableData data];
        _layers = [NSMutableDictionary dictionary];
        _lastPercent = 40;
        _lastCompleted = -1;
    }
    return self;
}

- (void)publishProgress {
    long long total = 0;
    long long streamed = 0;
    for (NSArray<NSNumber *> *layer in self.layers.allValues) {
        total += layer.firstObject.longLongValue;
        streamed += layer.lastObject.longLongValue;
    }
    long long local = HALocalChatDownloadBytes();
    long long localTotal = HALocalChatDownloadTotal();
    if (localTotal > total) {
        total = localTotal;
    }
    long long completed = streamed > local ? streamed : local;
    NSInteger percent = self.lastPercent;
    NSString *message = HAPullStatusText(self.lastStatus);
    if (total > 0) {
        if (completed > total) {
            completed = total;
        }
        double fraction = (double)completed / (double)total;
        if (fraction < 0) {
            fraction = 0;
        }
        if (fraction > 1) {
            fraction = 1;
        }
        BOOL resume = local > streamed + 2 * 1024 * 1024 || (self.floorCompleted && *self.floorCompleted > 2 * 1024 * 1024);
        NSInteger floor = self.floorPercent ? *self.floorPercent : self.lastPercent;
        percent = HAComputePullPercent(completed, total, floor);
        message = HAModelPullProgressMessage(completed, total, resume);
    }
    if (percent < self.lastPercent) {
        percent = self.lastPercent;
    }
    if (self.floorPercent && percent > *self.floorPercent) {
        *self.floorPercent = percent;
    }
    if (self.floorCompleted && completed > *self.floorCompleted) {
        *self.floorCompleted = completed;
    }
    if (completed == self.lastCompleted && percent == self.lastPercent && total > 0) {
        return;
    }
    self.lastCompleted = completed;
    self.lastPercent = percent;
    HAProgress(self.progress, percent, message);
}

- (void)consumeLine:(NSData *)lineData {
    if (lineData.length == 0) {
        return;
    }
    id json = [NSJSONSerialization JSONObjectWithData:lineData options:0 error:nil];
    if (![json isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary *payload = json;
    NSString *errorText = payload[@"error"];
    if ([errorText isKindOfClass:NSString.class] && errorText.length) {
        self.lastError = errorText;
    }
    NSString *status = payload[@"status"];
    if ([status isKindOfClass:NSString.class] && status.length) {
        self.lastStatus = status;
        if ([status isEqualToString:@"success"]) {
            self.sawSuccess = YES;
        }
    }
    NSString *digest = payload[@"digest"];
    if ([digest isKindOfClass:NSString.class] && digest.length) {
        NSArray<NSNumber *> *previous = self.layers[digest];
        long long total = [payload[@"total"] longLongValue];
        long long completed = previous ? previous.lastObject.longLongValue : 0;
        if (payload[@"completed"] != nil) {
            completed = [payload[@"completed"] longLongValue];
        }
        if (total <= 0 && previous) {
            total = previous.firstObject.longLongValue;
        }
        if (total > 0) {
            if (completed > total) {
                completed = total;
            }
            self.layers[digest] = @[ @(total), @(completed) ];
        }
    }
    [self publishProgress];
}

- (void)consumeBuffer:(BOOL)flush {
    const char *bytes = (const char *)self.buffer.bytes;
    NSUInteger length = self.buffer.length;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < length; ++i) {
        if (bytes[i] == '\n') {
            [self consumeLine:[self.buffer subdataWithRange:NSMakeRange(start, i - start)]];
            start = i + 1;
        }
    }
    if (start > 0) {
        [self.buffer replaceBytesInRange:NSMakeRange(0, start) withBytes:NULL length:0];
    }
    if (flush && self.buffer.length) {
        [self consumeLine:self.buffer];
        [self.buffer setLength:0];
    }
}

- (void)URLSession:(NSURLSession *)session
              dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveResponse:(NSURLResponse *)response
     completionHandler:(void (^)(NSURLSessionResponseDisposition disposition))completionHandler {
    (void)session;
    (void)dataTask;
    self.statusCode = [(NSHTTPURLResponse *)response statusCode];
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    (void)session;
    (void)dataTask;
    [self.buffer appendData:data];
    [self consumeBuffer:NO];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session;
    (void)task;
    [self consumeBuffer:YES];
    self.taskError = error;
    if (self.finished) {
        dispatch_semaphore_signal(self.finished);
    }
}

@end

static BOOL HAPartialInfoOK(NSDictionary *info) {
    return [info isKindOfClass:NSDictionary.class] && info[@"N"] != nil && info[@"Offset"] != nil && info[@"Size"] != nil;
}

static void HARepairPartialDownloads(void) {
    NSString *blobs = [[HAModelsDir() stringByAppendingPathComponent:@"ollama"] stringByAppendingPathComponent:@"blobs"];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:blobs error:nil];
    NSMutableDictionary<NSString *, NSNumber *> *partSize = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *broken = [NSMutableArray array];
    for (NSString *name in names) {
        NSRange marker = [name rangeOfString:@"-partial-"];
        if (marker.location == NSNotFound) {
            continue;
        }
        NSString *prefix = [name substringToIndex:marker.location];
        NSString *path = [blobs stringByAppendingPathComponent:name];
        NSData *data = [NSData dataWithContentsOfFile:path];
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (HAPartialInfoOK(json)) {
            long long size = [json[@"Size"] longLongValue];
            if (size > 0 && partSize[prefix] == nil) {
                partSize[prefix] = @(size);
            }
        } else {
            [broken addObject:name];
        }
    }
    for (NSString *name in broken) {
        NSRange marker = [name rangeOfString:@"-partial-"];
        NSString *prefix = [name substringToIndex:marker.location];
        NSNumber *size = partSize[prefix];
        NSInteger part = [[name substringFromIndex:marker.location + marker.length] integerValue];
        if (size.longLongValue <= 0 || part < 0) {
            continue;
        }
        NSDictionary *info = @{
            @"N" : @(part),
            @"Offset" : @(part * size.longLongValue),
            @"Size" : size,
            @"Completed" : @0,
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:info options:0 error:nil];
        [data writeToFile:[blobs stringByAppendingPathComponent:name] atomically:YES];
    }
}

static BOOL HAPullModelStream(HAModelProgress progress, NSString **errorText, NSInteger *floorPercent, long long *floorCompleted) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:11435/api/pull"]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 3600;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/x-ndjson" forHTTPHeaderField:@"Accept"];
    [request setValue:@"HealthAI/1.0.0" forHTTPHeaderField:@"User-Agent"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"model" : @"qwen2.5:3b", @"stream" : @YES} options:0 error:nil];

    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 3600;
    config.timeoutIntervalForResource = 3600;
    HAPullStream *stream = [[HAPullStream alloc] init];
    stream.progress = progress;
    stream.floorPercent = floorPercent;
    stream.floorCompleted = floorCompleted;
    stream.lastPercent = floorPercent ? *floorPercent : 40;
    stream.lastCompleted = floorCompleted ? *floorCompleted : -1;
    stream.finished = dispatch_semaphore_create(0);
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:stream delegateQueue:nil];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request];
    [task resume];
    if (dispatch_semaphore_wait(stream.finished, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3600 * NSEC_PER_SEC))) != 0) {
        [task cancel];
        dispatch_semaphore_wait(stream.finished, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        if (errorText) {
            *errorText = @"Загрузка модели не завершилась за отведённое время";
        }
        [session invalidateAndCancel];
        return NO;
    }
    [session finishTasksAndInvalidate];
    if (stream.lastError.length) {
        if (errorText) {
            *errorText = stream.lastError;
        }
        return NO;
    }
    if (stream.taskError && stream.taskError.code != NSURLErrorCancelled) {
        if (errorText) {
            *errorText = stream.taskError.localizedDescription;
        }
        return NO;
    }
    if (stream.statusCode != 0 && stream.statusCode != 200) {
        if (errorText) {
            *errorText = [NSString stringWithFormat:@"Сервер моделей ответил кодом %ld", (long)stream.statusCode];
        }
        return NO;
    }
    return stream.sawSuccess || (HAModelPresent(@"qwen2.5:3b") && HAChatModelFilesPresent());
}

static BOOL HAPullModel(HAModelProgress progress, NSError **error) {
    if (HAModelPresent(@"qwen2.5:3b") && HAChatModelFilesPresent()) {
        HAProgress(progress, 75, @"Модель qwen2.5:3b уже загружена");
        return YES;
    }
    HARepairPartialDownloads();
    long long already = HALocalChatDownloadBytes();
    NSInteger floorPercent = 40;
    long long floorCompleted = 0;
    HAEmitDiskPullProgress(progress, &floorPercent, &floorCompleted, already > 2 * 1024 * 1024);
    NSString *lastError = nil;
    BOOL (^modelReady)(void) = ^{
        return HAModelPresent(@"qwen2.5:3b") && HAChatModelFilesPresent();
    };
    for (int attempt = 0; attempt < 3 && !modelReady(); ++attempt) {
        if (attempt > 0) {
            HARepairPartialDownloads();
            HAEmitDiskPullProgress(progress, &floorPercent, &floorCompleted, YES);
            [NSThread sleepForTimeInterval:1.0];
        }
        NSString *attemptError = nil;
        BOOL streamed = HAPullModelStream(progress, &attemptError, &floorPercent, &floorCompleted);
        if (streamed || modelReady()) {
            break;
        }
        if (attemptError.length) {
            lastError = [attemptError isEqualToString:@"EOF"]
                ? @"Связь с сервером моделей оборвалась. Уже скачанные части сохранены, загрузка продолжится."
                : attemptError;
        }
        HAEmitDiskPullProgress(progress, &floorPercent, &floorCompleted, YES);
    }
    if (!(HAModelPresent(@"qwen2.5:3b") && HAChatModelFilesPresent())) {
        if (error) {
            *error = [NSError errorWithDomain:@"HealthAI.Models"
                                         code:5
                                     userInfo:@{NSLocalizedDescriptionKey : lastError ?: @"Модель qwen2.5:3b не появилась после загрузки"}];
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
    BOOL arm = binary != nil;
    BOOL server = HAHttpOK(@"http://127.0.0.1:11435/api/tags");
    BOOL model = server && HAModelPresent(@"qwen2.5:3b") && HAChatModelFilesPresent();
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
    HAProgress(progress, 1, @"Проверяю модели...");
    NSDictionary *ready = HAVerifyModels();
    if ([ready[@"ok"] boolValue]) {
        HAProgress(progress, 100, @"Файлы целы, модели уже готовы");
        return YES;
    }
    if (!HAEnsureBinary(progress, error)) {
        return NO;
    }
    if (!HAStartServer(progress, error)) {
        HAProgress(progress, 8, @"Сервер не запустился, скачиваю Ollama заново...");
        [NSFileManager.defaultManager removeItemAtPath:HAPortableOllamaPath() error:nil];
        if (!HAEnsureBinary(progress, error) || !HAStartServer(progress, error)) {
            return NO;
        }
    }
    if (!HAChatModelFilesPresent()) {
        HAProgress(progress, 40, @"Скачиваю модель чата...");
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

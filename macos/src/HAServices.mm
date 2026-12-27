#import "HAServices.hpp"

static NSDictionary *HAJSONRequest(NSString *urlString, NSString *method, NSDictionary *body, NSTimeInterval timeout, NSError **error) {
    NSURL *url = [NSURL URLWithString:urlString];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    request.timeoutInterval = timeout;
    [request setValue:@"HealthAI/1.0.0" forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (body) {
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:error];
    }
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSData *data = nil;
    __block NSError *taskError = nil;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *taskData, NSURLResponse *response, NSError *err) {
                                         data = taskData;
                                         taskError = err;
                                         dispatch_semaphore_signal(sem);
                                     }] resume];
    dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
    if (taskError) {
        if (error) {
            *error = taskError;
        }
        return nil;
    }
    if (!data) {
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    return [json isKindOfClass:NSDictionary.class] || [json isKindOfClass:NSArray.class] ? json : nil;
}

static NSArray *HAChatMessages(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history) {
    NSMutableArray *messages = [NSMutableArray array];
    [messages addObject:@{
        @"role" : @"system",
        @"content" : @"Ты нутрициолог HealthAI. Отвечай только на русском, коротко и по делу. Не ставь диагнозы."
    }];
    for (NSDictionary *item in history) {
        NSString *role = item[@"role"];
        NSString *content = item[@"content"];
        if (role.length && content.length) {
            [messages addObject:@{@"role" : role, @"content" : content}];
        }
    }
    NSString *user = userText ?: @"";
    if (profileContext.length) {
        user = [user stringByAppendingFormat:@"\n\nКонтекст профиля: %@", profileContext];
    }
    [messages addObject:@{@"role" : @"user", @"content" : user}];
    return messages;
}

@interface HAOllamaStreamClient : NSObject <NSURLSessionDataDelegate>
@property(nonatomic, strong) NSMutableData *buffer;
@property(nonatomic, copy) HAChatStreamHandler handler;
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, assign) BOOL finished;
@property(nonatomic, assign) BOOL sawContent;
@end

@implementation HAOllamaStreamClient

- (void)emitDelta:(NSString *)delta done:(BOOL)done error:(NSError *)error {
    if (self.finished && !done && !error) {
        return;
    }
    if (done || error) {
        self.finished = YES;
    }
    if (self.handler) {
        self.handler(delta ?: @"", done, error);
    }
    if (done || error) {
        [self.session finishTasksAndInvalidate];
    }
}

- (void)consumeLine:(NSData *)lineData {
    if (lineData.length == 0) {
        return;
    }
    NSError *parseError = nil;
    id json = [NSJSONSerialization JSONObjectWithData:lineData options:0 error:&parseError];
    if (![json isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary *payload = json;
    NSString *content = payload[@"message"][@"content"];
    if ([content isKindOfClass:NSString.class] && content.length) {
        self.sawContent = YES;
        [self emitDelta:content done:NO error:nil];
    }
    if ([payload[@"done"] boolValue]) {
        if (!self.sawContent) {
            NSError *empty = [NSError errorWithDomain:@"HealthAI.Chat"
                                                 code:2
                                             userInfo:@{NSLocalizedDescriptionKey : @"Локальная модель чата сейчас недоступна."}];
            [self emitDelta:@"" done:YES error:empty];
            return;
        }
        [self emitDelta:@"" done:YES error:nil];
    }
}

- (void)consumeBuffer:(BOOL)flush {
    const char *bytes = (const char *)self.buffer.bytes;
    NSUInteger length = self.buffer.length;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < length; ++i) {
        if (bytes[i] == '\n') {
            NSData *line = [self.buffer subdataWithRange:NSMakeRange(start, i - start)];
            [self consumeLine:line];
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
    if (self.finished) {
        return;
    }
    if (error) {
        [self emitDelta:@"" done:YES error:error];
        return;
    }
    if (!self.sawContent) {
        NSError *empty = [NSError errorWithDomain:@"HealthAI.Chat"
                                             code:2
                                         userInfo:@{NSLocalizedDescriptionKey : @"Локальная модель чата сейчас недоступна."}];
        [self emitDelta:@"" done:YES error:empty];
        return;
    }
    [self emitDelta:@"" done:YES error:nil];
}

@end

static NSMutableSet<HAOllamaStreamClient *> *HAActiveStreams(void) {
    static NSMutableSet<HAOllamaStreamClient *> *streams;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        streams = [NSMutableSet set];
    });
    return streams;
}

void HAOllamaChatStream(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, HAChatStreamHandler handler) {
    NSDictionary *payload = @{
        @"model" : @"qwen2.5:3b",
        @"messages" : HAChatMessages(userText, profileContext, history),
        @"stream" : @YES,
        @"options" : @{@"temperature" : @0.52},
    };
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:11435/api/chat"]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 120;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/x-ndjson" forHTTPHeaderField:@"Accept"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];

    HAOllamaStreamClient *client = [[HAOllamaStreamClient alloc] init];
    client.buffer = [NSMutableData data];
    __weak HAOllamaStreamClient *weakClient = client;
    client.handler = ^(NSString *delta, BOOL done, NSError *error) {
        if (handler) {
            handler(delta, done, error);
        }
        if (done || error) {
            HAOllamaStreamClient *strongClient = weakClient;
            if (strongClient) {
                @synchronized(HAActiveStreams()) {
                    [HAActiveStreams() removeObject:strongClient];
                }
            }
        }
    };
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    client.session = [NSURLSession sessionWithConfiguration:config delegate:client delegateQueue:nil];
    @synchronized(HAActiveStreams()) {
        [HAActiveStreams() addObject:client];
    }
    [[client.session dataTaskWithRequest:request] resume];
}

NSString *HAOllamaChat(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, NSError **error) {
    NSDictionary *payload = @{
        @"model" : @"qwen2.5:3b",
        @"messages" : HAChatMessages(userText, profileContext, history),
        @"stream" : @NO,
        @"options" : @{@"temperature" : @0.52},
    };
    NSDictionary *json = HAJSONRequest(@"http://127.0.0.1:11435/api/chat", @"POST", payload, 120, error);
    NSString *content = json[@"message"][@"content"];
    if ([content isKindOfClass:NSString.class] && content.length) {
        return [content stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    if (error && !*error) {
        *error = [NSError errorWithDomain:@"HealthAI.Chat"
                                     code:2
                                 userInfo:@{NSLocalizedDescriptionKey : @"Локальная модель чата сейчас недоступна."}];
    }
    return nil;
}

static NSString *HANormalizeVersion(NSString *value) {
    NSString *text = [value.lowercaseString hasPrefix:@"v"] ? [value substringFromIndex:1] : value;
    return text ?: @"0.0.0";
}

NSDictionary *HACheckUpdates(void) {
    NSError *error = nil;
    id latest = HAJSONRequest(@"https://api.github.com/repos/AlexOzr174/HealthAI/releases/latest", @"GET", nil, 8, &error);
    NSString *tag = nil;
    if ([latest isKindOfClass:NSDictionary.class]) {
        tag = latest[@"tag_name"];
    }
    if (tag.length == 0) {
        return @{
            @"message" : @"Опубликованных обновлений пока нет. Установлена версия 1.0.0.",
            @"update" : @NO,
        };
    }
    NSString *current = @"1.0.0";
    NSString *normalized = HANormalizeVersion(tag);
    const BOOL newer = [normalized compare:current options:NSNumericSearch] == NSOrderedDescending;
    return @{
        @"message" : newer ? [NSString stringWithFormat:@"Доступна версия %@.", normalized]
                           : [NSString stringWithFormat:@"Установлена актуальная версия %@.", current],
        @"update" : @(newer),
        @"url" : @"https://github.com/AlexOzr174/HealthAI/releases",
    };
}

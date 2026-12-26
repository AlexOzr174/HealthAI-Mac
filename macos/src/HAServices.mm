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

NSString *HAOllamaChat(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, NSError **error) {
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
    NSDictionary *payload = @{
        @"model" : @"qwen2.5:3b",
        @"messages" : messages,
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

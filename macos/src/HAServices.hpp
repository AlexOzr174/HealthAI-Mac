#pragma once

#import <Foundation/Foundation.h>

typedef void (^HAChatStreamHandler)(NSString *delta, BOOL done, NSError *error);

NSString *HAOllamaChat(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, NSError **error);
void HAOllamaChatStream(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, HAChatStreamHandler handler);
NSDictionary *HACheckUpdates(void);

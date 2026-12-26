#pragma once

#import <Foundation/Foundation.h>

NSString *HAOllamaChat(NSString *userText, NSString *profileContext, NSArray<NSDictionary *> *history, NSError **error);
NSDictionary *HACheckUpdates(void);

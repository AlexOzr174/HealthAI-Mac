#pragma once

#import <Foundation/Foundation.h>

typedef void (^HAModelProgress)(NSInteger percent, NSString *message);

NSDictionary *HAVerifyModels(void);
BOOL HAEnsureModels(HAModelProgress progress, NSError **error);
void HAStopModels(void);
BOOL HAModelsReady(void);

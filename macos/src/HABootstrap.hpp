#pragma once

#import <Foundation/Foundation.h>
#import "HAModels.hpp"

NSDictionary *HAInspectWorkspace(void);
BOOL HAPrepareLocalFiles(HAModelProgress progress, NSError **error);
BOOL HAPrepareWorkspace(HAModelProgress progress, NSError **error);

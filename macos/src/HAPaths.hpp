#pragma once

#import <Foundation/Foundation.h>

NSString *HAProjectRoot(void);
NSString *HADatabasePath(void);
NSString *HAModelsDir(void);
NSString *HARuntimeDir(void);
NSString *HANotificationsDir(void);
NSString *HASettingsPath(void);
NSString *HATodayString(void);
NSString *HANowString(void);
NSString *HAWeekStartString(void);
BOOL HAMigrateLegacyRoot(NSString *legacyRoot, NSString *destRoot);
BOOL HAMigrateLegacyDataIfNeeded(void);

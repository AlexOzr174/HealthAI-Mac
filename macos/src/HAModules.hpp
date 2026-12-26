#pragma once

#import <Foundation/Foundation.h>

NSArray<NSDictionary *> *HAPevznerDiets(void);
NSArray<NSDictionary *> *HASpecialDiets(void);
NSDictionary *HALoadSpecialDiets(void);
void HASaveSpecialDiets(NSDictionary *settings);
NSString *HAWeekStartForDate(NSDate *date);
NSArray<NSDictionary *> *HAShoppingList(NSString *weekStart);
NSArray<NSDictionary *> *HARecommendRecipes(void);
NSDictionary *HAGenerateRecipe(NSString *category);
NSDictionary *HAPredictWeight(void);
void HARecordWeight(double weight);
NSDictionary *HANotificationConfig(void);
void HASaveNotificationConfig(NSDictionary *config);
void HAScheduleNotifications(void);
BOOL HAExportMealsCSV(NSString *path, NSError **error);
BOOL HAExportMealsPDF(NSString *path, NSError **error);
NSDictionary *HALoadAPIStatus(void);
BOOL HASaveAPIKey(NSString *service, NSString *value, NSError **error);

#pragma once

#import <Foundation/Foundation.h>

BOOL HAOpenDatabase(NSString *path, NSError **error);
void HACloseDatabase(void);
BOOL HADatabaseIntegrityOK(NSString *path, NSError **error);
BOOL HADatabaseTablesPresent(void);
BOOL HAHasUser(void);
NSDictionary *HALoadUser(void);
BOOL HASaveUser(NSDictionary *user, NSError **error);
int HASyncWater(void);
void HASetWater(int glasses);
NSArray<NSDictionary *> *HAProducts(NSString *query);
NSDictionary *HAProductById(int productId);
NSDictionary *HAProductByName(NSString *name);
NSArray<NSDictionary *> *HARecipes(NSString *query);
NSDictionary *HARecipeById(int recipeId);
NSArray<NSDictionary *> *HAMealsOnDay(NSString *day);
NSArray<NSDictionary *> *HAMealsBetween(NSString *startDay, NSString *endDay);
NSArray<NSDictionary *> *HALoadWeekPlan(NSString *weekStart);
BOOL HAReplaceWeekPlan(NSString *weekStart, NSArray<NSDictionary *> *items, NSError **error);
void HASaveSpecialDietsJSON(NSString *json);
NSString *HALoadSpecialDietsJSON(void);
void HAAddWeightSample(double weight);
NSArray<NSDictionary *> *HAWeightHistory(void);
BOOL HASaveGeneratedRecipe(NSDictionary *recipe, NSError **error);
BOOL HAAddMeal(NSDictionary *meal, NSString *day, NSError **error);
BOOL HADeleteMeal(int mealId);
NSArray<NSDictionary *> *HAAchievements(void);
void HAEnsureDefaultAchievements(void);
void HARefreshAchievements(void);
void HACatalogUpsertProduct(NSString *name, NSString *category, double calories, double protein, double fat, double carbs);
void HACatalogUpsertRecipe(NSDictionary *recipe);
void HASetDietType(NSString *dietType);
NSArray<NSDictionary *> *HAWeekStats(void);
NSArray<NSDictionary *> *HAChatHistory(void);
void HAAppendChat(NSString *role, NSString *content);
void HAClearChat(void);
NSArray<NSDictionary *> *HAPhotoCorrections(void);
BOOL HASavePhotoCorrection(NSDictionary *row, NSError **error);

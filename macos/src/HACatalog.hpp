#pragma once

#import <Foundation/Foundation.h>

BOOL HACatalogIsComplete(void);
void HAEnsureCatalog(void);
NSString *HARecipeCardText(NSDictionary *recipe);
NSArray<NSDictionary *> *HARecipesMatchingDiet(NSDictionary *diets);
NSArray<NSDictionary *> *HARecipesForActiveDiet(void);
NSDictionary *HADietSummary(NSDictionary *settings);
NSDictionary *HAActiveDietSummary(void);

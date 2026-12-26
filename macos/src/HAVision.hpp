#pragma once

#import <Foundation/Foundation.h>

NSDictionary *HAClassifyFoodPhoto(NSString *imagePath, NSError **error);
NSData *HAPhotoFeaturePrint(NSString *imagePath, NSError **error);
float HAPhotoDistance(NSData *left, NSData *right);
NSDictionary *HAFindSimilarCorrection(NSData *featurePrint);

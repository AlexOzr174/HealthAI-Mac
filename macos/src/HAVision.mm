#import "HAVision.hpp"
#import "HADatabase.hpp"

#import <Vision/Vision.h>

static NSString *HARussianFoodName(NSString *identifier) {
    NSString *key = identifier.lowercaseString ?: @"";
    NSDictionary *map = @{
        @"banana" : @"Банан",
        @"orange" : @"Апельсин",
        @"lemon" : @"Апельсин",
        @"apple" : @"Яблоко",
        @"granny smith" : @"Яблоко",
        @"broccoli" : @"Брокколи",
        @"cucumber" : @"Огурец",
        @"pizza" : @"Пицца",
        @"cheeseburger" : @"Бургер",
        @"bagel" : @"Хлеб",
        @"french loaf" : @"Хлеб",
        @"bakery" : @"Хлеб",
        @"ice cream" : @"Мороженое",
        @"egg" : @"Яйцо",
        @"omelet" : @"Яйцо",
        @"spaghetti" : @"Паста",
        @"carbonara" : @"Паста",
        @"meat loaf" : @"Куриная грудка",
        @"chicken" : @"Куриная грудка",
    };
    for (NSString *needle in map) {
        if ([key containsString:needle]) {
            return map[needle];
        }
    }
    return identifier;
}

static VNFeaturePrintObservation *HAUnarchivePrint(NSData *data) {
    if (data.length == 0) {
        return nil;
    }
    NSError *error = nil;
    id object = [NSKeyedUnarchiver unarchivedObjectOfClass:VNFeaturePrintObservation.class fromData:data error:&error];
    return [object isKindOfClass:VNFeaturePrintObservation.class] ? object : nil;
}

NSData *HAPhotoFeaturePrint(NSString *imagePath, NSError **error) {
    VNGenerateImageFeaturePrintRequest *request = [[VNGenerateImageFeaturePrintRequest alloc] init];
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithURL:[NSURL fileURLWithPath:imagePath] options:@{}];
    if (![handler performRequests:@[ request ] error:error]) {
        return nil;
    }
    VNFeaturePrintObservation *observation = request.results.firstObject;
    if (!observation) {
        return nil;
    }
    return [NSKeyedArchiver archivedDataWithRootObject:observation requiringSecureCoding:YES error:error];
}

float HAPhotoDistance(NSData *left, NSData *right) {
    VNFeaturePrintObservation *a = HAUnarchivePrint(left);
    VNFeaturePrintObservation *b = HAUnarchivePrint(right);
    if (!a || !b) {
        return 1000.f;
    }
    float distance = 1000.f;
    NSError *error = nil;
    if (![a computeDistance:&distance toFeaturePrintObservation:b error:&error]) {
        return 1000.f;
    }
    return distance;
}

NSDictionary *HAFindSimilarCorrection(NSData *featurePrint) {
    if (featurePrint.length == 0) {
        return nil;
    }
    NSDictionary *best = nil;
    float bestDistance = 1000.f;
    for (NSDictionary *row in HAPhotoCorrections()) {
        const float distance = HAPhotoDistance(featurePrint, row[@"feature_print"]);
        if (distance < bestDistance) {
            bestDistance = distance;
            best = row;
        }
    }
    if (!best || bestDistance > 0.65f) {
        return nil;
    }
    NSMutableDictionary *result = [best mutableCopy];
    result[@"distance"] = @(bestDistance);
    return result;
}

NSDictionary *HAClassifyFoodPhoto(NSString *imagePath, NSError **error) {
    NSData *print = HAPhotoFeaturePrint(imagePath, error);
    NSDictionary *similar = HAFindSimilarCorrection(print);
    if (similar) {
        return @{
            @"source" : @"feedback",
            @"name" : similar[@"correct_name"] ?: @"",
            @"grams" : similar[@"grams"] ?: @100,
            @"calories" : similar[@"calories"] ?: @0,
            @"protein" : similar[@"protein"] ?: @0,
            @"fat" : similar[@"fat"] ?: @0,
            @"carbs" : similar[@"carbs"] ?: @0,
            @"confidence" : @1,
            @"feature_print" : print ?: [NSData data],
            @"note" : @"Ответ взят из вашего прошлого исправления похожего фото.",
        };
    }

    VNClassifyImageRequest *request = [[VNClassifyImageRequest alloc] init];
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithURL:[NSURL fileURLWithPath:imagePath] options:@{}];
    if (![handler performRequests:@[ request ] error:error]) {
        return nil;
    }

    VNClassificationObservation *best = nil;
    for (VNClassificationObservation *item in request.results) {
        if (item.confidence < 0.08) {
            continue;
        }
        NSString *mapped = HARussianFoodName(item.identifier);
        if (HAProductByName(mapped) || ![mapped isEqualToString:item.identifier]) {
            best = item;
            break;
        }
        if (!best) {
            best = item;
        }
    }
    if (!best) {
        best = request.results.firstObject;
    }
    NSString *name = HARussianFoodName(best.identifier ?: @"Еда");
    NSDictionary *product = HAProductByName(name);
    const double grams = 100.0;
    double calories = 0, protein = 0, fat = 0, carbs = 0;
    if (product) {
        name = product[@"name"];
        calories = [product[@"calories"] doubleValue];
        protein = [product[@"protein"] doubleValue];
        fat = [product[@"fat"] doubleValue];
        carbs = [product[@"carbs"] doubleValue];
    } else {
        NSDictionary *fallback = @{
            @"Пицца" : @{@"calories" : @266, @"protein" : @11, @"fat" : @10, @"carbs" : @33},
            @"Бургер" : @{@"calories" : @295, @"protein" : @17, @"fat" : @14, @"carbs" : @30},
            @"Хлеб" : @{@"calories" : @265, @"protein" : @9, @"fat" : @3.2, @"carbs" : @49},
            @"Мороженое" : @{@"calories" : @207, @"protein" : @3.5, @"fat" : @11, @"carbs" : @24},
            @"Паста" : @{@"calories" : @131, @"protein" : @5, @"fat" : @1.1, @"carbs" : @25},
        }[name];
        if (fallback) {
            calories = [fallback[@"calories"] doubleValue];
            protein = [fallback[@"protein"] doubleValue];
            fat = [fallback[@"fat"] doubleValue];
            carbs = [fallback[@"carbs"] doubleValue];
        }
    }
    return @{
        @"source" : @"vision",
        @"name" : name ?: @"Еда",
        @"label" : best.identifier ?: @"",
        @"grams" : @(grams),
        @"calories" : @(calories),
        @"protein" : @(protein),
        @"fat" : @(fat),
        @"carbs" : @(carbs),
        @"confidence" : @(best.confidence),
        @"product_id" : product[@"id"] ?: @0,
        @"feature_print" : print ?: [NSData data],
        @"note" : @"Распознавание выполнено системной моделью Vision на этом Mac.",
    };
}

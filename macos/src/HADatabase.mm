#import "HADatabase.hpp"
#import "HACalculator.hpp"
#import "HAPaths.hpp"

#include <sqlite3.h>

static sqlite3 *gDB = nullptr;

static NSString *HAText(sqlite3_stmt *stmt, int col) {
    const unsigned char *text = sqlite3_column_text(stmt, col);
    if (!text) {
        return @"";
    }
    return [NSString stringWithUTF8String:reinterpret_cast<const char *>(text)];
}

static NSError *HASQLiteError(NSString *message) {
    return [NSError errorWithDomain:@"HealthAI.DB"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey : message ?: @"Ошибка базы данных"}];
}

static BOOL HAExec(const char *sql) {
    char *err = nullptr;
    const int rc = sqlite3_exec(gDB, sql, nullptr, nullptr, &err);
    if (rc != SQLITE_OK) {
        sqlite3_free(err);
        return NO;
    }
    return YES;
}

static void HAEnsureSchema(void) {
    HAExec("CREATE TABLE IF NOT EXISTS users ("
           "id INTEGER PRIMARY KEY, name VARCHAR(100) NOT NULL, gender VARCHAR(10) NOT NULL,"
           "age INTEGER NOT NULL, height FLOAT NOT NULL, weight FLOAT NOT NULL,"
           "activity_level VARCHAR(20) NOT NULL, goal VARCHAR(20) NOT NULL, diet_type VARCHAR(50),"
           "special_diets_json TEXT, bmr FLOAT NOT NULL, tdee FLOAT NOT NULL, target_calories FLOAT NOT NULL,"
           "xp INTEGER, level INTEGER, streak_days INTEGER, water_glasses INTEGER,"
           "created_at DATETIME, updated_at DATETIME, water_date DATE)");
    HAExec("CREATE TABLE IF NOT EXISTS products ("
           "id INTEGER PRIMARY KEY, name VARCHAR(200) NOT NULL UNIQUE, category VARCHAR(50) NOT NULL,"
           "calories FLOAT NOT NULL, protein FLOAT NOT NULL, fat FLOAT NOT NULL, carbs FLOAT NOT NULL,"
           "fiber FLOAT, sugar FLOAT, sodium FLOAT, price_per_100g FLOAT, is_dangerous BOOLEAN,"
           "dangerous_for_diets JSON, is_healthy BOOLEAN, glycemic_index INTEGER)");
    HAExec("CREATE TABLE IF NOT EXISTS recipes ("
           "id INTEGER PRIMARY KEY, name VARCHAR(200) NOT NULL, description TEXT, category VARCHAR(50) NOT NULL,"
           "cuisine VARCHAR(50), prep_time INTEGER, servings INTEGER, calories FLOAT NOT NULL,"
           "protein FLOAT NOT NULL, fat FLOAT NOT NULL, carbs FLOAT NOT NULL, ingredients JSON NOT NULL,"
           "instructions TEXT, suitable_diets JSON, is_vegetarian BOOLEAN, is_vegan BOOLEAN,"
           "is_gluten_free BOOLEAN, is_dairy_free BOOLEAN, rating FLOAT, image_path VARCHAR(500))");
    HAExec("CREATE TABLE IF NOT EXISTS meals ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, product_id INTEGER, recipe_id INTEGER,"
           "meal_type VARCHAR(20) NOT NULL, name VARCHAR(200) NOT NULL, amount FLOAT NOT NULL,"
           "calories FLOAT NOT NULL, protein FLOAT NOT NULL, fat FLOAT NOT NULL, carbs FLOAT NOT NULL,"
           "meal_date DATETIME, meal_time DATETIME, notes TEXT)");
    HAExec("CREATE TABLE IF NOT EXISTS achievements ("
           "id INTEGER PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE, title VARCHAR(200) NOT NULL,"
           "description TEXT NOT NULL, icon VARCHAR(100) NOT NULL, xp_reward INTEGER, category VARCHAR(50))");
    HAExec("CREATE TABLE IF NOT EXISTS user_achievements ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, achievement_id INTEGER NOT NULL, unlocked_at DATETIME)");
    HAExec("CREATE TABLE IF NOT EXISTS chat_messages ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, role VARCHAR(20) NOT NULL,"
           "content TEXT NOT NULL, created_at DATETIME)");
    HAExec("CREATE TABLE IF NOT EXISTS weekly_plans ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, week_start_date VARCHAR(20) NOT NULL,"
           "day_of_week INTEGER NOT NULL, meal_type VARCHAR(20) NOT NULL, recipe_id INTEGER,"
           "custom_meal TEXT, calories FLOAT NOT NULL)");
    HAExec("CREATE TABLE IF NOT EXISTS weight_history ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, day VARCHAR(20) NOT NULL, weight FLOAT NOT NULL)");
    HAExec("CREATE TABLE IF NOT EXISTS photo_corrections ("
           "id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, image_path VARCHAR(500) NOT NULL,"
           "embedding_json TEXT NOT NULL, predicted_name VARCHAR(200), correct_name VARCHAR(200) NOT NULL,"
           "product_id INTEGER, grams FLOAT NOT NULL, calories FLOAT NOT NULL, protein FLOAT NOT NULL,"
           "fat FLOAT NOT NULL, carbs FLOAT NOT NULL, created_at DATETIME)");
    HAExec("ALTER TABLE users ADD COLUMN water_date DATE");
    HAExec("ALTER TABLE photo_corrections ADD COLUMN feature_print BLOB");
}

static void HASeedIfEmpty(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT COUNT(*) FROM products", -1, &stmt, nullptr);
    int count = 0;
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        count = sqlite3_column_int(stmt, 0);
    }
    sqlite3_finalize(stmt);
    if (count > 0) {
        return;
    }
    HAExec("INSERT INTO products(name, category, calories, protein, fat, carbs) VALUES"
           "('Банан','fruits',89,1.1,0.3,23),"
           "('Яблоко','fruits',52,0.3,0.2,14),"
           "('Апельсин','fruits',47,0.9,0.1,12),"
           "('Брокколи','vegetables',34,2.8,0.4,7),"
           "('Куриная грудка','meat',165,31,3.6,0),"
           "('Рис белый','grains',130,2.7,0.3,28),"
           "('Овсянка','grains',68,2.4,1.4,12),"
           "('Яйцо','dairy',155,13,11,1.1),"
           "('Творог 5%','dairy',121,17,5,1.8),"
           "('Гречка','grains',110,4.2,1.1,21)");
    HAExec("INSERT INTO recipes(name, description, category, prep_time, servings, calories, protein, fat, carbs, ingredients, instructions) VALUES"
           "('Овсяная каша с ягодами','Завтрак','breakfast',15,1,320,12,8,48,'[{\"product\":\"Овсянка\",\"amount\":50},{\"product\":\"Яблоко\",\"amount\":80}]','Сварить овсянку и добавить ягоды'),"
           "('Куриная грудка с гречкой','Обед','lunch',30,1,450,42,10,40,'[{\"product\":\"Куриная грудка\",\"amount\":150},{\"product\":\"Гречка\",\"amount\":80}]','Запечь грудку и отварить гречку'),"
           "('Тушёные овощи','Ужин','dinner',25,1,180,6,7,22,'[{\"product\":\"Брокколи\",\"amount\":200}]','Потушить овощи на слабом огне'),"
           "('Греческий йогурт с мёдом','Перекус','snack',5,1,180,12,6,20,'[{\"product\":\"Творог 5%\",\"amount\":150}]','Смешать йогурт и мёд')");
    HAExec("INSERT INTO achievements(name, title, description, icon, xp_reward, category) VALUES"
           "('first_meal','Первый приём пищи','Добавьте первую запись в дневник','fork',10,'nutrition'),"
           "('water_day','Водный баланс','Выпейте 8 стаканов воды за день','drop',10,'activity'),"
           "('week_streak','Неделя подряд','Ведите дневник 7 дней подряд','flame',20,'streak')");
}

BOOL HAOpenDatabase(NSString *path, NSError **error) {
    HACloseDatabase();
    NSString *dir = path.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    if (sqlite3_open(path.fileSystemRepresentation, &gDB) != SQLITE_OK) {
        if (error) {
            *error = HASQLiteError(@"Не удалось открыть базу данных");
        }
        return NO;
    }
    sqlite3_exec(gDB, "PRAGMA foreign_keys = ON", nullptr, nullptr, nullptr);
    HAEnsureSchema();
    HASeedIfEmpty();
    return YES;
}

void HACloseDatabase(void) {
    if (gDB) {
        sqlite3_close(gDB);
        gDB = nullptr;
    }
}

BOOL HAHasUser(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT COUNT(*) FROM users", -1, &stmt, nullptr);
    int count = 0;
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        count = sqlite3_column_int(stmt, 0);
    }
    sqlite3_finalize(stmt);
    return count > 0;
}

NSDictionary *HALoadUser(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT id, name, gender, age, height, weight, activity_level, goal, diet_type,"
                       "bmr, tdee, target_calories, xp, level, streak_days, water_glasses FROM users ORDER BY id LIMIT 1",
                       -1, &stmt, nullptr);
    NSDictionary *user = nil;
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        user = @{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"name" : HAText(stmt, 1),
            @"gender" : HAText(stmt, 2),
            @"age" : @(sqlite3_column_int(stmt, 3)),
            @"height" : @(sqlite3_column_double(stmt, 4)),
            @"weight" : @(sqlite3_column_double(stmt, 5)),
            @"activity_level" : HAText(stmt, 6),
            @"goal" : HAText(stmt, 7),
            @"diet_type" : HAText(stmt, 8),
            @"bmr" : @(sqlite3_column_double(stmt, 9)),
            @"tdee" : @(sqlite3_column_double(stmt, 10)),
            @"target_calories" : @(sqlite3_column_double(stmt, 11)),
            @"xp" : @(sqlite3_column_int(stmt, 12)),
            @"level" : @(sqlite3_column_int(stmt, 13)),
            @"streak_days" : @(sqlite3_column_int(stmt, 14)),
            @"water_glasses" : @(sqlite3_column_int(stmt, 15)),
        };
    }
    sqlite3_finalize(stmt);
    return user ?: @{};
}

BOOL HASaveUser(NSDictionary *user, NSError **error) {
    try {
        const int age = [user[@"age"] intValue];
        const double height = [user[@"height"] doubleValue];
        const double weight = [user[@"weight"] doubleValue];
        ha::validateAnthropometrics(age, height, weight);
        NSString *gender = user[@"gender"] ?: @"male";
        NSString *activity = user[@"activity_level"] ?: @"moderate";
        NSString *goal = user[@"goal"] ?: @"maintain";
        const double bmr = ha::calculateBMR(gender.UTF8String, age, height, weight);
        const double tdee = ha::calculateTDEE(bmr, activity.UTF8String);
        const double target = ha::calculateTargetCalories(tdee, goal.UTF8String);
        const BOOL exists = HAHasUser();
        sqlite3_stmt *stmt = nullptr;
        if (exists) {
            sqlite3_prepare_v2(gDB,
                               "UPDATE users SET name=?, gender=?, age=?, height=?, weight=?, activity_level=?,"
                               "goal=?, diet_type=?, bmr=?, tdee=?, target_calories=?, updated_at=? WHERE id=?",
                               -1, &stmt, nullptr);
        } else {
            sqlite3_prepare_v2(gDB,
                               "INSERT INTO users(name, gender, age, height, weight, activity_level, goal, diet_type,"
                               "bmr, tdee, target_calories, xp, level, streak_days, water_glasses, created_at, updated_at)"
                               " VALUES(?,?,?,?,?,?,?,?,?,?,?,0,1,0,0,?,?)",
                               -1, &stmt, nullptr);
        }
        sqlite3_bind_text(stmt, 1, [user[@"name"] UTF8String] ?: "Пользователь", -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(stmt, 2, gender.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_int(stmt, 3, age);
        sqlite3_bind_double(stmt, 4, height);
        sqlite3_bind_double(stmt, 5, weight);
        sqlite3_bind_text(stmt, 6, activity.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(stmt, 7, goal.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(stmt, 8, [user[@"diet_type"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
        sqlite3_bind_double(stmt, 9, bmr);
        sqlite3_bind_double(stmt, 10, tdee);
        sqlite3_bind_double(stmt, 11, target);
        if (exists) {
            sqlite3_bind_text(stmt, 12, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_int(stmt, 13, [HALoadUser()[@"id"] intValue]);
        } else {
            sqlite3_bind_text(stmt, 12, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 13, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
        }
        const int rc = sqlite3_step(stmt);
        sqlite3_finalize(stmt);
        if (rc != SQLITE_DONE) {
            if (error) {
                *error = HASQLiteError(@"Не удалось сохранить профиль");
            }
            return NO;
        }
        return YES;
    } catch (const std::exception &ex) {
        if (error) {
            *error = HASQLiteError([NSString stringWithUTF8String:ex.what()]);
        }
        return NO;
    }
}

int HASyncWater(void) {
    NSDictionary *user = HALoadUser();
    if (user.count == 0) {
        return 0;
    }
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT water_glasses, water_date FROM users WHERE id=?", -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, [user[@"id"] intValue]);
    int glasses = 0;
    NSString *waterDate = @"";
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        glasses = sqlite3_column_int(stmt, 0);
        waterDate = HAText(stmt, 1);
    }
    sqlite3_finalize(stmt);
    NSString *today = HATodayString();
    if (waterDate.length == 0 || ![waterDate hasPrefix:today]) {
        glasses = 0;
        HASetWater(0);
    }
    return glasses;
}

void HASetWater(int glasses) {
    NSDictionary *user = HALoadUser();
    if (user.count == 0) {
        return;
    }
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "UPDATE users SET water_glasses=?, water_date=? WHERE id=?", -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, MAX(0, glasses));
    sqlite3_bind_text(stmt, 2, HATodayString().UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_int(stmt, 3, [user[@"id"] intValue]);
    sqlite3_step(stmt);
    sqlite3_finalize(stmt);
}

static NSDictionary *HAProductFromStmt(sqlite3_stmt *stmt) {
    return @{
        @"id" : @(sqlite3_column_int(stmt, 0)),
        @"name" : HAText(stmt, 1),
        @"category" : HAText(stmt, 2),
        @"calories" : @(sqlite3_column_double(stmt, 3)),
        @"protein" : @(sqlite3_column_double(stmt, 4)),
        @"fat" : @(sqlite3_column_double(stmt, 5)),
        @"carbs" : @(sqlite3_column_double(stmt, 6)),
    };
}

NSArray<NSDictionary *> *HAProducts(NSString *query) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT id, name, category, calories, protein, fat, carbs FROM products ORDER BY name",
                       -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    NSString *needle = query.lowercaseString ?: @"";
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        NSDictionary *row = HAProductFromStmt(stmt);
        if (needle.length == 0 || [row[@"name"] lowercaseString].length == 0 ||
            [[row[@"name"] lowercaseString] containsString:needle]) {
            [rows addObject:row];
        }
    }
    sqlite3_finalize(stmt);
    return rows;
}

NSDictionary *HAProductById(int productId) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT id, name, category, calories, protein, fat, carbs FROM products WHERE id=?",
                       -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, productId);
    NSDictionary *row = nil;
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        row = HAProductFromStmt(stmt);
    }
    sqlite3_finalize(stmt);
    return row;
}

NSDictionary *HAProductByName(NSString *name) {
    NSArray *rows = HAProducts(name);
    for (NSDictionary *row in rows) {
        if ([row[@"name"] caseInsensitiveCompare:name] == NSOrderedSame) {
            return row;
        }
    }
    return rows.firstObject;
}

NSArray<NSDictionary *> *HARecipes(NSString *query) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT id, name, category, description, instructions, calories, protein, fat, carbs, prep_time, ingredients "
                       "FROM recipes ORDER BY name",
                       -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    NSString *needle = query.lowercaseString ?: @"";
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        NSDictionary *row = @{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"name" : HAText(stmt, 1),
            @"category" : HAText(stmt, 2),
            @"details" : HAText(stmt, 3),
            @"instructions" : HAText(stmt, 4),
            @"calories" : @(sqlite3_column_double(stmt, 5)),
            @"protein" : @(sqlite3_column_double(stmt, 6)),
            @"fat" : @(sqlite3_column_double(stmt, 7)),
            @"carbs" : @(sqlite3_column_double(stmt, 8)),
            @"prep_time" : @(sqlite3_column_int(stmt, 9)),
            @"ingredients" : HAText(stmt, 10),
        };
        if (needle.length == 0 || [[row[@"name"] lowercaseString] containsString:needle]) {
            [rows addObject:row];
        }
    }
    sqlite3_finalize(stmt);
    return rows;
}

NSDictionary *HARecipeById(int recipeId) {
    for (NSDictionary *row in HARecipes(@"")) {
        if ([row[@"id"] intValue] == recipeId) {
            return row;
        }
    }
    return nil;
}

NSArray<NSDictionary *> *HAMealsOnDay(NSString *day) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT id, product_id, meal_type, name, amount, calories, protein, fat, carbs "
                       "FROM meals WHERE date(meal_date)=? ORDER BY meal_time",
                       -1, &stmt, nullptr);
    sqlite3_bind_text(stmt, 1, day.UTF8String, -1, SQLITE_TRANSIENT);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"product_id" : @(sqlite3_column_int(stmt, 1)),
            @"meal_type" : HAText(stmt, 2),
            @"name" : HAText(stmt, 3),
            @"amount" : @(sqlite3_column_double(stmt, 4)),
            @"calories" : @(sqlite3_column_double(stmt, 5)),
            @"protein" : @(sqlite3_column_double(stmt, 6)),
            @"fat" : @(sqlite3_column_double(stmt, 7)),
            @"carbs" : @(sqlite3_column_double(stmt, 8)),
        }];
    }
    sqlite3_finalize(stmt);
    return rows;
}

NSArray<NSDictionary *> *HAMealsBetween(NSString *startDay, NSString *endDay) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT id, meal_type, name, amount, calories, protein, fat, carbs, date(meal_date) "
                       "FROM meals WHERE date(meal_date)>=? AND date(meal_date)<=? ORDER BY meal_date",
                       -1, &stmt, nullptr);
    sqlite3_bind_text(stmt, 1, startDay.UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, endDay.UTF8String, -1, SQLITE_TRANSIENT);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"meal_type" : HAText(stmt, 1),
            @"name" : HAText(stmt, 2),
            @"amount" : @(sqlite3_column_double(stmt, 3)),
            @"calories" : @(sqlite3_column_double(stmt, 4)),
            @"protein" : @(sqlite3_column_double(stmt, 5)),
            @"fat" : @(sqlite3_column_double(stmt, 6)),
            @"carbs" : @(sqlite3_column_double(stmt, 7)),
            @"day" : HAText(stmt, 8),
        }];
    }
    sqlite3_finalize(stmt);
    return rows;
}

BOOL HAAddMeal(NSDictionary *meal, NSString *day, NSError **error) {
    NSDictionary *user = HALoadUser();
    if (user.count == 0) {
        if (error) {
            *error = HASQLiteError(@"Сначала заполните профиль");
        }
        return NO;
    }
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "INSERT INTO meals(user_id, product_id, meal_type, name, amount, calories, protein, fat, carbs, meal_date, meal_time)"
                       " VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                       -1, &stmt, nullptr);
    NSString *stamp = [NSString stringWithFormat:@"%@ 12:00:00", day];
    sqlite3_bind_int(stmt, 1, [user[@"id"] intValue]);
    sqlite3_bind_int(stmt, 2, [meal[@"product_id"] intValue]);
    sqlite3_bind_text(stmt, 3, [meal[@"meal_type"] UTF8String] ?: "snack", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 4, [meal[@"name"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    sqlite3_bind_double(stmt, 5, [meal[@"amount"] doubleValue]);
    sqlite3_bind_double(stmt, 6, [meal[@"calories"] doubleValue]);
    sqlite3_bind_double(stmt, 7, [meal[@"protein"] doubleValue]);
    sqlite3_bind_double(stmt, 8, [meal[@"fat"] doubleValue]);
    sqlite3_bind_double(stmt, 9, [meal[@"carbs"] doubleValue]);
    sqlite3_bind_text(stmt, 10, stamp.UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 11, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
    const int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    if (rc != SQLITE_DONE) {
        if (error) {
            *error = HASQLiteError(@"Не удалось сохранить приём пищи");
        }
        return NO;
    }
    return YES;
}

BOOL HADeleteMeal(int mealId) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "DELETE FROM meals WHERE id=?", -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, mealId);
    const int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return rc == SQLITE_DONE;
}

NSArray<NSDictionary *> *HAAchievements(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT a.id, a.title, a.description, "
                       "EXISTS(SELECT 1 FROM user_achievements ua WHERE ua.achievement_id=a.id) "
                       "FROM achievements a ORDER BY a.id",
                       -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"title" : HAText(stmt, 1),
            @"details" : HAText(stmt, 2),
            @"unlocked" : @(sqlite3_column_int(stmt, 3) != 0),
        }];
    }
    sqlite3_finalize(stmt);
    return rows;
}

NSArray<NSDictionary *> *HAWeekStats(void) {
    NSMutableArray *rows = [NSMutableArray array];
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    for (int i = 6; i >= 0; --i) {
        NSDate *day = [NSDate dateWithTimeIntervalSinceNow:-i * 24 * 60 * 60];
        NSString *key = [fmt stringFromDate:day];
        double calories = 0;
        for (NSDictionary *meal in HAMealsOnDay(key)) {
            calories += [meal[@"calories"] doubleValue];
        }
        [rows addObject:@{@"day" : key, @"calories" : @(calories)}];
    }
    return rows;
}

NSArray<NSDictionary *> *HAChatHistory(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT role, content FROM chat_messages ORDER BY id", -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{@"role" : HAText(stmt, 0), @"content" : HAText(stmt, 1)}];
    }
    sqlite3_finalize(stmt);
    return rows;
}

void HAAppendChat(NSString *role, NSString *content) {
    NSDictionary *user = HALoadUser();
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "INSERT INTO chat_messages(user_id, role, content, created_at) VALUES(?,?,?,?)",
                       -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, user.count ? [user[@"id"] intValue] : 1);
    sqlite3_bind_text(stmt, 2, role.UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 3, content.UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 4, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_step(stmt);
    sqlite3_finalize(stmt);
}

NSArray<NSDictionary *> *HAPhotoCorrections(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT id, correct_name, grams, calories, protein, fat, carbs, feature_print "
                       "FROM photo_corrections ORDER BY id DESC",
                       -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        const void *blob = sqlite3_column_blob(stmt, 7);
        const int size = sqlite3_column_bytes(stmt, 7);
        NSData *print = (blob && size > 0) ? [NSData dataWithBytes:blob length:static_cast<NSUInteger>(size)] : [NSData data];
        [rows addObject:@{
            @"id" : @(sqlite3_column_int(stmt, 0)),
            @"correct_name" : HAText(stmt, 1),
            @"grams" : @(sqlite3_column_double(stmt, 2)),
            @"calories" : @(sqlite3_column_double(stmt, 3)),
            @"protein" : @(sqlite3_column_double(stmt, 4)),
            @"fat" : @(sqlite3_column_double(stmt, 5)),
            @"carbs" : @(sqlite3_column_double(stmt, 6)),
            @"feature_print" : print,
        }];
    }
    sqlite3_finalize(stmt);
    return rows;
}

BOOL HASavePhotoCorrection(NSDictionary *row, NSError **error) {
    NSDictionary *user = HALoadUser();
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "INSERT INTO photo_corrections(user_id, image_path, embedding_json, predicted_name, correct_name,"
                       "product_id, grams, calories, protein, fat, carbs, created_at, feature_print)"
                       " VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)",
                       -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, user.count ? [user[@"id"] intValue] : 1);
    sqlite3_bind_text(stmt, 2, [row[@"image_path"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 3, "[]", -1, SQLITE_STATIC);
    sqlite3_bind_text(stmt, 4, [row[@"predicted_name"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 5, [row[@"correct_name"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    sqlite3_bind_int(stmt, 6, [row[@"product_id"] intValue]);
    sqlite3_bind_double(stmt, 7, [row[@"grams"] doubleValue]);
    sqlite3_bind_double(stmt, 8, [row[@"calories"] doubleValue]);
    sqlite3_bind_double(stmt, 9, [row[@"protein"] doubleValue]);
    sqlite3_bind_double(stmt, 10, [row[@"fat"] doubleValue]);
    sqlite3_bind_double(stmt, 11, [row[@"carbs"] doubleValue]);
    sqlite3_bind_text(stmt, 12, HANowString().UTF8String, -1, SQLITE_TRANSIENT);
    NSData *print = row[@"feature_print"];
    if (print.length > 0) {
        sqlite3_bind_blob(stmt, 13, print.bytes, static_cast<int>(print.length), SQLITE_TRANSIENT);
    } else {
        sqlite3_bind_null(stmt, 13);
    }
    const int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    if (rc != SQLITE_DONE) {
        if (error) {
            *error = HASQLiteError(@"Не удалось сохранить исправление");
        }
        return NO;
    }
    return YES;
}

NSArray<NSDictionary *> *HALoadWeekPlan(NSString *weekStart) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "SELECT day_of_week, meal_type, recipe_id, custom_meal, calories FROM weekly_plans "
                       "WHERE week_start_date=? ORDER BY day_of_week, meal_type",
                       -1, &stmt, nullptr);
    sqlite3_bind_text(stmt, 1, weekStart.UTF8String, -1, SQLITE_TRANSIENT);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{
            @"day_of_week" : @(sqlite3_column_int(stmt, 0)),
            @"meal_type" : HAText(stmt, 1),
            @"recipe_id" : @(sqlite3_column_int(stmt, 2)),
            @"custom_meal" : HAText(stmt, 3),
            @"calories" : @(sqlite3_column_double(stmt, 4)),
        }];
    }
    sqlite3_finalize(stmt);
    return rows;
}

BOOL HAReplaceWeekPlan(NSString *weekStart, NSArray<NSDictionary *> *items, NSError **error) {
    (void)error;
    NSDictionary *user = HALoadUser();
    sqlite3_stmt *del = nullptr;
    sqlite3_prepare_v2(gDB, "DELETE FROM weekly_plans WHERE week_start_date=?", -1, &del, nullptr);
    sqlite3_bind_text(del, 1, weekStart.UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_step(del);
    sqlite3_finalize(del);
    for (NSDictionary *item in items) {
        sqlite3_stmt *stmt = nullptr;
        sqlite3_prepare_v2(gDB,
                           "INSERT INTO weekly_plans(user_id, week_start_date, day_of_week, meal_type, recipe_id, custom_meal, calories)"
                           " VALUES(?,?,?,?,?,?,?)",
                           -1, &stmt, nullptr);
        sqlite3_bind_int(stmt, 1, user.count ? [user[@"id"] intValue] : 1);
        sqlite3_bind_text(stmt, 2, weekStart.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_int(stmt, 3, [item[@"day_of_week"] intValue]);
        sqlite3_bind_text(stmt, 4, [item[@"meal_type"] UTF8String] ?: "lunch", -1, SQLITE_TRANSIENT);
        sqlite3_bind_int(stmt, 5, [item[@"recipe_id"] intValue]);
        sqlite3_bind_text(stmt, 6, [item[@"custom_meal"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
        sqlite3_bind_double(stmt, 7, [item[@"calories"] doubleValue]);
        sqlite3_step(stmt);
        sqlite3_finalize(stmt);
    }
    return YES;
}

void HASaveSpecialDietsJSON(NSString *json) {
    NSDictionary *user = HALoadUser();
    if (user.count == 0) {
        return;
    }
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "UPDATE users SET special_diets_json=? WHERE id=?", -1, &stmt, nullptr);
    sqlite3_bind_text(stmt, 1, json.UTF8String ?: "{}", -1, SQLITE_TRANSIENT);
    sqlite3_bind_int(stmt, 2, [user[@"id"] intValue]);
    sqlite3_step(stmt);
    sqlite3_finalize(stmt);
}

NSString *HALoadSpecialDietsJSON(void) {
    NSDictionary *user = HALoadUser();
    if (user.count == 0) {
        return @"{}";
    }
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT special_diets_json FROM users WHERE id=?", -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, [user[@"id"] intValue]);
    NSString *json = @"{}";
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        json = HAText(stmt, 0);
        if (json.length == 0) {
            json = @"{}";
        }
    }
    sqlite3_finalize(stmt);
    return json;
}

void HAAddWeightSample(double weight) {
    NSDictionary *user = HALoadUser();
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "INSERT INTO weight_history(user_id, day, weight) VALUES(?,?,?)", -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, user.count ? [user[@"id"] intValue] : 1);
    sqlite3_bind_text(stmt, 2, HATodayString().UTF8String, -1, SQLITE_TRANSIENT);
    sqlite3_bind_double(stmt, 3, weight);
    sqlite3_step(stmt);
    sqlite3_finalize(stmt);
}

NSArray<NSDictionary *> *HAWeightHistory(void) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB, "SELECT day, weight FROM weight_history ORDER BY id", -1, &stmt, nullptr);
    NSMutableArray *rows = [NSMutableArray array];
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        [rows addObject:@{@"day" : HAText(stmt, 0), @"weight" : @(sqlite3_column_double(stmt, 1))}];
    }
    sqlite3_finalize(stmt);
    return rows;
}

BOOL HASaveGeneratedRecipe(NSDictionary *recipe, NSError **error) {
    sqlite3_stmt *stmt = nullptr;
    sqlite3_prepare_v2(gDB,
                       "INSERT INTO recipes(name, description, category, prep_time, servings, calories, protein, fat, carbs, ingredients, instructions)"
                       " VALUES(?,?,?,?,1,?,?,?,?,?,?)",
                       -1, &stmt, nullptr);
    sqlite3_bind_text(stmt, 1, [recipe[@"name"] UTF8String] ?: "Рецепт", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, [recipe[@"details"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 3, [recipe[@"category"] UTF8String] ?: "lunch", -1, SQLITE_TRANSIENT);
    sqlite3_bind_int(stmt, 4, [recipe[@"prep_time"] intValue]);
    sqlite3_bind_double(stmt, 5, [recipe[@"calories"] doubleValue]);
    sqlite3_bind_double(stmt, 6, [recipe[@"protein"] doubleValue]);
    sqlite3_bind_double(stmt, 7, [recipe[@"fat"] doubleValue]);
    sqlite3_bind_double(stmt, 8, [recipe[@"carbs"] doubleValue]);
    sqlite3_bind_text(stmt, 9, [recipe[@"ingredients"] UTF8String] ?: "[]", -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 10, [recipe[@"instructions"] UTF8String] ?: "", -1, SQLITE_TRANSIENT);
    const int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    if (rc != SQLITE_DONE) {
        if (error) {
            *error = HASQLiteError(@"Не удалось сохранить рецепт");
        }
        return NO;
    }
    return YES;
}

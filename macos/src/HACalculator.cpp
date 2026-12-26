#include "HACalculator.hpp"

#include <cctype>
#include <cmath>
#include <map>

namespace ha {
namespace {

std::string trimCopy(const std::string &value) {
    size_t begin = 0;
    while (begin < value.size() && std::isspace(static_cast<unsigned char>(value[begin]))) {
        ++begin;
    }
    size_t end = value.size();
    while (end > begin && std::isspace(static_cast<unsigned char>(value[end - 1]))) {
        --end;
    }
    return value.substr(begin, end - begin);
}

std::string lowerCopy(std::string value) {
    for (char &ch : value) {
        ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
    }
    return value;
}

double roundTo(double value, int digits) {
    const double scale = std::pow(10.0, digits);
    return std::round(value * scale) / scale;
}

}  // namespace

double parseDecimal(const std::string &value) {
    std::string text = trimCopy(value);
    std::string cleaned;
    cleaned.reserve(text.size());
    for (char ch : text) {
        if (ch == ' ') {
            continue;
        }
        cleaned.push_back(ch == ',' ? '.' : ch);
    }
    if (cleaned.empty()) {
        throw std::invalid_argument("введите число");
    }
    try {
        size_t idx = 0;
        const double parsed = std::stod(cleaned, &idx);
        if (idx != cleaned.size()) {
            throw std::invalid_argument("введите число");
        }
        return parsed;
    } catch (const std::exception &) {
        throw std::invalid_argument("введите число");
    }
}

void validateAnthropometrics(int age, double height, double weight) {
    if (age < 13 || age > 100) {
        throw std::invalid_argument("Возраст должен быть от 13 до 100 лет");
    }
    if (height < 100 || height > 250) {
        throw std::invalid_argument("Рост должен быть от 100 до 250 см");
    }
    if (weight < 30 || weight > 300) {
        throw std::invalid_argument("Вес должен быть от 30 до 300 кг");
    }
}

double calculateBMR(const std::string &gender, int age, double height, double weight) {
    if (age <= 0 || height <= 0 || weight <= 0) {
        throw std::invalid_argument("Возраст, рост и вес должны быть положительными");
    }
    double bmr = (10.0 * weight) + (6.25 * height) - (5.0 * age);
    const std::string key = lowerCopy(trimCopy(gender));
    if (key == "male" || key == "мужской" || key == "м") {
        bmr += 5.0;
    } else if (key == "female" || key == "женский" || key == "ж") {
        bmr -= 161.0;
    } else {
        throw std::invalid_argument("Пол должен быть male или female");
    }
    return roundTo(bmr, 1);
}

double calculateTDEE(double bmr, const std::string &activityLevel) {
    static const std::map<std::string, double> kMultipliers = {
        {"sedentary", 1.2},
        {"light", 1.375},
        {"moderate", 1.55},
        {"active", 1.725},
        {"very_active", 1.9},
    };
    const auto it = kMultipliers.find(activityLevel);
    if (it == kMultipliers.end()) {
        throw std::invalid_argument("неизвестный уровень активности");
    }
    return roundTo(bmr * it->second, 1);
}

double calculateTargetCalories(double tdee, const std::string &goal) {
    static const std::map<std::string, double> kModifiers = {
        {"lose", -0.15},
        {"maintain", 0.0},
        {"gain", 0.15},
        {"healthy", 0.0},
    };
    const auto it = kModifiers.find(goal);
    if (it == kModifiers.end()) {
        throw std::invalid_argument("неизвестная цель питания");
    }
    return roundTo(tdee * (1.0 + it->second), 0);
}

Macros calculateMacros(double targetCalories) {
    Macros macros;
    macros.protein = roundTo((targetCalories * 0.25) / 4.0, 1);
    macros.fat = roundTo((targetCalories * 0.25) / 9.0, 1);
    macros.carbs = roundTo((targetCalories * 0.50) / 4.0, 1);
    return macros;
}

}  // namespace ha

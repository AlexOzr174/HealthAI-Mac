#pragma once

#include <stdexcept>
#include <string>

namespace ha {

struct Macros {
    double protein = 0;
    double fat = 0;
    double carbs = 0;
};

double parseDecimal(const std::string &value);
void validateAnthropometrics(int age, double height, double weight);
double calculateBMR(const std::string &gender, int age, double height, double weight);
double calculateTDEE(double bmr, const std::string &activityLevel);
double calculateTargetCalories(double tdee, const std::string &goal);
Macros calculateMacros(double targetCalories);

}  // namespace ha

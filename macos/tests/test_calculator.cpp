#include "HACalculator.hpp"

#include <cmath>
#include <iostream>

namespace {

int gFails = 0;

void expectNear(const char *name, double actual, double expected) {
    if (std::fabs(actual - expected) > 0.05) {
        std::cerr << "FAIL " << name << ": got " << actual << " expected " << expected << "\n";
        ++gFails;
    }
}

void expectThrow(const char *name, void (*fn)()) {
    try {
        fn();
        std::cerr << "FAIL " << name << ": expected exception\n";
        ++gFails;
    } catch (const std::exception &) {
    }
}

}  // namespace

int main() {
    expectNear("bmr male", ha::calculateBMR("male", 30, 178, 85), 1817.5);
    expectNear("tdee", ha::calculateTDEE(1817.5, "moderate"), 2817.1);
    expectNear("target lose", ha::calculateTargetCalories(2817.1, "lose"), 2395.0);
    const ha::Macros macros = ha::calculateMacros(2395.0);
    expectNear("protein", macros.protein, 149.7);
    expectNear("fat", macros.fat, 66.5);
    expectNear("carbs", macros.carbs, 299.4);
    expectNear("comma", ha::parseDecimal("85,5"), 85.5);
    expectThrow("bad number", [] { ha::parseDecimal("abc"); });
    expectThrow("age", [] { ha::validateAnthropometrics(10, 178, 85); });
    if (gFails) {
        std::cerr << gFails << " checks failed\n";
        return 1;
    }
    std::cout << "calculator ok\n";
    return 0;
}

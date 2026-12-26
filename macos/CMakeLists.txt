cmake_minimum_required(VERSION 3.20)
project(HealthAIMac LANGUAGES CXX OBJCXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_STANDARD 17)
set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "Apple Silicon only" FORCE)
set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "Minimum macOS for M-series" FORCE)

add_executable(HealthAI MACOSX_BUNDLE
    src/main.mm
    src/HACalculator.cpp
    src/HAPaths.mm
    src/HADatabase.mm
    src/HAVision.mm
    src/HAServices.mm
    src/HAModels.mm
    src/HAModules.mm
    src/HAAppDelegate.mm
    src/HAMainController.mm
)

target_include_directories(HealthAI PRIVATE src)
target_compile_options(HealthAI PRIVATE -fobjc-arc -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(HealthAI PRIVATE
    "-framework AppKit"
    "-framework Foundation"
    "-framework Vision"
    "-framework CoreImage"
    "-framework UserNotifications"
    sqlite3
)

set_target_properties(HealthAI PROPERTIES
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist"
    MACOSX_BUNDLE_BUNDLE_NAME "HealthAI"
    MACOSX_BUNDLE_GUI_IDENTIFIER "com.healthai.macos"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "1.0.0"
    MACOSX_BUNDLE_BUNDLE_VERSION "1.0.0"
    OUTPUT_NAME "HealthAI"
)

add_executable(healthai_calc_test
    src/HACalculator.cpp
    tests/test_calculator.cpp
)
target_include_directories(healthai_calc_test PRIVATE src)

add_executable(healthai_vision_test
    tests/test_vision.mm
    src/HACalculator.cpp
    src/HAPaths.mm
    src/HADatabase.mm
    src/HAVision.mm
)
target_include_directories(healthai_vision_test PRIVATE src)
target_compile_options(healthai_vision_test PRIVATE -fobjc-arc)
target_link_libraries(healthai_vision_test PRIVATE
    "-framework AppKit"
    "-framework Foundation"
    "-framework Vision"
    sqlite3
)

add_executable(healthai_stress_test
    tests/test_stress.mm
    src/HACalculator.cpp
    src/HAPaths.mm
    src/HADatabase.mm
    src/HAModules.mm
)
target_include_directories(healthai_stress_test PRIVATE src)
target_compile_options(healthai_stress_test PRIVATE -fobjc-arc)
target_link_libraries(healthai_stress_test PRIVATE
    "-framework AppKit"
    "-framework Foundation"
    "-framework UserNotifications"
    sqlite3
)

add_executable(healthai_models_test
    tests/test_models.mm
    src/HACalculator.cpp
    src/HAPaths.mm
    src/HAModels.mm
    src/HAVision.mm
    src/HADatabase.mm
)
target_include_directories(healthai_models_test PRIVATE src)
target_compile_options(healthai_models_test PRIVATE -fobjc-arc)
target_link_libraries(healthai_models_test PRIVATE
    "-framework AppKit"
    "-framework Foundation"
    "-framework Vision"
    sqlite3
)

add_executable(healthai_modules_test
    tests/test_modules.mm
    src/HACalculator.cpp
    src/HAPaths.mm
    src/HADatabase.mm
    src/HAModules.mm
)
target_include_directories(healthai_modules_test PRIVATE src)
target_compile_options(healthai_modules_test PRIVATE -fobjc-arc)
target_link_libraries(healthai_modules_test PRIVATE
    "-framework AppKit"
    "-framework Foundation"
    "-framework UserNotifications"
    sqlite3
)

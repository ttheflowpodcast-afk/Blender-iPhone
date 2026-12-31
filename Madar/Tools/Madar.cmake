# Included after the genuine Blender application target is defined.
set(MADAR_ROOT "${CMAKE_SOURCE_DIR}/madar-native")
if(WITH_OPENIMAGEDENOISE OR WITH_CYCLES_DEVICE_OPTIX)
  message(FATAL_ERROR "Madar excludes neural denoising libraries.")
endif()
if(NOT WITH_PYTHON OR NOT WITH_METAL_BACKEND OR NOT WITH_CYCLES)
  message(FATAL_ERROR "Missing required engine features")
endif()
enable_language(Swift)
file(GLOB MADAR_SWIFT "${MADAR_ROOT}/App/*.swift")
add_library(MadarUI STATIC ${MADAR_SWIFT})
set_target_properties(MadarUI PROPERTIES
  COMPILE_OPTIONS ""
  COMPILE_DEFINITIONS ""
  XCODE_ATTRIBUTE_SWIFT_VERSION "5.0"
  XCODE_ATTRIBUTE_SWIFT_OBJC_BRIDGING_HEADER "${MADAR_ROOT}/Studio.h"
  XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "26.0"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1")
target_sources(blender PRIVATE "${MADAR_ROOT}/Module.cc")
target_include_directories(blender PRIVATE ${PYTHON_INCLUDE_DIR} ${PYTHON_INCLUDE_DIRS} "${LIBDIR}/python/include/python${PYTHON_VERSION}")
target_link_libraries(blender PRIVATE MadarUI "-framework SwiftUI" "-framework UIKit"
  "-framework ARKit" "-framework CoreMotion" "-framework AVFoundation" "-framework UniformTypeIdentifiers"
  "-framework FoundationModels" "-framework CoreML" "-framework NaturalLanguage" "-framework Accelerate" "-framework CoreVideo" "-framework ImageIO" "-framework CoreMedia" "-framework Network" "-framework CryptoKit" "-framework Security" "-framework CoreImage")
set_target_properties(blender PROPERTIES
  XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "26.0"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1"
  XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "org.madar.editor"
  XCODE_ATTRIBUTE_ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES YES
  XCODE_ATTRIBUTE_LIBRARY_SEARCH_PATHS "$(inherited) $(TOOLCHAIN_DIR)/usr/lib/swift/$(PLATFORM_NAME) $(SDKROOT)/usr/lib/swift"
  XCODE_GENERATE_SCHEME TRUE)
set(MADAR_RES "${MADAR_ROOT}/Resources")
add_custom_command(TARGET blender POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${MADAR_RES}/Models.json" "${MADAR_RES}/Workflows.json" "${MADAR_RES}/RuntimeModels.json" "${MADAR_RES}/PrivacyInfo.xcprivacy" "${MADAR_RES}/Kora.png" "${MADAR_RES}/Kora.blend" "$<TARGET_BUNDLE_DIR:blender>"
  COMMAND xcrun xcstringstool compile "${MADAR_RES}/Localizable.xcstrings" --output-directory "$<TARGET_BUNDLE_DIR:blender>"
  VERBATIM)

# XCTest has its own product. It never goes into the device bundle.
if(APPLE_TARGET_DEVICE STREQUAL "ios-simulator")
  add_library(MadarUITests MODULE EXCLUDE_FROM_ALL "${MADAR_ROOT}/MadarUITests.swift")
  set_target_properties(MadarUITests PROPERTIES
    COMPILE_OPTIONS "" COMPILE_DEFINITIONS ""
    BUNDLE TRUE BUNDLE_EXTENSION xctest
    PREFIX "" OUTPUT_NAME "MadarUITests"
    XCODE_PRODUCT_TYPE "com.apple.product-type.bundle.ui-testing"
    XCODE_EXPLICIT_FILE_TYPE "wrapper.cfbundle"
    XCODE_GENERATE_SCHEME TRUE
    XCODE_ATTRIBUTE_GENERATE_INFOPLIST_FILE YES
    XCODE_ATTRIBUTE_SWIFT_VERSION "5.0"
    XCODE_ATTRIBUTE_ENABLE_TESTING_SEARCH_PATHS YES
    XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "org.madar.editor.uitests"
    XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "26.0"
    XCODE_ATTRIBUTE_TEST_TARGET_NAME "Madar"
    XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1")
  add_dependencies(MadarUITests blender)
endif()

# Source builds consume the exact same pinned device products as Kit.
if(APPLE_TARGET_DEVICE STREQUAL "ios")
  if(NOT EXISTS "$ENV{MADAR_RUNTIME}/Qwen.o")
    message(FATAL_ERROR "Run runtime-build.sh build for arm64 iOS first")
  endif()
  target_compile_options(MadarUI PRIVATE "-DMADAR_QWEN" "-I$ENV{MADAR_RUNTIME}")
  target_sources(blender PRIVATE "$ENV{MADAR_RUNTIME}/Qwen.o")
  target_link_libraries(blender PRIVATE "$ENV{MADAR_RUNTIME}/libWhisperKit.a" "$ENV{MADAR_RUNTIME}/libArgmaxCore.a" "$ENV{MADAR_RUNTIME}/llama.framework")
  set_property(TARGET blender APPEND PROPERTY XCODE_EMBED_FRAMEWORKS "$ENV{MADAR_RUNTIME}/llama.framework")
  set_property(TARGET blender APPEND PROPERTY BUILD_RPATH "@executable_path/Frameworks")
  add_custom_command(TARGET blender POST_BUILD
    COMMAND /bin/cp "$ENV{MADAR_RUNTIME}/Whisper-LICENSE.txt" "$ENV{MADAR_RUNTIME}/llama-LICENSE.txt" "$<TARGET_BUNDLE_DIR:blender>")
endif()

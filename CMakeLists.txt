cmake_minimum_required(VERSION 3.20)

set(KLASH_VERSION 0.0.1)
project(klash LANGUAGES CXX VERSION ${KLASH_VERSION})

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -Wall -Werror")
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_INCLUDE_CURRENT_DIR ON)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(REQUIRED_QT_VERSION 6.5)
set(REQUIRED_KF6_VERSION 6.0)

# The embedded core archive is built before configuring (README); without
# it configure would pass and only the link would fail, cryptically
if(NOT EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/clash/clash.a)
    message(FATAL_ERROR "clash/clash.a is missing - build it first:\n  (cd clash && python3 build_clash.py)")
endif()

if(ANDROID)
    set(ANDROID_PACKAGE_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/android_files)
    set(ANDROID_ABIS "arm64-v8a")

    find_package(Qt6 ${REQUIRED_QT_VERSION} REQUIRED NO_MODULE COMPONENTS QuickControls2 Core)
else()
    find_package(Qt6 ${REQUIRED_QT_VERSION} REQUIRED NO_MODULE COMPONENTS Widgets)
endif()

find_package(Qt6 ${REQUIRED_QT_VERSION} REQUIRED NO_MODULE COMPONENTS Qml Quick Concurrent)
find_package(ECM ${REQUIRED_KF6_VERSION} REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

find_package(KF6 ${REQUIRED_KF6_VERSION} REQUIRED COMPONENTS I18n CoreAddons)

find_package(MauiKit4 REQUIRED)

if(UNIX AND NOT APPLE AND NOT ANDROID)
    include(KDEInstallDirs)
    include(KDECMakeSettings)
    include(ECMInstallIcons)
    include(ECMAddAppIcon)
endif()

#include(KDECompilerSettings NO_POLICY_SCOPE) //this makes android app launch crash by not finding the main method
include(KDEClangFormat)
include(ECMSetupVersion)
include(ECMSourceVersionControl)
include(FeatureSummary)

if(${ECM_SOURCE_UNDER_VERSION_CONTROL})
    execute_process(
        COMMAND git rev-parse --abbrev-ref HEAD
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
        OUTPUT_VARIABLE GIT_BRANCH
        OUTPUT_STRIP_TRAILING_WHITESPACE
        )

    # Get the latest abbreviated commit hash of the working branch
    execute_process(
        COMMAND git log -1 --format=%h
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
        OUTPUT_VARIABLE GIT_COMMIT_HASH
        OUTPUT_STRIP_TRAILING_WHITESPACE
        )

    add_definitions(-DGIT_COMMIT_HASH="${GIT_COMMIT_HASH}")
    add_definitions(-DGIT_BRANCH="${GIT_BRANCH}")

else()
    add_definitions(-DGIT_COMMIT_HASH="${KLASH_VERSION}")
    add_definitions(-DGIT_BRANCH="Stable")
endif()

ecm_setup_version(${KLASH_VERSION}
    VARIABLE_PREFIX KLASH
    VERSION_HEADER "${CMAKE_CURRENT_BINARY_DIR}/klash_version.h"
    )

add_subdirectory(src)

if(NOT ANDROID)
    add_subdirectory(tests/snapshot EXCLUDE_FROM_ALL)
    enable_testing()
    add_subdirectory(tests/unit EXCLUDE_FROM_ALL)
endif()


if(UNIX AND NOT APPLE AND NOT ANDROID)
    if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.klash.desktop)
        install(FILES org.kde.klash.desktop DESTINATION ${KDE_INSTALL_APPDIR})
    endif()
    if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.klash.metainfo.xml)
        install(FILES org.kde.klash.metainfo.xml DESTINATION ${KDE_INSTALL_METAINFODIR})
    endif()
endif()

feature_summary(WHAT ALL   FATAL_ON_MISSING_REQUIRED_PACKAGES)

file(GLOB_RECURSE ALL_CLANG_FORMAT_SOURCE_FILES *.cpp *.h)
kde_clang_format(${ALL_CLANG_FORMAT_SOURCE_FILES})

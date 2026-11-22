# Mobile UI target: pure Qt Quick Controls (no MauiKit/KF6) so it can be
# cross-compiled for Android and iOS with just a Qt mobile kit. Shares all
# backend C++ with the desktop app.
# Works standalone (-S src/mobile) and as a subdirectory of the desktop app
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    cmake_minimum_required(VERSION 3.20)
    project(klash_mobile LANGUAGES CXX)
    set(KLASH_SRC "${CMAKE_CURRENT_LIST_DIR}/..")
    set(KLASH_CLASH "${KLASH_SRC}/../clash")
else()
    set(KLASH_SRC "${CMAKE_SOURCE_DIR}/src")
    set(KLASH_CLASH "${CMAKE_SOURCE_DIR}/clash")
endif()

# The desktop root CMakeLists sets these; standalone builds need them too
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(mobile_SRCS
    mobile_main.cpp
    ${KLASH_SRC}/helpers/KlashCore.cpp
    ${KLASH_SRC}/helpers/ProfileController.cpp
    # system proxy helpers need QProcess, which iOS forbids
    $<$<NOT:$<PLATFORM_ID:iOS>>:${KLASH_SRC}/helpers/MacOSDesktopProxyHelper.cpp>
    $<$<NOT:$<PLATFORM_ID:iOS>>:${KLASH_SRC}/helpers/UnixDesktopProxyHelper.cpp>
    ${KLASH_SRC}/models/ProxiesModel.cpp
    ${KLASH_SRC}/models/ProxyGroupModel.cpp
    ${KLASH_SRC}/models/ConnectionsModel.cpp
    ${KLASH_SRC}/models/LogModel.cpp
    ${KLASH_SRC}/models/RulesModel.cpp
    ${KLASH_SRC}/log/KlashRedirectLog.cpp
    # AUTORCC embeds the mobile QML
    ${CMAKE_CURRENT_SOURCE_DIR}/mobile.qrc
    ${KLASH_SRC}/lib_assets.qrc
    )

# Plain add_executable: Android/iOS packaging goes through qmake
# (klash_mobile.pro); this CMake target is for desktop development runs
add_executable(klash_mobile ${mobile_SRCS})

set_target_properties(klash_mobile PROPERTIES
    MACOSX_BUNDLE TRUE
    MACOSX_BUNDLE_GUI_IDENTIFIER "org.maui.klash"
    MACOSX_BUNDLE_BUNDLE_VERSION "0.0.1"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "0.0.1"
    XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "org.maui.klash")

# The Go core arrives as a c-shared library per platform; the desktop
# host build links the c-archive, mobile cross builds link the .so
if(NOT KLASH_CORE_LIB)
    set(KLASH_CORE_LIB "${KLASH_CLASH}/clash.a" CACHE FILEPATH
        "Prebuilt core library to link")
endif()

if(KLASH_CORE_LIB MATCHES "\\.so$")
    add_library(clashcore SHARED IMPORTED)
    set_target_properties(clashcore PROPERTIES IMPORTED_LOCATION "${KLASH_CORE_LIB}")
    set(QT_ANDROID_EXTRA_LIBS "${KLASH_CORE_LIB}")
endif()

target_include_directories(klash_mobile PRIVATE
    ${CMAKE_SOURCE_DIR}/src
    ${KLASH_SRC}/helpers
    ${KLASH_SRC}/models
    ${KLASH_SRC}/log
    ${KLASH_CLASH})

find_package(Qt6 REQUIRED COMPONENTS QuickControls2)

target_link_libraries(klash_mobile
    Qt6::Quick Qt6::Qml Qt6::QuickControls2 Qt6::Network)

target_link_libraries(klash_mobile pthread)

if(KLASH_CORE_LIB MATCHES "\\.so$")
    target_link_libraries(klash_mobile clashcore)
else()
    target_link_libraries(klash_mobile ${KLASH_CORE_LIB})
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    # Static Qt: link the QML plugins the mobile UI imports
    set(_qtqml "${CMAKE_PREFIX_PATH}/qml")
    foreach(plug
        QtQuick/libqtquick2plugin
        QtQuick/Window/libquickwindowplugin
        QtQuick/Layouts/libqquicklayoutsplugin
        QtQml/Models/libmodelsplugin
        QtQml/WorkerScript/libworkerscriptplugin
        QtQuick/Controls/libqtquickcontrols2plugin
        QtQuick/Templates/libqtquicktemplates2plugin
        QtQuick/Controls/impl/libqtquickcontrols2implplugin
        QtQuick/Controls/iOS/libqtquickcontrols2iosstyleplugin
        QtQuick/Controls/iOS/impl/libqtquickcontrols2iosstyleimplplugin
        QtQuick/Controls/Basic/libqtquickcontrols2basicstyleplugin
        QtQuick/Controls/Basic/impl/libqtquickcontrols2basicstyleimplplugin
        QtQuick/Shapes/libqmlshapesplugin
        QtQuick/Effects/libeffectsplugin)
        target_link_libraries(klash_mobile "${_qtqml}/${plug}.a")
    endforeach()
endif()

if(APPLE AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    target_link_libraries(klash_mobile
        "-framework CoreFoundation" "-framework Security")
elseif(UNIX AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS" AND NOT ANDROID)
    target_link_libraries(klash_mobile resolv)
endif()

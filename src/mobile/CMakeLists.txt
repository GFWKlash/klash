# Mobile UI target: pure Qt Quick Controls (no MauiKit/KF6) so it can be
# cross-compiled for Android and iOS with just a Qt mobile kit. Shares all
# backend C++ with the desktop app.
#
# Standalone usage (Android):
#   cmake -S src/mobile -B build-android \
#     -DCMAKE_TOOLCHAIN_FILE=$NDK/build/cmake/android.toolchain.cmake \
#     -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 \
#     -DQT_HOST_PATH=$HOME/Qt-mobile/6.12.1/macos \
#     -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.12.1/android_arm64_v8a \
#     -DKLASH_CORE_LIB=$PWD/clash/libclash-android-arm64.so
#
# Standalone usage (iOS simulator, native arm64: needs Qt 6.12+, the first
# release with an arm64 simulator kit; see docs/MOBILE.md):
#   cmake -S src/mobile -B build-ios-sim \
#     -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphonesimulator \
#     -DCMAKE_OSX_ARCHITECTURES=arm64 \
#     -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.12.1/ios_simulator_arm64 \
#     -DCMAKE_FIND_ROOT_PATH=$HOME/Qt-mobile/6.12.1/ios_simulator_arm64 \
#     -DQT_HOST_PATH=$HOME/Qt-mobile/6.12.1/macos \
#     -DKLASH_CORE_LIB=$PWD/clash/clash-ios-sim-arm64.a
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    cmake_minimum_required(VERSION 3.20)
    # Without it CMake targets the SDK's own version (iOS 27.x), which no
    # older iPhone can install. 18.0 is the oldest iOS Qt 6.12 supports.
    # Must be set before project()
    if(CMAKE_SYSTEM_NAME STREQUAL "iOS" AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
        set(CMAKE_OSX_DEPLOYMENT_TARGET "18.0" CACHE STRING "Oldest iOS version the app runs on")
    endif()
    # Keep in step with KLASH_VERSION in the desktop root CMakeLists
    project(klash_mobile LANGUAGES CXX VERSION 0.0.1)
    set(KLASH_SRC "${CMAKE_CURRENT_LIST_DIR}/..")
    set(KLASH_CLASH "${KLASH_SRC}/../clash")
else()
    set(KLASH_SRC "${CMAKE_SOURCE_DIR}/src")
    set(KLASH_CLASH "${CMAKE_SOURCE_DIR}/clash")
endif()

# The desktop root CMakeLists sets these; standalone builds need them too
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

include(${KLASH_SRC}/core/backend.cmake)

set(mobile_SRCS
    mobile_main.cpp
    ${KLASH_BACKEND_SRCS}
    ${KLASH_SRC}/lib_assets.qrc
    )
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    list(APPEND mobile_SRCS
        ${KLASH_SRC}/core/VpnController_ios.mm
        ${KLASH_SRC}/core/KlashPaths_ios.mm)
    # The Objective-C++ code keeps NE objects in C++ members and blocks:
    # without ARC nothing retains them and they are freed under us
    set_source_files_properties(
        ${KLASH_SRC}/core/VpnController_ios.mm
        ${KLASH_SRC}/core/KlashPaths_ios.mm
        PROPERTIES COMPILE_OPTIONS -fobjc-arc)
endif()

# qt_add_executable + manual finalization: finalize wires in the static
# QML plugins with their init objects BEFORE our own links, avoiding the
# keyword/plain signature mix that broke earlier attempts
find_package(Qt6 REQUIRED COMPONENTS Quick QuickControls2 Network)
# Android path properties hold plain paths, never generator expressions
if(QT_KNOWN_POLICY_QTP0002)
    qt_policy(SET QTP0002 NEW)
endif()
qt_add_executable(klash_mobile ${mobile_SRCS} MANUAL_FINALIZATION)

# Shared UI components live in the desktop source tree; both builds compile
# them into their own module. QT_RESOURCE_ALIAS keeps the file flat next to
# the page files so same-directory type resolution finds it.
set_source_files_properties(${KLASH_SRC}/components/Snackbar.qml PROPERTIES
    QT_RESOURCE_ALIAS Snackbar.qml)
set_source_files_properties(${KLASH_SRC}/components/EmptyState.qml PROPERTIES
    QT_RESOURCE_ALIAS EmptyState.qml)

qt_add_qml_module(klash_mobile
    URI org.maui.klash.mobile
    VERSION 1.0
    QML_FILES
        MobileMain.qml
        MobileHome.qml
        MobileProxies.qml
        MobileProfiles.qml
        MobileData.qml
        MobileSettings.qml
        ModeSelector.qml
        SegmentedControl.qml
        ActionButton.qml
        ListRow.qml
        NodeRow.qml
        ${KLASH_SRC}/components/Snackbar.qml
        ${KLASH_SRC}/components/EmptyState.qml
    RESOURCES
        icons/home.svg
        icons/proxies.svg
        icons/profiles.svg
        icons/data.svg
        icons/settings.svg
        icons/chevron.svg
        icons/back.svg
        icons/check.svg
        icons/blank.svg
    RESOURCE_PREFIX "/"
    OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/klash_mobile_qml")

set_target_properties(klash_mobile PROPERTIES
    MACOSX_BUNDLE TRUE
    MACOSX_BUNDLE_GUI_IDENTIFIER "org.maui.klash"
    MACOSX_BUNDLE_BUNDLE_VERSION "0.0.1"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "0.0.1")

# The Go core arrives as a c-shared library per platform; the desktop
# host build links the c-archive, mobile cross builds link the .so
if(NOT KLASH_CORE_LIB)
    set(KLASH_CORE_LIB "${KLASH_CLASH}/clash.a" CACHE FILEPATH
        "Prebuilt core library to link")
endif()

if(KLASH_CORE_LIB MATCHES "\\.so$")
    add_library(clashcore SHARED IMPORTED)
    set_target_properties(clashcore PROPERTIES IMPORTED_LOCATION "${KLASH_CORE_LIB}")
    # Qt's android deployer bundles this library into the APK
    set_target_properties(klash_mobile PROPERTIES
        QT_ANDROID_EXTRA_LIBS "${KLASH_CORE_LIB}")
endif()

if(ANDROID)
    # Manifest with the VPN service and the QtActivity subclass, plus the
    # Java side of the VPN (org.maui.klash.*). The version comes from the
    # project, the code from the build date and hour (yyMMddHH, an int
    # under 2^31), so a rebuild outranks the last one on the device unless
    # both fall in the same hour.
    string(TIMESTAMP KLASH_ANDROID_VERSION_CODE "%y%m%d%H")
    set_target_properties(klash_mobile PROPERTIES
        QT_ANDROID_PACKAGE_SOURCE_DIR "${KLASH_SRC}/../android_files"
        QT_ANDROID_TARGET_SDK_VERSION 35
        QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
        QT_ANDROID_VERSION_CODE "${KLASH_ANDROID_VERSION_CODE}")
endif()

target_include_directories(klash_mobile PRIVATE
    ${KLASH_BACKEND_INCLUDES}
    ${KLASH_CLASH})

qt_finalize_executable(klash_mobile)

target_link_libraries(klash_mobile PRIVATE
    Qt6::Quick Qt6::Qml Qt6::QuickControls2 Qt6::Network)

if(KLASH_CORE_LIB MATCHES "\\.so$")
    target_link_libraries(klash_mobile PRIVATE clashcore)
else()
    target_link_libraries(klash_mobile PRIVATE ${KLASH_CORE_LIB})
endif()

# Android's libc provides pthreads; there is no separate libpthread
if(NOT ANDROID)
    target_link_libraries(klash_mobile PRIVATE pthread)
endif()

# iOS static Qt: every QML plugin archive and every module framework must
# be force-loaded — ld cannot resolve symbols inside the ar-archive slice
# of a fat framework, and the static QML plugin registrations (Q_IMPORT_
# PLUGIN above) only pull their own members
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(_qtqml "${CMAKE_PREFIX_PATH}/qml")
    set(_qtlib "${CMAKE_PREFIX_PATH}/lib")
    set(_plugins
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
    foreach(plug ${_plugins})
        target_link_libraries(klash_mobile PRIVATE "-Wl,-force_load,${_qtqml}/${plug}.a")
    endforeach()
    foreach(fw QtQuickControls2IOSStyleImpl QtQuickControls2Impl
               QtQuickControls2Basic QtQuickControls2BasicStyleImpl
               QtQuickTemplates2 QtQuickLayouts
               QtQuickShapes QtQuickEffects QtQuick QtQmlMeta
               QtQmlWorkerScript QtOpenGL QtGui QtQml)
        target_link_libraries(klash_mobile PRIVATE
            "-Wl,-force_load,${_qtlib}/${fw}.framework/${fw}")
    endforeach()
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(KLASH_IOS "${KLASH_SRC}/../ios")
    target_link_libraries(klash_mobile PRIVATE "-framework NetworkExtension")
    set_target_properties(klash_mobile PROPERTIES
        XCODE_ATTRIBUTE_CODE_SIGN_ENTITLEMENTS "${KLASH_IOS}/Klash.entitlements")

    # Network Extension running the core while the VPN is up. It links
    # the same core archive and talks to it through klash_core.h only.
    add_executable(KlashTunnel MACOSX_BUNDLE ${KLASH_IOS}/KlashTunnel/PacketTunnelProvider.m)
    set_target_properties(KlashTunnel PROPERTIES
        BUNDLE_EXTENSION appex
        MACOSX_BUNDLE_INFO_PLIST "${KLASH_IOS}/KlashTunnel/Info.plist"
        XCODE_PRODUCT_TYPE com.apple.product-type.app-extension
        XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "org.maui.klash.tunnel"
        XCODE_ATTRIBUTE_CODE_SIGN_ENTITLEMENTS "${KLASH_IOS}/KlashTunnel/KlashTunnel.entitlements")
    target_compile_options(KlashTunnel PRIVATE -fobjc-arc)
    target_include_directories(KlashTunnel PRIVATE ${KLASH_CLASH})
    # App extensions start in NSExtensionMain, not main()
    target_link_options(KlashTunnel PRIVATE -e _NSExtensionMain)
    target_link_libraries(KlashTunnel PRIVATE ${KLASH_CORE_LIB}
        "-framework NetworkExtension" "-framework Foundation"
        "-framework CoreFoundation" "-framework Security" resolv)

    # Embed the extension: Xcode does it natively, other generators copy
    # the bundle into PlugIns after the app is linked
    if(CMAKE_GENERATOR STREQUAL "Xcode")
        set_target_properties(klash_mobile PROPERTIES XCODE_EMBED_APP_EXTENSIONS KlashTunnel)
    else()
        add_dependencies(klash_mobile KlashTunnel)
        add_custom_command(TARGET klash_mobile POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_BUNDLE_DIR:klash_mobile>/PlugIns"
            COMMAND ${CMAKE_COMMAND} -E copy_directory "$<TARGET_BUNDLE_DIR:KlashTunnel>"
                    "$<TARGET_BUNDLE_DIR:klash_mobile>/PlugIns/KlashTunnel.appex")
    endif()
endif()

if(APPLE AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    target_link_libraries(klash_mobile PRIVATE
        "-framework CoreFoundation" "-framework Security")
elseif(UNIX AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS" AND NOT ANDROID)
    target_link_libraries(klash_mobile PRIVATE resolv)
endif()

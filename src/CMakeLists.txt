# Copyright 2021 GFWK <gofuwako@gmail.com>
#
# SPDX-License-Identifier: GPL-3.0-or-later


set(KLASH_SRC ${CMAKE_CURRENT_SOURCE_DIR})
include(core/backend.cmake)

set(klash_SRCS
    main.cpp
    ${KLASH_BACKEND_SRCS}
    )

if(APPLE)
    # Leaves the Dock while the window is closed, so the app can live in
    # the tray alone, and brings the window back when the app is opened
    # again
    list(APPEND klash_SRCS helpers/MacOSDock.mm helpers/MacOSReopen.mm)
endif()

set(klash_ASSETS
    lib_assets.qrc
    )

qt6_add_resources(klash_QML_QRC qml.qrc)

if(ANDROID)
    add_library(${PROJECT_NAME} SHARED
        ${klash_SRCS}
        ${klash_ASSETS}
        ${klash_QML_QRC}
        )
else()
    add_executable(${PROJECT_NAME}
        ${klash_SRCS}
        ${klash_ASSETS}
        ${klash_QML_QRC}
        )
endif()

if (ANDROID)
    target_link_libraries(${PROJECT_NAME} Qt6::QuickControls2)
else()
    target_link_libraries(${PROJECT_NAME} Qt6::Widgets)
endif()

target_include_directories(${PROJECT_NAME} PUBLIC
    ${CMAKE_SOURCE_DIR}/clash/
    ${KLASH_BACKEND_INCLUDES})

if(NOT ANDROID)
    add_subdirectory(mobile EXCLUDE_FROM_ALL)
endif()

target_compile_definitions(${PROJECT_NAME}
    PRIVATE $<$<OR:$<CONFIG:Debug>,$<CONFIG:RelWithDebInfo>>:QT_QML_DEBUG>)

# Extra QML import directory for QML modules installed outside the Qt install
# (e.g. MauiKit4 from a source-built prefix: tools/setup_macos_deps.sh)
set(KLASH_QML_IMPORT_DIR "" CACHE PATH "Extra QML import directory")
if(KLASH_QML_IMPORT_DIR)
    target_compile_definitions(${PROJECT_NAME}
        PRIVATE KLASH_QML_IMPORT_DIR="${KLASH_QML_IMPORT_DIR}")
endif()

target_link_libraries(${PROJECT_NAME}
    MauiKit4
    Qt6::Quick Qt6::Qml Qt6::Network
    KF6::CoreAddons KF6::I18n)

# Link to the embedded mihomo core (cgo c-archive)
target_link_libraries(${PROJECT_NAME} ${CMAKE_SOURCE_DIR}/clash/clash.a pthread)

if(APPLE)
    # Required by the Go runtime archive on Darwin
    target_link_libraries(${PROJECT_NAME}
        "-framework CoreFoundation" "-framework Security" "-framework AppKit")
elseif(UNIX)
    # Required by the Go runtime archive on Linux
    target_link_libraries(${PROJECT_NAME} resolv)
endif()

if(UNIX AND NOT APPLE AND NOT ANDROID)
    install(TARGETS ${PROJECT_NAME} ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
    if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/assets/klash.svg)
        install(FILES assets/klash.svg DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/scalable/apps)
    endif()
endif()

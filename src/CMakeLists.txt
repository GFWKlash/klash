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

    if(APPLE)
        # An app bundle, which is how the system knows an app by its name and
        # icon: a bare executable gets a generic icon in the Dock. The
        # identifier is the organization domain (KLASH_URI in main.cpp), so
        # the settings and the data stay where they are.
        set_target_properties(${PROJECT_NAME} PROPERTIES
            OUTPUT_NAME "Klash"
            MACOSX_BUNDLE TRUE
            MACOSX_BUNDLE_ICON_FILE klash.icns
            MACOSX_BUNDLE_INFO_PLIST ${CMAKE_CURRENT_SOURCE_DIR}/macos/Info.plist.in
            MACOSX_BUNDLE_GUI_IDENTIFIER "org.maui.klash"
            MACOSX_BUNDLE_BUNDLE_NAME "Klash"
            MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
            MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}")
        # Goes into Contents/Resources for the plist to point at
        set_source_files_properties(assets/klash.icns PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
        target_sources(${PROJECT_NAME} PRIVATE assets/klash.icns)
    endif()

    if(WIN32)
        # Klash.exe, with the icon Explorer, the taskbar and the title bar
        # show for it, and its version in the file properties. The icon is
        # the one of the bundle above, on a tile squared off for Windows.
        set_target_properties(${PROJECT_NAME} PROPERTIES
            OUTPUT_NAME "Klash"
            WIN32_EXECUTABLE TRUE)
        # The resource compiler of the toolchain; a GUI executable keeps no
        # console, so qWarning goes nowhere unless one is asked for
        enable_language(RC)
        string(REPLACE "." "," KLASH_VERSION_COMMA "${PROJECT_VERSION}")
        # Named in full in the resource script: it is compiled from the
        # build tree, and the icon is not under that
        set(KLASH_ICO "${CMAKE_CURRENT_SOURCE_DIR}/assets/klash.ico")
        configure_file(windows/klash.rc.in "${CMAKE_CURRENT_BINARY_DIR}/klash.rc" @ONLY)
        target_sources(${PROJECT_NAME} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/klash.rc")
    endif()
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

if(UNIX AND NOT APPLE AND NOT ANDROID)
    # MauiKit registers the QML types it declares in C++ (Theme, Handy, CSD,
    # ...) in its library, and the engine finds them by name once that
    # library is in the process. Today it is, for MauiApp alone; the GNU
    # linker's --as-needed would drop it if that use ever went, and every
    # Maui.* type would go missing with it. So the dependency is kept on
    # purpose, around the library itself, rather than by what main.cpp
    # happens to call.
    target_link_libraries(${PROJECT_NAME}
        "-Wl,--no-as-needed" MauiKit4 "-Wl,--as-needed")
endif()

# Link to the embedded mihomo core (cgo c-archive)
target_link_libraries(${PROJECT_NAME} ${CMAKE_SOURCE_DIR}/clash/clash.a pthread)

if(APPLE)
    # Required by the Go runtime archive on Darwin (resolv for res_9_n* in Go >= 1.25)
    target_link_libraries(${PROJECT_NAME}
        "-framework CoreFoundation" "-framework Security" "-framework AppKit" resolv)
elseif(WIN32)
    # Required by the Go runtime and mihomo archive on Windows (MinGW), and
    # by the system proxy helper
    target_link_libraries(${PROJECT_NAME} ws2_32 winmm ntdll iphlpapi crypt32 userenv
        ${KLASH_SYSTEM_PROXY_LIBRARIES})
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

if(APPLE AND NOT ANDROID AND KLASH_QML_IMPORT_DIR)
    # ninja klash_deploy: a copy of the bundle that runs on other Macs, with
    # everything it needs inside, signed and zipped, in <build>/deploy
    # (tools/macos_deploy.cmake.in). It takes a while, so it is not part of
    # the ordinary build. The KDE frameworks and MauiKit are deployed from
    # wherever they were installed, which is what KLASH_QML_IMPORT_DIR is
    # under.
    get_filename_component(KLASH_DEPLOY_KDE_DIR "${KLASH_QML_IMPORT_DIR}/../.." ABSOLUTE)
    get_filename_component(KLASH_DEPLOY_QT_LIB_DIR "${Qt6_DIR}/../../lib" ABSOLUTE)
    set(KLASH_MACOS_SIGNING_IDENTITY "-" CACHE STRING
        "What klash_deploy signs with: \"-\" for ad hoc, or a name listed by: security find-identity -v -p codesigning")
    configure_file(${CMAKE_SOURCE_DIR}/tools/macos_deploy.cmake.in "${CMAKE_BINARY_DIR}/klash_deploy.cmake" @ONLY)
    add_custom_target(klash_deploy
        COMMAND ${CMAKE_COMMAND}
            "-DAPP=$<TARGET_BUNDLE_DIR:${PROJECT_NAME}>"
            "-DOUTPUT_DIR=${CMAKE_BINARY_DIR}/deploy"
            "-DSOURCE_QML=${KLASH_SRC}/main.qml;${KLASH_SRC}/views;${KLASH_SRC}/components"
            "-DMACDEPLOYQT=$<TARGET_FILE:Qt6::macdeployqt>"
            "-DKDE_DIR=${KLASH_DEPLOY_KDE_DIR}"
            "-DSEARCH_DIRS=${KLASH_DEPLOY_KDE_DIR}/lib;${KLASH_DEPLOY_QT_LIB_DIR}"
            -DOTOOL=/usr/bin/otool -DINSTALL_NAME_TOOL=/usr/bin/install_name_tool
            -DVTOOL=/usr/bin/vtool -DPLUTIL=/usr/bin/plutil
            -DCODESIGN=/usr/bin/codesign -DDITTO=/usr/bin/ditto
            "-DVERSION=${PROJECT_VERSION}" "-DARCH=${CMAKE_SYSTEM_PROCESSOR}"
            "-DSIGNING_IDENTITY=${KLASH_MACOS_SIGNING_IDENTITY}"
            -P "${CMAKE_BINARY_DIR}/klash_deploy.cmake"
        DEPENDS ${PROJECT_NAME}
        COMMENT "Deploying ${PROJECT_NAME} for other Macs, into ${CMAKE_BINARY_DIR}/deploy"
        VERBATIM)
endif()

if(WIN32 AND KLASH_QML_IMPORT_DIR)
    # ninja klash_deploy: a folder of Klash.exe that runs on other Windows
    # machines, with everything it needs inside, zipped, in <build>/deploy
    # (tools/windows_deploy.cmake.in). It takes a while, so it is not part
    # of the ordinary build. The KDE frameworks and MauiKit are deployed
    # from wherever they were installed, which is what KLASH_QML_IMPORT_DIR
    # is under.
    # Qt6_DIR is <Qt>/lib/cmake/Qt6: three up is the Qt the deployer and
    # the qml directory are under
    get_filename_component(KLASH_DEPLOY_KDE_DIR "${KLASH_QML_IMPORT_DIR}/../.." ABSOLUTE)
    get_filename_component(KLASH_DEPLOY_QT_DIR "${Qt6_DIR}/../../.." ABSOLUTE)
    # The toolchain's own directory, for the runtime libraries of what it
    # built: Qt's deployer brings the common ones, but Kirigami, built with
    # OpenMP, also needs libgomp
    get_filename_component(KLASH_DEPLOY_TOOLCHAIN_DIR "${CMAKE_OBJDUMP}" DIRECTORY)
    configure_file(${CMAKE_SOURCE_DIR}/tools/windows_deploy.cmake.in "${CMAKE_BINARY_DIR}/klash_deploy.cmake" @ONLY)
    add_custom_target(klash_deploy
        COMMAND ${CMAKE_COMMAND}
            "-DAPP=$<TARGET_FILE:${PROJECT_NAME}>"
            "-DOUTPUT_DIR=${CMAKE_BINARY_DIR}/deploy"
            "-DSOURCE_QML=${KLASH_SRC}/main.qml;${KLASH_SRC}/views;${KLASH_SRC}/components"
            "-DWINDEPLOYQT=$<TARGET_FILE:Qt6::windeployqt>"
            "-DKDE_DIR=${KLASH_DEPLOY_KDE_DIR}"
            "-DQT_DIR=${KLASH_DEPLOY_QT_DIR}"
            "-DQT_QML_DIR=${KLASH_DEPLOY_QT_DIR}/qml"
            "-DSEARCH_DIRS=${KLASH_DEPLOY_KDE_DIR}/bin;${KLASH_DEPLOY_KDE_DIR}/lib/plugins/kf6;${KLASH_DEPLOY_TOOLCHAIN_DIR}"
            "-DOBJDUMP=${CMAKE_OBJDUMP}"
            # Strips the copy of the executable that goes into the folder
            # of the debug information the core brings along
            "-DSTRIP=${CMAKE_STRIP}"
            "-DSYSTEM32=$ENV{SystemRoot}/System32"
            "-DVERSION=${PROJECT_VERSION}" "-DARCH=${CMAKE_SYSTEM_PROCESSOR}"
            -P "${CMAKE_BINARY_DIR}/klash_deploy.cmake"
        DEPENDS ${PROJECT_NAME}
        COMMENT "Deploying ${PROJECT_NAME} for other Windows machines, into ${CMAKE_BINARY_DIR}/deploy"
        VERBATIM)
endif()

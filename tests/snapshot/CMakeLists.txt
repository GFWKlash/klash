# Offscreen UI snapshot harness (built on demand: ninja klash_snapshot)
set(KLASH_SRC ${CMAKE_SOURCE_DIR}/src)
include(${KLASH_SRC}/core/backend.cmake)

# For the controls style the shared bootstrap selects
find_package(Qt6 ${REQUIRED_QT_VERSION} REQUIRED COMPONENTS QuickControls2)

set(SNAPSHOT_SRCS
    main.cpp
    ${KLASH_BACKEND_SRCS}
    # AUTORCC embeds the real app's QML and assets
    ${CMAKE_SOURCE_DIR}/src/qml.qrc
    ${CMAKE_SOURCE_DIR}/src/lib_assets.qrc
    )

add_executable(klash_snapshot ${SNAPSHOT_SRCS})

target_include_directories(klash_snapshot PRIVATE
    ${KLASH_BACKEND_INCLUDES}
    ${CMAKE_SOURCE_DIR}/clash)

set(KLASH_QML_IMPORT_DIR "" CACHE PATH "Extra QML import directory")
if(KLASH_QML_IMPORT_DIR)
    target_compile_definitions(klash_snapshot
        PRIVATE KLASH_QML_IMPORT_DIR="${KLASH_QML_IMPORT_DIR}")
endif()

target_link_libraries(klash_snapshot
    MauiKit4
    Qt6::Quick Qt6::QuickControls2 Qt6::Qml Qt6::Network
    KF6::I18n)

if(UNIX AND NOT APPLE)
    # The harness loads the app's QML, and MauiKit registers the QML types it
    # declares in C++ (Theme, Handy, CSD, ...) in its library, where the
    # engine finds them by name once that library is in the process. The
    # harness itself uses no MauiKit C++ symbol, so the GNU linker's
    # --as-needed leaves libMauiKit4 out of the executable, every Maui.*
    # type goes missing and no page loads. So for this one library the
    # switch is off, around the library itself: CMake keeps these three
    # together, in this order, where it places MauiKit4 in the link line.
    target_link_libraries(klash_snapshot
        "-Wl,--no-as-needed" MauiKit4 "-Wl,--as-needed")
endif()

target_link_libraries(klash_snapshot ${CMAKE_SOURCE_DIR}/clash/clash.a pthread)

if(APPLE)
    # To exercise the Dock behaviour (KLASH_SNAPSHOT_DOCK=1) and to look at
    # the window as the window system made it. The latter reaches the
    # native window through QtGui's private headers, which ties the harness
    # to this Qt build: fine for a check that runs on the machine it is
    # built on, and nothing to warn about at every configure.
    set(QT_NO_PRIVATE_MODULE_WARNING ON)
    find_package(Qt6GuiPrivate ${REQUIRED_QT_VERSION} REQUIRED)
    target_link_libraries(klash_snapshot Qt6::GuiPrivate)
    target_sources(klash_snapshot PRIVATE
        ${KLASH_SRC}/helpers/MacOSDock.mm
        cocoa_window.mm)
    target_link_libraries(klash_snapshot
        "-framework CoreFoundation" "-framework Security" "-framework AppKit" resolv)
elseif(WIN32)
    target_link_libraries(klash_snapshot ws2_32 winmm ntdll iphlpapi crypt32 userenv
        ${KLASH_SYSTEM_PROXY_LIBRARIES})
elseif(UNIX)
    target_link_libraries(klash_snapshot resolv)
endif()

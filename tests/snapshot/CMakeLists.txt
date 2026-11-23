# Offscreen UI snapshot harness (built on demand: ninja klash_snapshot)
set(KLASH_SRC ${CMAKE_SOURCE_DIR}/src)
include(${KLASH_SRC}/core/backend.cmake)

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
    Qt6::Quick Qt6::Qml Qt6::Network
    KF6::I18n)

target_link_libraries(klash_snapshot ${CMAKE_SOURCE_DIR}/clash/clash.a pthread)

if(APPLE)
    target_link_libraries(klash_snapshot
        "-framework CoreFoundation" "-framework Security")
elseif(UNIX)
    target_link_libraries(klash_snapshot resolv)
endif()

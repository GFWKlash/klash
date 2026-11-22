# Offscreen UI snapshot harness (built on demand: ninja klash_snapshot)
set(SNAPSHOT_SRCS
    main.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/KlashCore.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/ProfileController.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/KlashTheme.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/Nav.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/MacOSDesktopProxyHelper.cpp
    ${CMAKE_SOURCE_DIR}/src/helpers/UnixDesktopProxyHelper.cpp
    ${CMAKE_SOURCE_DIR}/src/models/ProxiesModel.cpp
    ${CMAKE_SOURCE_DIR}/src/models/ProxyGroupModel.cpp
    ${CMAKE_SOURCE_DIR}/src/models/ConnectionsModel.cpp
    ${CMAKE_SOURCE_DIR}/src/models/LogModel.cpp
    ${CMAKE_SOURCE_DIR}/src/models/RulesModel.cpp
    ${CMAKE_SOURCE_DIR}/src/models/StringSortFilterProxyModel.cpp
    ${CMAKE_SOURCE_DIR}/src/log/KlashRedirectLog.cpp
    # AUTORCC embeds the real app's QML and assets
    ${CMAKE_SOURCE_DIR}/src/qml.qrc
    ${CMAKE_SOURCE_DIR}/src/lib_assets.qrc
    )

add_executable(klash_snapshot ${SNAPSHOT_SRCS})

target_include_directories(klash_snapshot PRIVATE
    ${CMAKE_SOURCE_DIR}/src
    ${CMAKE_SOURCE_DIR}/src/helpers
    ${CMAKE_SOURCE_DIR}/src/models
    ${CMAKE_SOURCE_DIR}/src/log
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

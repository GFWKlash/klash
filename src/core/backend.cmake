# Backend sources shared by the desktop app, the mobile app and the
# snapshot harness. Set KLASH_SRC to the src/ directory before including.
set(KLASH_BACKEND_SRCS
    ${KLASH_SRC}/core/KlashCoreClient.cpp
    ${KLASH_SRC}/core/KlashApp.cpp
    ${KLASH_SRC}/core/KlashPaths.cpp
    ${KLASH_SRC}/core/VpnController.cpp
    ${KLASH_SRC}/helpers/KlashCore.cpp
    ${KLASH_SRC}/helpers/ProfileController.cpp
    ${KLASH_SRC}/helpers/KlashTheme.cpp
    ${KLASH_SRC}/helpers/Nav.cpp
    ${KLASH_SRC}/models/ProxiesModel.cpp
    ${KLASH_SRC}/models/ProxyGroupModel.cpp
    ${KLASH_SRC}/models/ConnectionsModel.cpp
    ${KLASH_SRC}/models/LogModel.cpp
    ${KLASH_SRC}/models/RulesModel.cpp
    ${KLASH_SRC}/models/StringSortFilterProxyModel.cpp
    )

# System proxy helpers drive OS tools through QProcess: desktop only
if(NOT ANDROID AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    list(APPEND KLASH_BACKEND_SRCS
        ${KLASH_SRC}/helpers/MacOSDesktopProxyHelper.cpp
        ${KLASH_SRC}/helpers/UnixDesktopProxyHelper.cpp)
endif()

set(KLASH_BACKEND_INCLUDES
    ${KLASH_SRC}
    ${KLASH_SRC}/core
    ${KLASH_SRC}/helpers
    ${KLASH_SRC}/models)

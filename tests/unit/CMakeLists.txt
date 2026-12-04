# Model unit tests against a fake core transport (ninja klash_unit_tests,
# then ctest or ./tests/unit/klash_unit_tests)
find_package(Qt6 ${REQUIRED_QT_VERSION} REQUIRED COMPONENTS Test Concurrent)

set(KLASH_SRC ${CMAKE_SOURCE_DIR}/src)
include(${KLASH_SRC}/core/backend.cmake)

add_executable(klash_unit_tests test_models.cpp ${KLASH_BACKEND_SRCS})
target_include_directories(klash_unit_tests PRIVATE
    ${KLASH_BACKEND_INCLUDES}
    ${CMAKE_SOURCE_DIR}/clash)
target_link_libraries(klash_unit_tests
    Qt6::Test Qt6::Gui Qt6::Qml Qt6::Network Qt6::Concurrent
    ${CMAKE_SOURCE_DIR}/clash/clash.a pthread)
if(APPLE)
    target_link_libraries(klash_unit_tests "-framework CoreFoundation" "-framework Security" resolv)
elseif(WIN32)
    target_link_libraries(klash_unit_tests ws2_32 winmm ntdll iphlpapi crypt32 userenv
        ${KLASH_SYSTEM_PROXY_LIBRARIES})
elseif(UNIX)
    target_link_libraries(klash_unit_tests resolv)
endif()

add_test(NAME klash_unit_tests COMMAND klash_unit_tests)

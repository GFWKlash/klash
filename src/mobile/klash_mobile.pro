# Klash mobile (Android / iOS) — qmake project.
#
# Android build:
#   ~/Qt-mobile/6.10.2/android_arm64_v8a/bin/qmake ../../klash_mobile.pro
#       ANDROID_ABIS=arm64-v8a
#   make && make install_apk
#
# The Go core must be built first: clash/build_clash.py --android arm64
# (it produces libclash-android-arm64.so, bundled into the APK)

TARGET = klash_mobile
TEMPLATE = app

QT += quick qml quickcontrols2 network
CONFIG += c++17

VERSION = 0.0.1

SOURCES += mobile_main.cpp \
    ../helpers/KlashCore.cpp \
    ../helpers/ProfileController.cpp \
    ../models/ProxiesModel.cpp \
    ../models/ProxyGroupModel.cpp \
    ../models/ConnectionsModel.cpp \
    ../models/LogModel.cpp \
    ../models/RulesModel.cpp \
    ../log/KlashRedirectLog.cpp

HEADERS += ../helpers/KlashCore.h \
    ../helpers/ProfileController.h \
    ../models/ProxiesModel.h \
    ../models/ProxyGroupModel.h \
    ../models/ConnectionsModel.h \
    ../models/LogModel.h \
    ../models/RulesModel.h

INCLUDEPATH += .. ../helpers ../models ../log ../clash

RESOURCES += mobile.qrc \
    ../lib_assets.qrc

android {
    LIBS += -L$$PWD/../../clash -lclash-android-arm64
    ANDROID_EXTRA_LIBS += $$PWD/../../clash/libclash-android-arm64.so
}

ios {
    isEmpty(CLASH_IOS_SIM_ARCH) {
        CLASH_IOS_SIM_ARCH = arm64
    }
    LIBS += -L$$PWD/../../clash -lclash-ios-sim-$$CLASH_IOS_SIM_ARCH
}

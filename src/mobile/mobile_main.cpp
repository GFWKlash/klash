/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Mobile entry point: a pure Qt Quick Controls UI (no MauiKit/KF6) so the
// app can be cross-compiled for Android and iOS with just Qt + the core.
// Material style on Android, iOS style on iOS; the shared C++ backend
// (KlashCore / Profiles / models) is reused unchanged.

#include <QGuiApplication>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QThreadPool>
#include <QTimer>
#include <QQmlContext>
#include <QtQml/QQmlEngine>
#include <QQuickStyle>
#include <QDebug>

#include <QtPlugin>

#ifdef Q_OS_IOS
// Static QML plugins required by the mobile UI (iOS Qt is static)
Q_IMPORT_PLUGIN(QtQuick2Plugin)
Q_IMPORT_PLUGIN(QtQuick_WindowPlugin)
Q_IMPORT_PLUGIN(QtQuickLayoutsPlugin)
Q_IMPORT_PLUGIN(QtQmlModelsPlugin)
Q_IMPORT_PLUGIN(QtQmlWorkerScriptPlugin)
Q_IMPORT_PLUGIN(QtQuickControls2Plugin)
Q_IMPORT_PLUGIN(QtQuickTemplates2Plugin)
Q_IMPORT_PLUGIN(QtQuickControls2ImplPlugin)
Q_IMPORT_PLUGIN(QtQuickControls2IOSStylePlugin)
Q_IMPORT_PLUGIN(QtQuick_Controls_iOS_implPlugin)
Q_IMPORT_PLUGIN(QtQuickControls2BasicStylePlugin)
Q_IMPORT_PLUGIN(QtQuickControls2BasicStyleImplPlugin)
Q_IMPORT_PLUGIN(QmlShapesPlugin)
Q_IMPORT_PLUGIN(QtQuickEffectsPlugin)
#endif

#include "KlashApp.h"
#include "KlashCore.h"
#include "VpnController.h"

int main(int argc, char *argv[])
{
    // High-DPI scaling is always on in Qt 6: no attribute needed
    QGuiApplication app(argc, argv);

    QGuiApplication::setOrganizationName(QStringLiteral("Maui"));
    QGuiApplication::setApplicationName(QStringLiteral("klash"));

    // The style's primary color can only be set from the environment, before
    // the application exists, so it stays a constant. The accent is the
    // shared interactive token and follows the theme: MobileMain.qml sets it
    // on the window, for the Material style and the custom controls alike.
    qputenv("QT_QUICK_CONTROLS_MATERIAL_PRIMARY", "#1565c0");

#ifndef Q_OS_IOS
    // Follow the system's light/dark setting like the iOS style does
    qputenv("QT_QUICK_CONTROLS_MATERIAL_THEME", "System");
#endif

    // Native look: Material on Android, iOS style elsewhere (iOS)
#if defined(Q_OS_ANDROID)
    QQuickStyle::setStyle(QStringLiteral("Material"));
#elif defined(Q_OS_IOS)
    QQuickStyle::setStyle(QStringLiteral("iOS"));
#else
    QQuickStyle::setStyle(QStringLiteral("Material")); // desktop development
#endif

    KlashApp::initializeCore();

    // Snapshot hook: KLASH_SNAPSHOT_THEME=dark. Offscreen no color scheme is
    // reported, so the dark palette is applied by hand, before the QML
    // resolves its colors
    KlashApp::applySnapshotTheme();

    QQmlApplicationEngine engine;
    KlashApp::registerQmlTypes();

    engine.load(QUrl(QStringLiteral("qrc:/org/maui/klash/mobile/MobileMain.qml")));
    if (engine.rootObjects().isEmpty()) {
        qWarning() << "failed to load MobileMain.qml";
        return 1;
    }

    // Snapshot hook: KLASH_SNAPSHOT_TAB=<0-4> selects the bottom tab before
    // the grab, mirroring the desktop initialDataTab hook
    const QByteArray snapshotTab = qgetenv("KLASH_SNAPSHOT_TAB");
    if (!snapshotTab.isEmpty()) {
        engine.rootObjects().first()->setProperty(
            "initialTab", QString::fromLocal8Bit(snapshotTab).toInt());
    }

    // With a VPN available the user connects explicitly (Android shows a
    // consent dialog the first time); otherwise run as a local proxy
    auto *vpn = VpnController::instance();
    if (!vpn->supported() && KlashCore::instance()->startCoreAtLaunch()) {
        KlashCore::instance()->startCore();
    }

    // Snapshot hook: KLASH_SNAPSHOT=<png path> grabs the window and exits
    const QByteArray snapshotPath = qgetenv("KLASH_SNAPSHOT");
    if (!snapshotPath.isEmpty()) {
        // The style's own theme is switched from MobileMain.qml
        engine.rootObjects().first()->setProperty(
            "forceDarkTheme", qgetenv("KLASH_SNAPSHOT_THEME") == "dark");

        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QTimer::singleShot(4000, [window, snapshotPath]() {
            const QImage image = window->grabWindow();
            image.save(QString::fromLocal8Bit(snapshotPath));
            qDebug() << "mobile snapshot saved:" << snapshotPath;
            QCoreApplication::exit(0);
        });
    }

    const int code = app.exec();
    // A start / stop / delay test may still be on a QtConcurrent worker;
    // none of them may touch the singletons after this scope destroys them
    QThreadPool::globalInstance()->waitForDone();
    return code;
}

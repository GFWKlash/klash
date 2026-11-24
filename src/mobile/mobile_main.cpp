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
#include <QTimer>
#include <QQmlContext>
#include <QtQml/QQmlEngine>
#include <QQuickStyle>
#include <QPalette>
#include <QColor>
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
#ifdef Q_OS_ANDROID
    QGuiApplication::setAttribute(Qt::AA_EnableHighDpiScaling);
#endif
    QGuiApplication app(argc, argv);

    QGuiApplication::setOrganizationName(QStringLiteral("Maui"));
    QGuiApplication::setApplicationName(QStringLiteral("klash"));

    // One accent across the app: Material's default pink would compete
    // with KlashTheme.interactiveColor used by the custom controls
    qputenv("QT_QUICK_CONTROLS_MATERIAL_ACCENT", "#1d99f3");
    qputenv("QT_QUICK_CONTROLS_MATERIAL_PRIMARY", "#1d99f3");

#ifndef Q_OS_IOS
    // Follow the system's light/dark setting like the iOS style does
    qputenv("QT_QUICK_CONTROLS_MATERIAL_THEME", "System");
    // The shared mobile controls draw with palette.accent, which Material
    // leaves at its default (black) instead of Material.accent. Give it
    // the same blue so buttons, checks and the tab bar agree. iOS keeps
    // the system tint.
    {
        QPalette palette = QGuiApplication::palette();
        palette.setColor(QPalette::Accent, QColor(0x1d, 0x99, 0xf3));
        QGuiApplication::setPalette(palette);
    }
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
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QTimer::singleShot(4000, [window, snapshotPath]() {
            const QImage image = window->grabWindow();
            image.save(QString::fromLocal8Bit(snapshotPath));
            qDebug() << "mobile snapshot saved:" << snapshotPath;
            QCoreApplication::exit(0);
        });
    }

    return app.exec();
}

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
#include <QDir>
#include <QStandardPaths>
#include <QDebug>

#include <cstdlib>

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

#include "KlashCore.h"
#include "ProfileController.h"
#include "KlashTheme.h"
#include "Nav.h"
#include "ProxiesModel.h"
#include "ProxyGroupModel.h"
#include "ConnectionsModel.h"
#include "LogModel.h"
#include "RulesModel.h"
#include "StringSortFilterProxyModel.h"
#include "KlashRedirectLog.h"
#include "clash.h"

#define KLASH_URI "org.maui.klash"

int main(int argc, char *argv[])
{
#ifdef Q_OS_ANDROID
    QGuiApplication::setAttribute(Qt::AA_EnableHighDpiScaling);
#endif
    QGuiApplication app(argc, argv);

    QGuiApplication::setOrganizationName(QStringLiteral("Maui"));
    QGuiApplication::setApplicationName(QStringLiteral("klash"));

    // Native look: Material on Android, iOS style elsewhere (iOS)
#if defined(Q_OS_ANDROID)
    QQuickStyle::setStyle(QStringLiteral("Material"));
#elif defined(Q_OS_IOS)
    QQuickStyle::setStyle(QStringLiteral("iOS"));
#else
    QQuickStyle::setStyle(QStringLiteral("Material")); // desktop development
#endif

    const QString coreHome = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/core";
    QDir().mkpath(coreHome);
    setClashHomeDir(coreHome.toUtf8().data());
    initClashCore();

    // Core log -> the in-app log model
    KlashRedirectLog logRedirector;
    logRedirector.enableRedirect();

    QQmlApplicationEngine engine;
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashCore", KlashCore::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Profiles", ProfileController::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Logs", LogModel::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Nav", Nav::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashTheme", KlashTheme::instance());
    qmlRegisterType<ProxiesModel>(KLASH_URI, 1, 0, "ProxiesModel");
    qmlRegisterType<ProxyGroupModel>(KLASH_URI, 1, 0, "ProxyGroupModel");
    qmlRegisterType<ConnectionsModel>(KLASH_URI, 1, 0, "ConnectionsModel");
    qmlRegisterType<RulesModel>(KLASH_URI, 1, 0, "RulesModel");
    qmlRegisterType<StringSortFilterProxyModel>(KLASH_URI, 1, 0, "SortFilterProxyModel");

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

    KlashCore::instance()->startCore();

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

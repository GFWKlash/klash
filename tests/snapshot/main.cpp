/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/*
 * Offscreen snapshot harness: renders the real QML UI and grabs it to a PNG
 * without needing a desktop session or screen-recording permissions.
 *
 * Usage: klash_snapshot <output.png> [startup-ms]
 */

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include <QDir>
#include <QStandardPaths>
#include <QDebug>
#include <QtQml/QQmlEngine>

#include <KLocalizedContext>

#include <clash.h>
#include <cstdlib>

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

#define KLASH_URI "org.maui.klash"

int main(int argc, char *argv[])
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    // Match the real app's standard paths so the snapshot reads the same
    // core config
    QGuiApplication::setOrganizationName("Maui");
    QGuiApplication::setApplicationName("klash");

    const QString outputPath = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QStringLiteral("/tmp/klash_snapshot.png");
    const int startupMs = argc > 2 ? QString::fromLocal8Bit(argv[2]).toInt() : 3500;
    // Navigate to a page before grabbing (0 = Home, 1 = Proxies, ...)
    const int page = argc > 3 ? QString::fromLocal8Bit(argv[3]).toInt() : 0;

    // Same core home setup as the real app
    const QString coreHome = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/core";
    QDir().mkpath(coreHome);
    setClashHomeDir(coreHome.toUtf8().data());
    initClashCore();

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
#ifdef KLASH_QML_IMPORT_DIR
    engine.addImportPath(QStringLiteral(KLASH_QML_IMPORT_DIR));
#endif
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

    // page < 0 loads a page directly to surface its own compile errors
    const QUrl directUrl = page == -1 ? QUrl(QStringLiteral("qrc:/views/ProxiesPage.qml"))
                                      : page == -2 ? QUrl(QStringLiteral("qrc:/views/HomePage.qml"))
                                      : page == -3 ? QUrl(QStringLiteral("qrc:/views/DesktopSidebar.qml"))
                                                   : QUrl();
    if (directUrl.isValid()) {
        engine.load(directUrl);
    } else {
        engine.load(QUrl(QStringLiteral("qrc:/main.qml")));
    }
    if (engine.rootObjects().isEmpty()) {
        qWarning() << "failed to load main.qml";
        return 1;
    }
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    // Optional window size override (argv[6] width, argv[7] height) to
    // exercise the narrow-window layouts
    const int grabWidth = argc > 6 ? QString::fromLocal8Bit(argv[6]).toInt() : 1100;
    const int grabHeight = argc > 7 ? QString::fromLocal8Bit(argv[7]).toInt() : 720;
    window->resize(grabWidth, grabHeight);

    KlashRedirectLog logRedirector;
    logRedirector.enableRedirect();

    KlashCore::instance()->startCore();

    // E2E helpers: import a profile once the core is up, to exercise the
    // real hot-switch path (activate() -> clashUpdateConfig)
    QTimer::singleShot(2500, []() {
        const QByteArray importFile = qgetenv("KLASH_SNAPSHOT_IMPORT_FILE");
        if (!importFile.isEmpty()) {
            ProfileController::instance()->importFromFile(
                QString::fromLocal8Bit(importFile), QStringLiteral("Imported File"));
        }
        const QByteArray importUrl = qgetenv("KLASH_SNAPSHOT_IMPORT_URL");
        if (!importUrl.isEmpty()) {
            ProfileController::instance()->importFromUrl(
                QString::fromLocal8Bit(importUrl), QStringLiteral("Imported URL"));
        }
    });

    if (argc > 5) {
        window->setProperty("initialDataTab", QString::fromLocal8Bit(argv[5]).toInt());
    }
    // E2E helper: apply the OS proxy settings once the core is up
    if (qgetenv("KLASH_SNAPSHOT_PROXY") == "1") {
        QTimer::singleShot(3500, []() {
            ProfileController::instance(); // ensure singletons exist
            const bool ok = KlashCore::instance()->applySystemProxy();
            qDebug() << "[snapshot] applySystemProxy:" << ok
                     << "mixedPort:" << KlashCore::instance()->mixedPort();
        });
    }

    if (page > 0) {
        // Optional group name drills into the proxies page member list
        const QString group = argc > 4 ? QString::fromLocal8Bit(argv[4]) : QString();
        QMetaObject::invokeMethod(window, "openPage",
                                  Q_ARG(QVariant, page),
                                  Q_ARG(QVariant, group));
    }
    Q_UNUSED(page)

    QTimer::singleShot(startupMs, [window, outputPath]() {
        const QImage image = window->grabWindow();
        if (image.save(outputPath)) {
            qDebug() << "snapshot saved:" << outputPath << image.size();
        } else {
            qWarning() << "snapshot save failed";
        }
        QCoreApplication::exit(0);
    });

    return app.exec();
}

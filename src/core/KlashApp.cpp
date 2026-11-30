/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashApp.h"

#include <QGuiApplication>
#include <QMetaObject>
#include <QPalette>
#include <QWindow>
#include <QtQml/QQmlEngine>

#include "ConnectionsModel.h"
#include "KlashCore.h"
#include "KlashPaths.h"
#include "KlashTheme.h"
#include "LogModel.h"
#include "Nav.h"
#include "ProfileController.h"
#include "ProxiesModel.h"
#include "ProxyGroupModel.h"
#include "RulesModel.h"
#include "StringSortFilterProxyModel.h"
#include "VpnController.h"

#define KLASH_URI "org.maui.klash"

void KlashApp::initializeCore()
{
    KlashCore::instance()->initialize(KlashPaths::coreHome());
    // Every start must load the active profile, on every platform (the
    // mobile entry point used to skip this and always ran the default
    // config after a restart)
    KlashCore::instance()->setConfigOverride(ProfileController::instance()->activeProfilePath());
}

void KlashApp::showWindow(QWindow *window)
{
    if (!window) {
        return;
    }
    // A minimized window counts as shown, so it is not restored by show()
    if (window->windowStates() & Qt::WindowMinimized) {
        window->showNormal();
    }
    window->show();
    window->raise();
    window->requestActivate();
}

bool KlashApp::askStopCore(QWindow *window)
{
    if (!window) {
        return false;
    }
    showWindow(window);
    return QMetaObject::invokeMethod(window, "requestStopCore");
}

void KlashApp::registerQmlTypes()
{
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashCore", KlashCore::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Profiles", ProfileController::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Logs", LogModel::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Nav", Nav::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashTheme", KlashTheme::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Vpn", VpnController::instance());
    qmlRegisterType<ProxiesModel>(KLASH_URI, 1, 0, "ProxiesModel");
    qmlRegisterType<ProxyGroupModel>(KLASH_URI, 1, 0, "ProxyGroupModel");
    qmlRegisterType<ConnectionsModel>(KLASH_URI, 1, 0, "ConnectionsModel");
    qmlRegisterType<RulesModel>(KLASH_URI, 1, 0, "RulesModel");
    qmlRegisterType<StringSortFilterProxyModel>(KLASH_URI, 1, 0, "SortFilterProxyModel");
}

void KlashApp::applySnapshotTheme()
{
    if (qgetenv("KLASH_SNAPSHOT_THEME") != "dark") {
        return;
    }

    // The dark theme's own colours, so the result matches a dark session
    QPalette palette;
    palette.setColor(QPalette::Window, QColor(0x27, 0x2c, 0x2e));
    palette.setColor(QPalette::WindowText, QColor(0xf4, 0xf5, 0xf6));
    palette.setColor(QPalette::Base, QColor(0x1a, 0x21, 0x22));
    palette.setColor(QPalette::Text, QColor(0xf4, 0xf5, 0xf6));
    palette.setColor(QPalette::Button, QColor(0x27, 0x2c, 0x2e));
    palette.setColor(QPalette::ButtonText, QColor(0xf4, 0xf5, 0xf6));
    palette.setColor(QPalette::Highlight, QColor(0x64, 0xb5, 0xf6));
    palette.setColor(QPalette::HighlightedText, QColor(0x23, 0x23, 0x23));
    QGuiApplication::setPalette(palette);
}

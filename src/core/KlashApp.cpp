/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashApp.h"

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

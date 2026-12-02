/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "Nav.h"

Nav::Nav(QObject *parent)
    : QObject(parent)
{
    // Labels stay untranslated here; each UI translates at the usage site
    // (i18n on desktop, qsTr on mobile). Icons are names from the Luv theme
    // MauiKit bundles; the mobile tab bar has SVGs of its own and ignores
    // them. A name is only right if its drawing still reads as intended as
    // a one-colour mask at 22 px, which the theme does not guarantee:
    // network-workgroup is a folder, view-media-chart a music chart and
    // settings-configure a hexagon. Check candidates with the snapshot
    // harness (KLASH_SNAPSHOT_ICONS=<names>) before picking one.
    m_pages = QVariantList{
        QVariantMap{{QStringLiteral("id"), QStringLiteral("home")},
                    {QStringLiteral("name"), QStringLiteral("Home")},
                    {QStringLiteral("icon"), QStringLiteral("go-home")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("proxies")},
                    {QStringLiteral("name"), QStringLiteral("Proxies")},
                    {QStringLiteral("icon"), QStringLiteral("internet-services")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("profiles")},
                    {QStringLiteral("name"), QStringLiteral("Profiles")},
                    {QStringLiteral("icon"), QStringLiteral("document-import")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("data")},
                    {QStringLiteral("name"), QStringLiteral("Data")},
                    {QStringLiteral("icon"), QStringLiteral("utilities-system-monitor")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("settings")},
                    {QStringLiteral("name"), QStringLiteral("Settings")},
                    {QStringLiteral("icon"), QStringLiteral("applications-system")}},
    };
}

Nav *Nav::instance()
{
    static Nav nav;
    return &nav;
}

QVariantList Nav::pages() const
{
    return m_pages;
}

int Nav::currentPageIndex() const
{
    return m_currentPageIndex;
}

void Nav::setCurrentPageIndex(int index)
{
    if (index < 0 || index >= m_pages.size() || index == m_currentPageIndex)
        return;

    m_currentPageIndex = index;
    Q_EMIT currentPageIndexChanged();
}

int Nav::indexOf(const QString &id) const
{
    for (int i = 0; i < m_pages.size(); ++i)
    {
        if (m_pages.at(i).toMap().value(QStringLiteral("id")).toString() == id)
            return i;
    }
    return -1;
}

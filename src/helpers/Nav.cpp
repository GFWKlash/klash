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
    // (i18n on desktop, qsTr on mobile). Icons are freedesktop icon theme
    // names chosen from the bundled Luv theme's coverage; the mobile tab
    // bar is text-only and ignores them.
    m_pages = QVariantList{
        QVariantMap{{QStringLiteral("id"), QStringLiteral("home")},
                    {QStringLiteral("name"), QStringLiteral("Home")},
                    {QStringLiteral("icon"), QStringLiteral("go-home")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("proxies")},
                    {QStringLiteral("name"), QStringLiteral("Proxies")},
                    {QStringLiteral("icon"), QStringLiteral("network-workgroup")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("profiles")},
                    {QStringLiteral("name"), QStringLiteral("Profiles")},
                    {QStringLiteral("icon"), QStringLiteral("document-import")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("data")},
                    {QStringLiteral("name"), QStringLiteral("Data")},
                    {QStringLiteral("icon"), QStringLiteral("view-media-chart")}},
        QVariantMap{{QStringLiteral("id"), QStringLiteral("settings")},
                    {QStringLiteral("name"), QStringLiteral("Settings")},
                    {QStringLiteral("icon"), QStringLiteral("settings-configure")}},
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

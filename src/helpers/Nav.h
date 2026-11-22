/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QObject>
#include <QVariantList>

// Single source of truth for the app's page navigation (docs/UX.md §2.2).
// The page registry drives the desktop sidebar, the head-bar menu, the
// mobile bottom tabs and the keyboard shortcuts, so there is exactly one
// list of pages instead of a copy per view.
//
// The index layout is fixed and mirrors main.qml openPage(index, group),
// which the snapshot harness drives positionally:
// 0 Home, 1 Proxies, 2 Profiles, 3 Data, 4 Settings.
class Nav : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList pages READ pages CONSTANT)
    Q_PROPERTY(int currentPageIndex READ currentPageIndex WRITE setCurrentPageIndex NOTIFY currentPageIndexChanged)

public:
    static Nav *instance();

    QVariantList pages() const;
    int currentPageIndex() const;
    void setCurrentPageIndex(int index);

    Q_INVOKABLE int indexOf(const QString &id) const;

signals:
    void currentPageIndexChanged();

private:
    explicit Nav(QObject *parent = nullptr);

    QVariantList m_pages;
    int m_currentPageIndex = 0;
};

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QSortFilterProxyModel>

// Generic string filter + sort proxy for the data-heavy lists (connections,
// rules, proxy group members). Filtering matches case-insensitively against
// any of the configured roles; sorting compares numerically when both values
// convert to a number and lexically otherwise, optionally sinking "unknown"
// delay values (0 never tested, negative failed) to the bottom of an ascending
// sort (docs/UX.md §3.5, §4.2).
class StringSortFilterProxyModel : public QSortFilterProxyModel
{
    Q_OBJECT

    // Case-insensitive substring filter; empty disables filtering
    Q_PROPERTY(QString filterString READ filterString WRITE setFilterString NOTIFY filterStringChanged)
    // Roles tested by the filter; a row passes when ANY of them matches
    Q_PROPERTY(QStringList filterRoleNames READ filterRoleNames WRITE setFilterRoleNames NOTIFY filterRoleNamesChanged)
    Q_PROPERTY(QString sortRoleName READ sortRoleName WRITE setSortRoleName NOTIFY sortRoleNameChanged)
    Q_PROPERTY(bool ascendingSort READ ascendingSort WRITE setAscendingSort NOTIFY ascendingSortChanged)
    // Keep rows without a usable delay value out of the sort order
    Q_PROPERTY(bool unknownDelaySinksLast READ unknownDelaySinksLast WRITE setUnknownDelaySinksLast NOTIFY unknownDelaySinksLastChanged)
    // Visible (filtered + sorted) row count
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    explicit StringSortFilterProxyModel(QObject *parent = nullptr);

    QString filterString() const;
    void setFilterString(const QString &filter);
    QStringList filterRoleNames() const;
    void setFilterRoleNames(const QStringList &roles);
    QString sortRoleName() const;
    void setSortRoleName(const QString &role);
    bool ascendingSort() const;
    void setAscendingSort(bool ascending);
    bool unknownDelaySinksLast() const;
    void setUnknownDelaySinksLast(bool sink);
    int count() const;

    void setSourceModel(QAbstractItemModel *sourceModel) override;

signals:
    void filterStringChanged();
    void filterRoleNamesChanged();
    void sortRoleNameChanged();
    void ascendingSortChanged();
    void unknownDelaySinksLastChanged();
    void countChanged();

protected:
    bool filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const override;
    bool lessThan(const QModelIndex &sourceLeft, const QModelIndex &sourceRight) const override;

private:
    int resolveRole(const QByteArray &roleName) const;

    QString m_filterString;
    QStringList m_filterRoleNames;
    QString m_sortRoleName;
    bool m_ascendingSort = true;
    bool m_unknownDelaySinksLast = false;

    // Role name -> role id cache; roleNames() is a hash copy, so resolve
    // once per source model instead of once per row
    mutable QHash<int, QByteArray> m_roleCache;
    mutable bool m_roleCacheDirty = true;
};

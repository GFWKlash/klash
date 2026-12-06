/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "StringSortFilterProxyModel.h"

StringSortFilterProxyModel::StringSortFilterProxyModel(QObject *parent)
    : QSortFilterProxyModel(parent)
{
    // The filtered row count drives bindings in the views
    connect(this, &QAbstractItemModel::rowsInserted,
            this, &StringSortFilterProxyModel::countChanged);
    connect(this, &QAbstractItemModel::rowsRemoved,
            this, &StringSortFilterProxyModel::countChanged);
    connect(this, &QAbstractItemModel::modelReset,
            this, &StringSortFilterProxyModel::countChanged);
}

int StringSortFilterProxyModel::count() const
{
    return rowCount();
}

void StringSortFilterProxyModel::setSourceModel(QAbstractItemModel *sourceModel)
{
    m_roleCacheDirty = true;
    QSortFilterProxyModel::setSourceModel(sourceModel);
}

QString StringSortFilterProxyModel::filterString() const
{
    return m_filterString;
}

void StringSortFilterProxyModel::setFilterString(const QString &filter)
{
    if (m_filterString == filter)
        return;

#if QT_VERSION >= QT_VERSION_CHECK(6, 10, 0)
    beginFilterChange();
    m_filterString = filter;
    endFilterChange();
#else
    m_filterString = filter;
    invalidateFilter(); // deprecated in Qt 6.10 in favour of begin/endFilterChange
#endif
    Q_EMIT filterStringChanged();
}

QStringList StringSortFilterProxyModel::filterRoleNames() const
{
    return m_filterRoleNames;
}

void StringSortFilterProxyModel::setFilterRoleNames(const QStringList &roles)
{
    if (m_filterRoleNames == roles)
        return;

#if QT_VERSION >= QT_VERSION_CHECK(6, 10, 0)
    beginFilterChange();
    m_filterRoleNames = roles;
    endFilterChange();
#else
    m_filterRoleNames = roles;
    invalidateFilter();
#endif
    Q_EMIT filterRoleNamesChanged();
}

QString StringSortFilterProxyModel::sortRoleName() const
{
    return m_sortRoleName;
}

void StringSortFilterProxyModel::setSortRoleName(const QString &role)
{
    if (m_sortRoleName == role)
        return;

    m_sortRoleName = role;
    invalidate();
    Q_EMIT sortRoleNameChanged();
}

bool StringSortFilterProxyModel::ascendingSort() const
{
    return m_ascendingSort;
}

void StringSortFilterProxyModel::setAscendingSort(bool ascending)
{
    if (m_ascendingSort == ascending)
        return;

    m_ascendingSort = ascending;
    invalidate();
    Q_EMIT ascendingSortChanged();
}

bool StringSortFilterProxyModel::unknownDelaySinksLast() const
{
    return m_unknownDelaySinksLast;
}

void StringSortFilterProxyModel::setUnknownDelaySinksLast(bool sink)
{
    if (m_unknownDelaySinksLast == sink)
        return;

    m_unknownDelaySinksLast = sink;
    invalidate();
    Q_EMIT unknownDelaySinksLastChanged();
}

int StringSortFilterProxyModel::resolveRole(const QByteArray &roleName) const
{
    if (roleName.isEmpty() || !sourceModel())
        return -1;

    if (m_roleCacheDirty)
    {
        m_roleCache = sourceModel()->roleNames();
        m_roleCacheDirty = false;
    }

    for (auto it = m_roleCache.cbegin(); it != m_roleCache.cend(); ++it)
    {
        if (it.value() == roleName)
            return it.key();
    }
    return -1;
}

bool StringSortFilterProxyModel::filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const
{
    if (m_filterString.isEmpty() || m_filterRoleNames.isEmpty())
        return true;

    for (const QString &roleName : m_filterRoleNames)
    {
        const int role = resolveRole(roleName.toUtf8());
        if (role < 0)
            continue;

        const QString value = sourceModel()->index(sourceRow, 0, sourceParent).data(role).toString();
        if (value.contains(m_filterString, Qt::CaseInsensitive))
            return true;
    }
    return false;
}

bool StringSortFilterProxyModel::lessThan(const QModelIndex &sourceLeft, const QModelIndex &sourceRight) const
{
    const int role = resolveRole(m_sortRoleName.toUtf8());
    if (role < 0)
        return QSortFilterProxyModel::lessThan(sourceLeft, sourceRight);

    // An explicit sort() decides the direction; without one, the property
    // does. Reporting the two as one keeps sortOrder() truthful for whoever
    // reads it next.
    const bool ascending = sortColumn() >= 0 ? sortOrder() == Qt::AscendingOrder
                                             : m_ascendingSort;

    const QVariant left = sourceLeft.data(role);
    const QVariant right = sourceRight.data(role);

    bool leftOk = false;
    bool rightOk = false;
    const double leftNumber = left.toDouble(&leftOk);
    const double rightNumber = right.toDouble(&rightOk);

    if (m_unknownDelaySinksLast && leftOk && rightOk)
    {
        // 0 = never tested, negative = failed: both sort after real delays
        const bool leftUnknown = leftNumber <= 0.0;
        const bool rightUnknown = rightNumber <= 0.0;
        if (leftUnknown != rightUnknown)
            return rightUnknown; // rows with usable values always come first
    }

    if (leftOk && rightOk)
        return ascending ? leftNumber < rightNumber : rightNumber < leftNumber;

    const int cmp = QString::compare(left.toString(), right.toString(), Qt::CaseInsensitive);
    return ascending ? cmp < 0 : cmp > 0;
}

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProxiesModel.h"

#include <QDebug>
#include <cstdlib>

#include "clash.h"

namespace
{
// The Go getters take char* but only read the string
char *keyOf(const QByteArray &name)
{
    return const_cast<char *>(name.constData());
}
} // namespace

ProxiesModel::ProxiesModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int ProxiesModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_names.size();
}

QVariant ProxiesModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_names.size()) {
        return {};
    }

    const QByteArray name = m_names.at(index.row()).toUtf8();
    char *key = keyOf(name);

    switch (role) {
    case NameRole:
        return name;
    case TypeStringRole: {
        char *value = getProxyTypeString(key);
        const QString type = QString::fromUtf8(value);
        free(value);
        return type;
    }
    case IsGroupRole:
        return getProxyIsGroup(key);
    case NowRole: {
        char *value = getProxyNow(key);
        const QString now = QString::fromUtf8(value);
        free(value);
        return now;
    }
    case GroupCountRole:
        return static_cast<int>(getProxyGroupCount(key));
    case DelayRole:
        return static_cast<int>(getProxyLastDelay(key));
    case AliveRole:
        return getProxyAlive(key);
    case SupportUdpRole:
        return getProxySupportUDP(key);
    default:
        return {};
    }
}

QHash<int, QByteArray> ProxiesModel::roleNames() const
{
    static const QHash<int, QByteArray> roles = {
        {NameRole, "name"},
        {TypeStringRole, "typeString"},
        {IsGroupRole, "isGroup"},
        {NowRole, "now"},
        {GroupCountRole, "groupCount"},
        {DelayRole, "delay"},
        {AliveRole, "alive"},
        {SupportUdpRole, "supportUdp"}
    };
    return roles;
}

int ProxiesModel::count() const
{
    return m_names.size();
}

bool ProxiesModel::groupsOnly() const
{
    return m_groupsOnly;
}

void ProxiesModel::setGroupsOnly(bool groupsOnly)
{
    if (m_groupsOnly == groupsOnly) {
        return;
    }
    m_groupsOnly = groupsOnly;
    Q_EMIT groupsOnlyChanged();
    refresh();
}

void ProxiesModel::refresh()
{
    beginResetModel();

    const int total = static_cast<int>(getProxiesCount());
    m_names.clear();
    m_names.reserve(total);

    for (int i = 0; i < total; ++i) {
        uint64_t idx = static_cast<uint64_t>(i);
        char *key = getProxyKeyAt(&idx);
        const QString name = QString::fromUtf8(key);
        free(key);

        if (!m_groupsOnly) {
            m_names.append(name);
            continue;
        }
        if (getProxyIsGroup(keyOf(name.toUtf8()))) {
            m_names.append(name);
        }
    }

    endResetModel();
    Q_EMIT countChanged();
}

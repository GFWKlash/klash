/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProxyGroupModel.h"

#include <cstdlib>

#include "clash.h"

ProxyGroupModel::ProxyGroupModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int ProxyGroupModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_members.size();
}

QVariant ProxyGroupModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_members.size()) {
        return {};
    }

    const QByteArray name = m_members.at(index.row()).toUtf8();
    // The Go side only reads the string (C.GoString copies), so casting
    // away constness here is safe
    char *key = const_cast<char *>(name.constData());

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

QHash<int, QByteArray> ProxyGroupModel::roleNames() const
{
    static const QHash<int, QByteArray> roles = {
        {NameRole, "name"},
        {TypeStringRole, "typeString"},
        {IsGroupRole, "isGroup"},
        {DelayRole, "delay"},
        {AliveRole, "alive"},
        {SupportUdpRole, "supportUdp"}
    };
    return roles;
}

QString ProxyGroupModel::group() const
{
    return m_group;
}

void ProxyGroupModel::setGroup(const QString &group)
{
    if (m_group == group) {
        return;
    }
    m_group = group;
    Q_EMIT groupChanged();
    refresh();
}

QString ProxyGroupModel::now() const
{
    return m_now;
}

int ProxyGroupModel::count() const
{
    return m_members.size();
}

void ProxyGroupModel::refresh()
{
    beginResetModel();

    m_members.clear();
    if (!m_group.isEmpty()) {
        const QByteArray groupName = m_group.toUtf8();
        char *key = const_cast<char *>(groupName.constData());
        const uint64_t total = getProxyGroupCount(key);
        for (uint64_t i = 0; i < total; ++i) {
            uint64_t idx = i;
            char *value = getProxyGroupProxyAt(key, &idx);
            m_members.append(QString::fromUtf8(value));
            free(value);
        }

        char *nowValue = getProxyNow(key);
        const QString now = QString::fromUtf8(nowValue);
        free(nowValue);
        if (m_now != now) {
            m_now = now;
            Q_EMIT nowChanged();
        }
    }

    endResetModel();
    Q_EMIT countChanged();
}

QStringList ProxyGroupModel::memberNames() const
{
    return m_members;
}

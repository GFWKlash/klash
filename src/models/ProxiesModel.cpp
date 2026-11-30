/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProxiesModel.h"

#include "KlashCore.h"
#include "ProxySnapshotDiff.h"

ProxiesModel::ProxiesModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(KlashCore::instance(), &KlashCore::proxiesChanged, this, &ProxiesModel::sync);
    sync();
}

int ProxiesModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant ProxiesModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) {
        return {};
    }

    const KlashProxy &p = m_rows.at(index.row());
    switch (role) {
    case NameRole:
        return p.name;
    case TypeStringRole:
        return p.type;
    case IsGroupRole:
        return p.isGroup;
    case NowRole:
        return p.isGroup ? p.now : p.name;
    case GroupCountRole:
        return p.members.size();
    case DelayRole:
        return p.delay;
    case AliveRole:
        return p.alive;
    case SupportUdpRole:
        return p.udp;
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
    return m_rows.size();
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
    sync();
}

void ProxiesModel::refresh()
{
    KlashCore::instance()->refreshProxies();
}

QString ProxiesModel::nameAt(int row) const
{
    if (row < 0 || row >= m_rows.size()) {
        return {};
    }
    return m_rows.at(row).name;
}

bool ProxiesModel::hasName(const QString &name) const
{
    for (const KlashProxy &p : m_rows) {
        if (p.name == name) {
            return true;
        }
    }
    return false;
}

void ProxiesModel::sync()
{
    QVector<KlashProxy> next;
    const QVector<KlashProxy> &all = KlashCore::instance()->proxies();
    next.reserve(all.size());
    for (const KlashProxy &p : all) {
        if (!m_groupsOnly || p.isGroup) {
            next.append(p);
        }
    }

    const int before = m_rows.size();
    applyProxyRows(this, m_rows, next);
    if (before != m_rows.size()) {
        Q_EMIT countChanged();
    }
}

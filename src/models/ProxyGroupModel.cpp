/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProxyGroupModel.h"

#include "KlashCore.h"
#include "ProxySnapshotDiff.h"

ProxyGroupModel::ProxyGroupModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(KlashCore::instance(), &KlashCore::proxiesChanged, this, &ProxyGroupModel::sync);
}

int ProxyGroupModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant ProxyGroupModel::data(const QModelIndex &index, int role) const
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
    sync();
}

QString ProxyGroupModel::now() const
{
    return m_now;
}

int ProxyGroupModel::count() const
{
    return m_rows.size();
}

void ProxyGroupModel::refresh()
{
    KlashCore::instance()->refreshProxies();
}

QStringList ProxyGroupModel::memberNames() const
{
    QStringList names;
    names.reserve(m_rows.size());
    for (const KlashProxy &p : m_rows) {
        names.append(p.name);
    }
    return names;
}

void ProxyGroupModel::sync()
{
    auto *core = KlashCore::instance();
    QVector<KlashProxy> next;
    QString now;

    if (const KlashProxy *group = core->proxy(m_group)) {
        now = group->now;
        next.reserve(group->members.size());
        for (const QString &member : group->members) {
            if (const KlashProxy *p = core->proxy(member)) {
                next.append(*p);
            } else {
                KlashProxy placeholder;
                placeholder.name = member;
                next.append(placeholder);
            }
        }
    }

    const int before = m_rows.size();
    applyProxyRows(this, m_rows, next);
    if (before != m_rows.size()) {
        Q_EMIT countChanged();
    }
    if (m_now != now) {
        m_now = now;
        Q_EMIT nowChanged();
    }
}

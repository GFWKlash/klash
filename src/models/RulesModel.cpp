/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "RulesModel.h"


#include "KlashCore.h"
#include "KlashCoreClient.h"

RulesModel::RulesModel(QObject *parent)
    : QAbstractListModel(parent)
{
    // Rules only change when another config is loaded
    connect(KlashCore::instance(), &KlashCore::coreStarted, this, &RulesModel::refresh);
    connect(KlashCore::instance(), &KlashCore::configReloaded, this, &RulesModel::refresh);
    connect(KlashCore::instance(), &KlashCore::coreStopped, this, &RulesModel::refresh);
}

int RulesModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_payloads.size();
}

QVariant RulesModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_payloads.size()) {
        return {};
    }

    switch (role) {
    case TypeRole:
        return m_types.at(index.row());
    case PayloadRole:
        return m_payloads.at(index.row());
    case ProxyRole:
        return m_proxies.at(index.row());
    default:
        return {};
    }
}

QHash<int, QByteArray> RulesModel::roleNames() const
{
    static const QHash<int, QByteArray> roles = {
        {TypeRole, "type"},
        {PayloadRole, "payload"},
        {ProxyRole, "proxy"}
    };
    return roles;
}

int RulesModel::count() const
{
    return m_payloads.size();
}

void RulesModel::refresh()
{
    const QVector<KlashRule> rules = KlashCore::instance()->coreRunning()
        ? KlashCoreClient::instance()->rules()
        : QVector<KlashRule>{};

    beginResetModel();
    m_types.clear();
    m_payloads.clear();
    m_proxies.clear();
    m_types.reserve(rules.size());
    m_payloads.reserve(rules.size());
    m_proxies.reserve(rules.size());
    for (const KlashRule &rule : rules) {
        m_types.append(rule.type);
        m_payloads.append(rule.payload);
        m_proxies.append(rule.proxy);
    }
    endResetModel();
    Q_EMIT countChanged();
}

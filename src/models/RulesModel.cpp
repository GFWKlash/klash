/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "RulesModel.h"

#include <cstdlib>

#include "clash.h"

RulesModel::RulesModel(QObject *parent)
    : QAbstractListModel(parent)
{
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
    beginResetModel();

    forceUpdateRules();
    const int total = static_cast<int>(getRulesCount());

    m_types.clear();
    m_payloads.clear();
    m_proxies.clear();
    m_types.reserve(total);
    m_payloads.reserve(total);
    m_proxies.reserve(total);

    for (int i = 0; i < total; ++i) {
        uint64_t idx = static_cast<uint64_t>(i);

        char *value = getRuleTypeStringAt(&idx);
        m_types.append(QString::fromUtf8(value));
        free(value);

        value = getRulePayloadAt(&idx);
        m_payloads.append(QString::fromUtf8(value));
        free(value);

        value = getRuleProxyAt(&idx);
        m_proxies.append(QString::fromUtf8(value));
        free(value);
    }

    endResetModel();
    Q_EMIT countChanged();
}

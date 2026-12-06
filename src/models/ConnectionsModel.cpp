/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ConnectionsModel.h"

#include <QDateTime>
#include <QSet>

#include "KlashCore.h"

ConnectionsModel::ConnectionsModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_pollTimer, &QTimer::timeout, this, &ConnectionsModel::refresh);
    connect(KlashCore::instance(), &KlashCore::coreStopped, this, [this]() { merge({}); });
}

int ConnectionsModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant ConnectionsModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) {
        return {};
    }

    const KlashConnection &c = m_rows.at(index.row());
    switch (role) {
    case IdRole:
        return c.id;
    case HostRole:
        return c.host;
    case NetworkRole:
        return c.network;
    case TypeRole:
        return c.type;
    case ChainsRole:
        return c.chains;
    case RuleRole:
        return c.rule;
    case UploadRole:
        return c.upload;
    case DownloadRole:
        return c.download;
    case StartRole:
        return QDateTime::fromMSecsSinceEpoch(c.start);
    case ProcessRole:
        return c.process;
    default:
        return {};
    }
}

QHash<int, QByteArray> ConnectionsModel::roleNames() const
{
    static const QHash<int, QByteArray> roles = {
        {IdRole, "id"},
        {HostRole, "host"},
        {NetworkRole, "network"},
        {TypeRole, "type"},
        {ChainsRole, "chains"},
        {RuleRole, "rule"},
        {UploadRole, "upload"},
        {DownloadRole, "download"},
        {StartRole, "start"},
        {ProcessRole, "process"}
    };
    return roles;
}

int ConnectionsModel::count() const
{
    return m_rows.size();
}

bool ConnectionsModel::polling() const
{
    return m_pollTimer.isActive();
}

void ConnectionsModel::setPolling(bool polling)
{
    if (m_pollTimer.isActive() == polling) {
        return;
    }
    if (polling) {
        m_pollTimer.start(1000);
        refresh();
    } else {
        m_pollTimer.stop();
    }
    Q_EMIT pollingChanged();
}

void ConnectionsModel::refresh()
{
    if (!KlashCore::instance()->coreRunning()) {
        merge({});
        return;
    }
    merge(KlashCoreClient::instance()->connections());
}

void ConnectionsModel::merge(const QVector<KlashConnection> &next)
{
    const int before = m_rows.size();

    // 1. Drop the rows that are gone, back to front so indexes stay valid
    QSet<QString> nextIds;
    nextIds.reserve(next.size());
    for (const KlashConnection &c : next) {
        nextIds.insert(c.id);
    }
    for (int i = m_rows.size() - 1; i >= 0; --i) {
        if (!nextIds.contains(m_rows.at(i).id)) {
            // Coalesce a run of consecutive removals into one signal
            int first = i;
            while (first > 0 && !nextIds.contains(m_rows.at(first - 1).id)) {
                --first;
            }
            beginRemoveRows(QModelIndex(), first, i);
            m_rows.remove(first, i - first + 1);
            endRemoveRows();
            i = first;
        }
    }

    // 2. The remaining rows keep the snapshot's order (newest first, ties
    // by id), so they form a subsequence of next: walk both, updating
    // matches and inserting what is new
    for (int i = 0; i < next.size(); ++i) {
        const KlashConnection &c = next.at(i);
        if (i < m_rows.size() && m_rows.at(i).id == c.id) {
            if (m_rows.at(i) != c) {
                m_rows[i] = c;
                const QModelIndex idx = index(i);
                Q_EMIT dataChanged(idx, idx);
            }
            continue;
        }
        beginInsertRows(QModelIndex(), i, i);
        m_rows.insert(i, c);
        endInsertRows();
    }

    // Defensive: should the order ever disagree, trailing rows can remain
    if (m_rows.size() > next.size()) {
        beginRemoveRows(QModelIndex(), next.size(), m_rows.size() - 1);
        m_rows.resize(next.size());
        endRemoveRows();
    }

    if (before != m_rows.size()) {
        Q_EMIT countChanged();
    }
}

bool ConnectionsModel::closeConnection(const QString &id)
{
    // A failed close leaves the connection alive: say so instead of
    // reporting a success that never happened
    const QString error = KlashCoreClient::instance()->closeConnection(id);
    if (!error.isEmpty()) {
        return false;
    }
    refresh();
    return true;
}

void ConnectionsModel::closeAll()
{
    KlashCoreClient::instance()->closeAllConnections();
    refresh();
}

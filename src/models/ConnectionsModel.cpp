/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ConnectionsModel.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <cstdlib>

#include "clash.h"

ConnectionsModel::ConnectionsModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_pollTimer, &QTimer::timeout, this, &ConnectionsModel::refresh);
}

int ConnectionsModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_connections.size();
}

QVariant ConnectionsModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_connections.size()) {
        return {};
    }

    const QVariantMap row = m_connections.at(index.row());
    switch (role) {
    case IdRole:
        return row.value(QStringLiteral("id"));
    case HostRole:
        return row.value(QStringLiteral("host"));
    case NetworkRole:
        return row.value(QStringLiteral("network"));
    case TypeRole:
        return row.value(QStringLiteral("type"));
    case ChainsRole:
        return row.value(QStringLiteral("chains"));
    case RuleRole:
        return row.value(QStringLiteral("rule"));
    case UploadRole:
        return row.value(QStringLiteral("upload"));
    case DownloadRole:
        return row.value(QStringLiteral("download"));
    case StartRole:
        return row.value(QStringLiteral("start"));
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
        {StartRole, "start"}
    };
    return roles;
}

int ConnectionsModel::count() const
{
    return m_connections.size();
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
    char *json = getConnectionsSnapshot();
    const QJsonDocument doc = QJsonDocument::fromJson(QByteArray(json));
    free(json);
    if (!doc.isObject()) {
        return;
    }

    QVector<QVariantMap> rows;
    const QJsonArray connections = doc.object().value(QStringLiteral("connections")).toArray();
    for (const QJsonValue &value : connections) {
        const QJsonObject c = value.toObject();
        const QJsonObject metadata = c.value(QStringLiteral("metadata")).toObject();

        QString host = metadata.value(QStringLiteral("host")).toString();
        if (host.isEmpty()) {
            host = metadata.value(QStringLiteral("destinationIP")).toString();
            if (!metadata.value(QStringLiteral("destinationPort")).toString().isEmpty()) {
                host += ":" + metadata.value(QStringLiteral("destinationPort")).toString();
            }
        }

        rows.append(QVariantMap{
            {QStringLiteral("id"), c.value(QStringLiteral("id")).toString()},
            {QStringLiteral("host"), host},
            {QStringLiteral("network"), metadata.value(QStringLiteral("network")).toString()},
            {QStringLiteral("type"), metadata.value(QStringLiteral("type")).toString()},
            {QStringLiteral("chains"), c.value(QStringLiteral("chains")).toVariant().toStringList().join(QStringLiteral(" → "))},
            {QStringLiteral("rule"), c.value(QStringLiteral("rule")).toString()},
            {QStringLiteral("upload"), c.value(QStringLiteral("upload")).toVariant().toLongLong()},
            {QStringLiteral("download"), c.value(QStringLiteral("download")).toVariant().toLongLong()},
            {QStringLiteral("start"), c.value(QStringLiteral("start")).toString()},
        });
    }

    beginResetModel();
    m_connections = rows;
    endResetModel();
    Q_EMIT countChanged();
}

void ConnectionsModel::closeConnection(const QString &id)
{
    QByteArray idBytes = id.toUtf8();
    ::closeConnection(idBytes.data());
    refresh();
}

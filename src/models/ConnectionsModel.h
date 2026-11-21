/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QTimer>
#include <QVariantMap>
#include <QVector>

/*
 * Live list of the core's active connections, polled from the C-ABI
 * connections snapshot. Rows can be closed by id.
 */
class ConnectionsModel : public QAbstractListModel
{
    Q_OBJECT

    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // When set the snapshot is polled once per second
    Q_PROPERTY(bool polling READ polling WRITE setPolling NOTIFY pollingChanged)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        HostRole,
        NetworkRole,
        TypeRole,
        ChainsRole,
        RuleRole,
        UploadRole,
        DownloadRole,
        StartRole
    };

    explicit ConnectionsModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const;
    bool polling() const;
    void setPolling(bool polling);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void closeConnection(const QString &id);

signals:
    void countChanged();
    void pollingChanged();

private:
    QTimer m_pollTimer;
    QVector<QVariantMap> m_connections;
};

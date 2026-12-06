/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QTimer>
#include <QVector>

#include "KlashCoreClient.h"

// Active connections, newest first. Each poll is merged into the current
// rows by connection id (insert / remove / dataChanged), never a reset, so
// a view keeps its scroll position and selection while it updates.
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
        StartRole,
        ProcessRole
    };

    explicit ConnectionsModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const;
    bool polling() const;
    void setPolling(bool polling);

    Q_INVOKABLE void refresh();
    // Returns false when the core could not close it
    Q_INVOKABLE bool closeConnection(const QString &id);
    Q_INVOKABLE void closeAll();

    // Merge a new snapshot into the rows (public for tests)
    void merge(const QVector<KlashConnection> &next);

signals:
    void countChanged();
    void pollingChanged();

private:
    QTimer m_pollTimer;
    QVector<KlashConnection> m_rows;
};

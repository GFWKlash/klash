/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QVector>

#include "KlashCoreClient.h"

// All proxies (or only the groups) of the running core, in config order.
// Reads KlashCore's snapshot and follows it automatically.
class ProxiesModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // When set, only proxy groups are exposed (used by the proxies page)
    Q_PROPERTY(bool groupsOnly READ groupsOnly WRITE setGroupsOnly NOTIFY groupsOnlyChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        TypeStringRole,
        IsGroupRole,
        NowRole,
        GroupCountRole,
        DelayRole,
        AliveRole,
        SupportUdpRole
    };

    explicit ProxiesModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const;
    bool groupsOnly() const;
    void setGroupsOnly(bool groupsOnly);

    // Re-reads the snapshot from the core (kept for QML callers; the model
    // also follows KlashCore::proxiesChanged on its own)
    Q_INVOKABLE void refresh();

    // Row lookups for callers outside a delegate: the proxies page selects
    // the first group by name and checks that its selection still exists.
    // nameAt() returns an empty string for a row that is not there.
    Q_INVOKABLE QString nameAt(int row) const;
    Q_INVOKABLE bool hasName(const QString &name) const;

    void beginResetModelPublic() { beginResetModel(); }
    void endResetModelPublic() { endResetModel(); }

signals:
    void countChanged();
    void groupsOnlyChanged();

private:
    void sync();

    bool m_groupsOnly = false;
    QVector<KlashProxy> m_rows;
};

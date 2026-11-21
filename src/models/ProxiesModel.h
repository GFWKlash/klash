/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QStringList>

/*
 * Exposes every proxy currently loaded by the core (nodes and groups).
 * The values are read live from the embedded core on each data() call by
 * NAME (the core's name-keyed getters); refresh() snapshots the name list,
 * which makes the model immune to the core-side cache reordering.
 */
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

    Q_INVOKABLE void refresh();

signals:
    void countChanged();
    void groupsOnlyChanged();

private:
    bool m_groupsOnly = false;
    QStringList m_names;
};

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QStringList>
#include <QVector>

#include "KlashCoreClient.h"

// Members of one proxy group, in config order. Reads KlashCore's snapshot
// and follows it automatically.
class ProxyGroupModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString group READ group WRITE setGroup NOTIFY groupChanged)
    Q_PROPERTY(QString now READ now NOTIFY nowChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        TypeStringRole,
        IsGroupRole,
        DelayRole,
        AliveRole,
        SupportUdpRole
    };

    explicit ProxyGroupModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString group() const;
    void setGroup(const QString &group);
    QString now() const;
    int count() const;

    // Re-reads the snapshot from the core (kept for QML callers)
    Q_INVOKABLE void refresh();
    // Member names of the current group, e.g. for streaming a per-node
    // delay test from QML
    Q_INVOKABLE QStringList memberNames() const;

    void beginResetModelPublic() { beginResetModel(); }
    void endResetModelPublic() { endResetModel(); }

signals:
    void groupChanged();
    void nowChanged();
    void countChanged();

private:
    void sync();

    QString m_group;
    QString m_now;
    QVector<KlashProxy> m_rows;
};

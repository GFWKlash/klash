/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QStringList>

/*
 * Exposes the member nodes of one proxy group, including the group's
 * current selection. Set the group property to (re)build the list and
 * call refresh() to re-read live values such as delays.
 */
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

    Q_INVOKABLE void refresh();
    // Cached member names of the current group, e.g. for streaming a
    // per-node delay test from QML
    Q_INVOKABLE QStringList memberNames() const;

signals:
    void groupChanged();
    void nowChanged();
    void countChanged();

private:
    QString m_group;
    QStringList m_members;
    QString m_now;
};

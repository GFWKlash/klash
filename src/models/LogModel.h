/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QMutex>
#include <QStringList>
#include <QTimer>
#include <QVector>

/*
 * Ring buffer of core log entries. The Go log goroutine pushes entries
 * from its own threads (appendEntry is mutex-guarded); a main-thread
 * timer drains them into the model. Entries are filtered by level.
 */
class LogModel : public QAbstractListModel
{
    Q_OBJECT

    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // -1 shows everything, otherwise the mihomo log level to display
    // (Debug=0, Info=1, Warning=2, Error=3)
    Q_PROPERTY(int levelFilter READ levelFilter WRITE setLevelFilter NOTIFY levelFilterChanged)

public:
    enum Roles {
        TimeRole = Qt::UserRole + 1,
        LevelRole,
        MessageRole
    };

    static LogModel *instance();

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const;
    int levelFilter() const;
    void setLevelFilter(int level);

    // Thread-safe, called from the core log goroutine
    void appendEntry(int level, const QString &message);
    Q_INVOKABLE void clear();

    // Currently visible (level-filtered) entries joined as text, for
    // exporting or copying the log (docs/UX.md §4.4)
    Q_INVOKABLE QString exportText() const;
    Q_INVOKABLE bool copyAll();

signals:
    void countChanged();
    void levelFilterChanged();

private:
    explicit LogModel(QObject *parent = nullptr);

    struct Entry
    {
        QString time;
        int level = 0;
        QString message;
    };

    void drain();

    static constexpr int maxHistory = 2000;

    QTimer m_drainTimer;
    mutable QMutex m_mutex;
    QVector<Entry> m_pending;
    QVector<Entry> m_history; // all entries, capped
    QVector<Entry> m_view;    // entries matching the level filter
    int m_levelFilter = -1;
};

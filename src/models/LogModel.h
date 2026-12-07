/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractListModel>
#include <QList>
#include <QTimer>

#include "KlashCoreClient.h"

// Core log, polled from the core's ring buffer (logs.poll). New entries
// are appended and the oldest trimmed with row inserts / removals, so a
// view never jumps while the log scrolls.
class LogModel : public QAbstractListModel
{
    Q_OBJECT

    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // -1 shows everything, otherwise the mihomo log level to display
    // (Debug=0, Info=1, Warning=2, Error=3)
    Q_PROPERTY(int levelFilter READ levelFilter WRITE setLevelFilter NOTIFY levelFilterChanged)
    // Polling is bound to the log tab being visible (docs/UX.md §4.4):
    // the log is the one model that ticks even while nothing changes
    Q_PROPERTY(bool polling READ polling WRITE setPolling NOTIFY pollingChanged)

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
    bool polling() const;
    void setPolling(bool polling);

    Q_INVOKABLE void clear();

    // Currently visible (level-filtered) entries joined as text, for
    // exporting or copying the log (docs/UX.md §4.4)
    Q_INVOKABLE QString exportText() const;
    Q_INVOKABLE bool copyAll();

    // Appends entries as if polled (public for tests)
    void append(const QVector<KlashLogEntry> &entries);

    static constexpr int maxHistory = 2000;

signals:
    void countChanged();
    void levelFilterChanged();
    void pollingChanged();

private:
    explicit LogModel(QObject *parent = nullptr);

    void poll();
    bool matches(const KlashLogEntry &entry) const;

    QTimer m_pollTimer;
    bool m_polling = false;
    quint64 m_lastSeq = 0;
    QList<KlashLogEntry> m_history; // all entries, capped
    QList<KlashLogEntry> m_view;    // entries matching the level filter
    int m_levelFilter = -1;
};

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "LogModel.h"

#include <QClipboard>
#include <QDateTime>
#include <QGuiApplication>

LogModel::LogModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_drainTimer, &QTimer::timeout, this, &LogModel::drain);
    m_drainTimer.start(250);
}

LogModel *LogModel::instance()
{
    static LogModel model;
    return &model;
}

int LogModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_view.size();
}

QVariant LogModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_view.size()) {
        return {};
    }

    const Entry &entry = m_view.at(index.row());
    switch (role) {
    case TimeRole:
        return entry.time;
    case LevelRole:
        return entry.level;
    case MessageRole:
        return entry.message;
    default:
        return {};
    }
}

QHash<int, QByteArray> LogModel::roleNames() const
{
    static const QHash<int, QByteArray> roles = {
        {TimeRole, "time"},
        {LevelRole, "level"},
        {MessageRole, "message"}
    };
    return roles;
}

int LogModel::count() const
{
    return m_view.size();
}

int LogModel::levelFilter() const
{
    return m_levelFilter;
}

void LogModel::setLevelFilter(int level)
{
    if (m_levelFilter == level) {
        return;
    }
    m_levelFilter = level;
    Q_EMIT levelFilterChanged();

    beginResetModel();
    m_view.clear();
    for (const Entry &entry : m_history) {
        if (m_levelFilter < 0 || entry.level == m_levelFilter) {
            m_view.append(entry);
        }
    }
    endResetModel();
    Q_EMIT countChanged();
}

void LogModel::appendEntry(int level, const QString &message)
{
    QMutexLocker locker(&m_mutex);
    m_pending.append(Entry{QDateTime::currentDateTime().toString(QStringLiteral("hh:mm:ss.zzz")), level, message});
}

void LogModel::clear()
{
    beginResetModel();
    m_view.clear();
    QMutexLocker locker(&m_mutex);
    m_history.clear();
    m_pending.clear();
    Q_EMIT countChanged();
    endResetModel();
}

QString LogModel::exportText() const
{
    // The visible view (already level-filtered) rendered as plain text
    QStringList lines;
    lines.reserve(m_view.size());
    for (const Entry &entry : m_view) {
        lines.append(QStringLiteral("%1  %2").arg(entry.time, entry.message));
    }
    return lines.join(QLatin1Char('\n'));
}

bool LogModel::copyAll()
{
    const QString text = exportText();
    if (text.isEmpty()) {
        return false;
    }
    QGuiApplication::clipboard()->setText(text);
    return true;
}

void LogModel::drain()
{
    QVector<Entry> drained;
    {
        QMutexLocker locker(&m_mutex);
        drained.swap(m_pending);
    }
    if (drained.isEmpty()) {
        return;
    }

    for (const Entry &entry : drained) {
        m_history.append(entry);
    }
    while (m_history.size() > maxHistory) {
        m_history.removeFirst();
    }

    // Once the history reached the cap the oldest rows shift out of the
    // view too; a full rebuild is the simplest correct response
    const bool needsFullReset = m_history.size() >= maxHistory;

    int insertAt = m_view.size();
    int inserted = 0;
    for (const Entry &entry : drained) {
        if (m_levelFilter < 0 || entry.level == m_levelFilter) {
            ++inserted;
        }
    }

    if (needsFullReset) {
        beginResetModel();
        m_view.clear();
        for (const Entry &entry : m_history) {
            if (m_levelFilter < 0 || entry.level == m_levelFilter) {
                m_view.append(entry);
            }
        }
        endResetModel();
    } else if (inserted > 0) {
        beginInsertRows(QModelIndex(), insertAt, insertAt + inserted - 1);
        for (const Entry &entry : drained) {
            if (m_levelFilter < 0 || entry.level == m_levelFilter) {
                m_view.append(entry);
            }
        }
        endInsertRows();
    }
    Q_EMIT countChanged();
}

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "LogModel.h"

#include <QClipboard>
#include <QDateTime>
#include <QGuiApplication>

namespace
{
QString formatTime(qint64 ms)
{
    return QDateTime::fromMSecsSinceEpoch(ms).toString(QStringLiteral("hh:mm:ss.zzz"));
}
} // namespace

LogModel::LogModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_pollTimer, &QTimer::timeout, this, &LogModel::poll);
    // Not started here: the visible log page binds polling (a timer that
    // ticks from construction would poll for the whole session, tab or
    // no tab)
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

    const KlashLogEntry &entry = m_view.at(index.row());
    switch (role) {
    case TimeRole:
        return formatTime(entry.time);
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

bool LogModel::polling() const
{
    return m_polling;
}

void LogModel::setPolling(bool polling)
{
    if (m_polling == polling) {
        return;
    }
    m_polling = polling;
    if (m_polling) {
        m_pollTimer.start(250);
    } else {
        m_pollTimer.stop();
    }
    Q_EMIT pollingChanged();
}

bool LogModel::matches(const KlashLogEntry &entry) const
{
    return m_levelFilter < 0 || entry.level == m_levelFilter;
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
    for (const KlashLogEntry &entry : std::as_const(m_history)) {
        if (matches(entry)) {
            m_view.append(entry);
        }
    }
    endResetModel();
    Q_EMIT countChanged();
}

void LogModel::clear()
{
    beginResetModel();
    m_view.clear();
    m_history.clear();
    endResetModel();
    Q_EMIT countChanged();
}

QString LogModel::exportText() const
{
    // The visible view (already level-filtered) rendered as plain text
    QStringList lines;
    lines.reserve(m_view.size());
    for (const KlashLogEntry &entry : m_view) {
        lines.append(QStringLiteral("%1  %2").arg(formatTime(entry.time), entry.message));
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

void LogModel::poll()
{
    quint64 last = m_lastSeq;
    const QVector<KlashLogEntry> entries = KlashCoreClient::instance()->pollLogs(m_lastSeq, &last);
    m_lastSeq = last;
    append(entries);
}

void LogModel::append(const QVector<KlashLogEntry> &entries)
{
    if (entries.isEmpty()) {
        return;
    }
    const int before = m_view.size();

    // Trim the oldest history first; the trimmed entries that are visible
    // are exactly the first rows of the view
    const int overflow = m_history.size() + entries.size() - maxHistory;
    if (overflow > 0) {
        const int fromHistory = qMin(overflow, int(m_history.size()));
        int visibleTrimmed = 0;
        for (int i = 0; i < fromHistory; ++i) {
            if (matches(m_history.at(i))) {
                ++visibleTrimmed;
            }
        }
        m_history.remove(0, fromHistory);
        if (visibleTrimmed > 0) {
            beginRemoveRows(QModelIndex(), 0, visibleTrimmed - 1);
            m_view.remove(0, visibleTrimmed);
            endRemoveRows();
        }
    }

    // A single poll larger than the cap keeps only its newest entries
    const int skip = qMax(0, int(entries.size()) - maxHistory);
    QList<KlashLogEntry> visible;
    for (int i = skip; i < entries.size(); ++i) {
        m_history.append(entries.at(i));
        if (matches(entries.at(i))) {
            visible.append(entries.at(i));
        }
    }
    if (!visible.isEmpty()) {
        beginInsertRows(QModelIndex(), m_view.size(), m_view.size() + visible.size() - 1);
        m_view.append(visible);
        endInsertRows();
    }

    if (before != m_view.size()) {
        Q_EMIT countChanged();
    }
}

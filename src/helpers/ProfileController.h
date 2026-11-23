/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QObject>
#include <QNetworkAccessManager>
#include <QVariantList>

/*
 * Manages the clash configuration profiles: import from file or
 * subscription URL, activation (hot switch of the running core) and
 * removal. The profile list is persisted as a JSON index next to the
 * profile files, the active profile id in QSettings.
 */
class ProfileController : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QString activeProfile READ activeProfile NOTIFY profilesChanged)

public:
    static ProfileController *instance();

    QVariantList profiles() const;
    QString activeProfile() const;
    QString activeProfilePath() const;

    Q_INVOKABLE void importFromUrl(const QString &url, const QString &name);
    Q_INVOKABLE void importFromFile(const QString &path, const QString &name);
    // Hot-switches the running core to the profile; records it as active
    Q_INVOKABLE bool activate(const QString &id);
    Q_INVOKABLE void removeProfile(const QString &id);
    // Re-download a remote profile from its source URL
    Q_INVOKABLE void updateProfile(const QString &id);

signals:
    void profilesChanged();
    void profileActivated(const QString &id);
    void profileImported(const QString &id);
    void profileError(const QString &message);

private:
    explicit ProfileController(QObject *parent = nullptr);

    QString profilesDir() const;
    QString indexPath() const;
    void loadIndex();
    void saveIndex() const;
    void addProfile(const QString &name, const QString &source,
                    const QString &content, const QVariantMap &userInfo);
    bool verifyContent(const QByteArray &content);
    // Apply a profile file to the running core (no-op when stopped)
    bool reloadRunningCore(const QString &path);
    QVariantMap findProfile(const QString &id) const;
    void fetchUrl(const QString &id, const QString &url, const QString &name);

    QVariantList m_profiles;
    QString m_activeId;
    QNetworkAccessManager m_nam;
};

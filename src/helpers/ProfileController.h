/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QThreadPool>
#include <QVariantList>

#include <functional>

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
    // The last import / update / activation failure, for the inline error
    // on the Profiles page; cleared by the next successful operation
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    // True while a subscription download, a verification or a reload is in
    // flight; several can run at once (docs/UX.md §3.4)
    Q_PROPERTY(bool fetching READ fetching NOTIFY fetchingChanged)

public:
    static ProfileController *instance();

    QVariantList profiles() const;
    QString activeProfile() const;
    QString activeProfilePath() const;
    QString lastError() const;
    bool fetching() const;

    // Re-reads the profile index from disk (Ctrl+R on the Profiles page)
    Q_INVOKABLE void reload();
    Q_INVOKABLE void importFromUrl(const QString &url, const QString &name);
    Q_INVOKABLE void importFromFile(const QString &path, const QString &name);
    // Hot-switches the running core to the profile and records it as
    // active; clicking the active profile does nothing. The outcome comes
    // back through profileActivated / profileError
    Q_INVOKABLE void activate(const QString &id);
    Q_INVOKABLE void removeProfile(const QString &id);
    // Re-download a remote profile from its source URL
    Q_INVOKABLE void updateProfile(const QString &id);

signals:
    void profilesChanged();
    void lastErrorChanged();
    void fetchingChanged();
    void profileActivated(const QString &id);
    void profileImported(const QString &id);
    void profileError(const QString &message);

private:
    explicit ProfileController(QObject *parent = nullptr);

    QString profilesDir() const;
    QString indexPath() const;
    void loadIndex();
    bool saveIndex();
    void addProfile(const QString &name, const QString &source,
                    const QString &content, const QVariantMap &userInfo);
    // Verifies / applies on the pool, then runs the continuation on the
    // GUI thread; verifyAsync's continuation is the success path only
    void verifyAsync(const QByteArray &content, const std::function<void()> &onDone);
    void reloadCoreAsync(const QString &path, const std::function<void(bool)> &onDone);
    QVariantMap findProfile(const QString &id) const;
    void fetchUrl(const QString &id, const QString &url, const QString &name);
    // The refresh path of fetchUrl, once the new content is verified
    void applyUpdate(const QString &id, const QString &content,
                     const QVariantMap &userInfo);
    void setError(const QString &message);
    // Busy bookkeeping; downloads, verifications and reloads can overlap
    void beginFetch();
    void endFetch();
    QVariantList m_profiles;
    QString m_activeId;
    QString m_lastError;
    int m_fetchCount = 0;
    // Activations queued on m_reloadPool, and the profile the last one
    // switches to: until they land, that is the profile that counts
    int m_activationsInFlight = 0;
    QString m_targetId;
    // One thread: reloads apply in the order they were asked for
    QThreadPool m_reloadPool;
    QNetworkAccessManager m_nam;
};

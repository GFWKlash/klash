/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProfileController.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QSaveFile>
#include <memory>

#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>

#include "KlashCore.h"
#include "KlashCoreClient.h"
#include "KlashPaths.h"

namespace
{

QVariantMap parseSubscriptionUserInfo(const QByteArray &header)
{
    // Format: "upload=123; download=456; total=789; expire=1750000000"
    QVariantMap info;
    const QList<QByteArray> pairs = header.split(';');
    for (const QByteArray &pair : pairs) {
        const QList<QByteArray> kv = pair.trimmed().split('=');
        if (kv.size() != 2) {
            continue;
        }
        info.insert(QString::fromUtf8(kv.first()).trimmed(), QString::fromUtf8(kv.last()).trimmed());
    }
    return info;
}

} // namespace

ProfileController::ProfileController(QObject *parent)
    : QObject(parent)
{
    loadIndex();
}

ProfileController *ProfileController::instance()
{
    static ProfileController controller;
    return &controller;
}

QString ProfileController::lastError() const
{
    return m_lastError;
}

bool ProfileController::fetching() const
{
    return m_fetchCount > 0;
}

// Several subscriptions can download at once: the indicator stays on
// until the last one finishes, not until the first
void ProfileController::beginFetch()
{
    if (m_fetchCount++ == 0) {
        Q_EMIT fetchingChanged();
    }
}

void ProfileController::endFetch()
{
    if (--m_fetchCount == 0) {
        Q_EMIT fetchingChanged();
    }
}

// Re-reads the profile index from disk (Ctrl+R on the Profiles page)
void ProfileController::reload()
{
    loadIndex();
    Q_EMIT profilesChanged();
}

// Stores the failure for the Profiles page's inline error and surfaces it
// through the snackbar in the same stroke
void ProfileController::setError(const QString &message)
{
    if (m_lastError == message) {
        return;
    }
    m_lastError = message;
    Q_EMIT lastErrorChanged();
    if (!message.isEmpty()) {
        Q_EMIT profileError(message);
    }
}

QString ProfileController::profilesDir() const
{
    return KlashPaths::profilesDir();
}

QString ProfileController::indexPath() const
{
    return KlashPaths::dataDir() + QStringLiteral("/profiles.json");
}

void ProfileController::loadIndex()
{
    m_profiles.clear();

    QFile file(indexPath());
    if (!file.open(QIODevice::ReadOnly)) {
        return;
    }

    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    const QJsonObject root = doc.object();
    m_activeId = root.value(QStringLiteral("active")).toString();
    const QJsonArray entries = root.value(QStringLiteral("profiles")).toArray();
    for (const QJsonValue &value : entries) {
        m_profiles.append(value.toObject().toVariantMap());
    }
}

bool ProfileController::saveIndex()
{
    QJsonArray entries;
    for (const QVariant &v : m_profiles) {
        entries.append(QJsonObject::fromVariantMap(v.toMap()));
    }

    QJsonObject root;
    root.insert(QStringLiteral("active"), m_activeId);
    root.insert(QStringLiteral("profiles"), entries);

    // QSaveFile writes a temporary file and renames it into place on
    // commit: a crash mid-write must not leave an empty or half-written
    // index behind, which would read as "all profiles gone"
    QSaveFile file(indexPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        setError(QStringLiteral("cannot write %1").arg(indexPath()));
        return false;
    }
    file.write(QJsonDocument(QJsonObject{root}).toJson());
    if (!file.commit()) {
        setError(QStringLiteral("cannot write %1").arg(indexPath()));
        return false;
    }
    return true;
}

QVariantList ProfileController::profiles() const
{
    return m_profiles;
}

QString ProfileController::activeProfile() const
{
    return m_activeId;
}

QVariantMap ProfileController::findProfile(const QString &id) const
{
    for (const QVariant &v : m_profiles) {
        const QVariantMap p = v.toMap();
        if (p.value(QStringLiteral("id")).toString() == id) {
            return p;
        }
    }
    return {};
}

QString ProfileController::activeProfilePath() const
{
    const QVariantMap p = findProfile(m_activeId);
    if (p.isEmpty()) {
        return {};
    }
    return profilesDir() + "/" + p.value(QStringLiteral("fileName")).toString();
}

bool ProfileController::verifyContent(const QByteArray &content)
{
    const QString error = KlashCoreClient::instance()->verify(content);
    if (!error.isEmpty()) {
        setError(error);
        return false;
    }
    return true;
}

void ProfileController::addProfile(const QString &name, const QString &source,
                                   const QString &content, const QVariantMap &userInfo)
{
    QDir().mkpath(profilesDir());

    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QString fileName = id + ".yaml";

    {
        // Scope the handle: the file must be flushed to disk before the
        // profile is activated below (clashUpdateConfig reads it back)
        QFile file(profilesDir() + "/" + fileName);
        if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            setError(QStringLiteral("cannot write profile file"));
            return;
        }
        file.write(content.toUtf8());
    }

    QVariantMap profile{
        {QStringLiteral("id"), id},
        {QStringLiteral("name"), name},
        {QStringLiteral("source"), source},
        {QStringLiteral("fileName"), fileName},
        {QStringLiteral("added"), QDateTime::currentSecsSinceEpoch()},
        {QStringLiteral("updated"), QDateTime::currentSecsSinceEpoch()},
        {QStringLiteral("upload"), userInfo.value(QStringLiteral("upload"), QStringLiteral("0")).toLongLong()},
        {QStringLiteral("download"), userInfo.value(QStringLiteral("download"), QStringLiteral("0")).toLongLong()},
        {QStringLiteral("total"), userInfo.value(QStringLiteral("total"), QStringLiteral("0")).toLongLong()},
        {QStringLiteral("expire"), userInfo.value(QStringLiteral("expire"), QStringLiteral("0")).toLongLong()},
    };

    m_profiles.append(profile);
    saveIndex();
    Q_EMIT profilesChanged();

    // A first profile becomes active right away; a later import must not
    // silently switch the running core over to itself
    if (m_activeId.isEmpty()) {
        activate(id);
    }
    setError({});
    Q_EMIT profileImported(id);
}

void ProfileController::importFromFile(const QString &path, const QString &name)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        setError(QStringLiteral("cannot read %1").arg(path));
        return;
    }
    const QString content = QString::fromUtf8(file.readAll());
    if (!verifyContent(content.toUtf8())) {
        return;
    }

    const QFileInfo info(path);
    addProfile(name.isEmpty() ? info.baseName() : name,
               QStringLiteral("file:") + path,
               content,
               {});
}

// Downloads a subscription. id empty imports a new profile from it; a
// profile id refreshes that entry's content. Both entry points used to
// carry a copy of this each.
void ProfileController::fetchUrl(const QString &id, const QString &url, const QString &name)
{
    QNetworkRequest request{QUrl(url)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    // Subscription servers serve different content per client; name
    // ourselves instead of staying silent
    request.setRawHeader(QByteArrayLiteral("User-Agent"), QByteArrayLiteral("klash"));
    // A subscription that never answers must not leave the row busy for
    // ever (docs/UX.md §3.4)
    request.setTransferTimeout(30 * 1000);
    QNetworkReply *reply = m_nam.get(request);
    beginFetch();

    // The body is bounded: a broken or hostile server must not grow the
    // buffer without end
    auto buffer = std::make_shared<QByteArray>();
    constexpr qint64 maxBytes = 32 * 1024 * 1024;
    // maxBytes is constexpr: usable in the lambda without capturing it
    QObject::connect(reply, &QNetworkReply::readyRead, reply, [reply, buffer]() {
        *buffer += reply->readAll();
        if (buffer->size() > maxBytes) {
            reply->abort(); // finished reports OperationCanceledError
        }
    });

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, buffer, id, url, name]() {
        reply->deleteLater();
        endFetch();
        if (reply->error() != QNetworkReply::NoError) {
            setError(reply->errorString());
            return;
        }

        const QString content = QString::fromUtf8(*buffer);
        if (!verifyContent(content.toUtf8())) {
            return;
        }

        const QVariantMap userInfo = parseSubscriptionUserInfo(
            reply->rawHeader(QByteArrayLiteral("subscription-userinfo")));

        if (id.isEmpty()) {
            QString profileName = name;
            if (profileName.isEmpty()) {
                profileName = QUrl(url).host();
            }
            addProfile(profileName, url, content, userInfo);
            return;
        }

        for (int i = 0; i < m_profiles.size(); ++i) {
            QVariantMap p = m_profiles.at(i).toMap();
            if (p.value(QStringLiteral("id")).toString() != id) {
                continue;
            }

            const QString path = profilesDir() + "/" + p.value(QStringLiteral("fileName")).toString();
            {
                // Scoped so the file is flushed before the core reads it
                QFile file(path);
                if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                    setError(QStringLiteral("cannot write profile file"));
                    return;
                }
                file.write(content.toUtf8());
            }

            // An updated active profile must take effect right away
            if (id == m_activeId) {
                reloadRunningCore(path);
            }

            p.insert(QStringLiteral("updated"), QDateTime::currentSecsSinceEpoch());
            p.insert(QStringLiteral("upload"), userInfo.value(QStringLiteral("upload"), QStringLiteral("0")).toLongLong());
            p.insert(QStringLiteral("download"), userInfo.value(QStringLiteral("download"), QStringLiteral("0")).toLongLong());
            p.insert(QStringLiteral("total"), userInfo.value(QStringLiteral("total"), QStringLiteral("0")).toLongLong());
            p.insert(QStringLiteral("expire"), userInfo.value(QStringLiteral("expire"), QStringLiteral("0")).toLongLong());
            m_profiles.replace(i, p);
            setError({});
            break;
        }

        saveIndex();
        Q_EMIT profilesChanged();
    });
}

void ProfileController::importFromUrl(const QString &url, const QString &name)
{
    fetchUrl(QString(), url, name);
}

void ProfileController::updateProfile(const QString &id)
{
    const QVariantMap profile = findProfile(id);
    const QString source = profile.value(QStringLiteral("source")).toString();
    if (profile.isEmpty() || !source.startsWith(QStringLiteral("http"))) {
        return;
    }

    fetchUrl(id, source, {});
}

bool ProfileController::reloadRunningCore(const QString &path)
{
    const QString error = KlashCore::instance()->reloadConfig(path);
    if (!error.isEmpty()) {
        setError(error);
        return false;
    }
    return true;
}

bool ProfileController::activate(const QString &id)
{
    const QVariantMap profile = findProfile(id);
    if (profile.isEmpty()) {
        return false;
    }

    const QString path = profilesDir() + "/" + profile.value(QStringLiteral("fileName")).toString();

    if (!reloadRunningCore(path)) {
        return false;
    }

    // The next startCore() must load this profile too, not whichever one
    // was active at launch
    KlashCore::instance()->setConfigOverride(path);

    m_activeId = id;
    saveIndex();
    Q_EMIT profilesChanged();
    Q_EMIT profileActivated(id);
    setError({});
    return true;
}

void ProfileController::removeProfile(const QString &id)
{
    const QVariantMap profile = findProfile(id);
    if (profile.isEmpty()) {
        return;
    }

    QFile(profilesDir() + "/" + profile.value(QStringLiteral("fileName")).toString()).remove();

    for (int i = 0; i < m_profiles.size(); ++i) {
        if (m_profiles.at(i).toMap().value(QStringLiteral("id")).toString() == id) {
            m_profiles.removeAt(i);
            break;
        }
    }

    if (m_activeId == id) {
        m_activeId.clear();
        // Fall back to the built-in default config on next start
        KlashCore::instance()->setConfigOverride({});
        QFile(KlashCore::instance()->configPath()).remove();
    }

    saveIndex();
    Q_EMIT profilesChanged();
}

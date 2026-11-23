/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "ProfileController.h"

#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>

#include <cstdlib>

#include "clash.h"
#include "KlashCore.h"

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

QString ProfileController::profilesDir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/profiles";
}

QString ProfileController::indexPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/profiles.json";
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

void ProfileController::saveIndex() const
{
    QJsonArray entries;
    for (const QVariant &v : m_profiles) {
        entries.append(QJsonObject::fromVariantMap(v.toMap()));
    }

    QJsonObject root;
    root.insert(QStringLiteral("active"), m_activeId);
    root.insert(QStringLiteral("profiles"), entries);

    QFile file(indexPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    file.write(QJsonDocument(QJsonObject{root}).toJson());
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
    char *result = verifyClashConfig(const_cast<char *>(content.constData()));
    const QString resultText = QString::fromUtf8(result);
    free(result);
    if (resultText != QStringLiteral("success")) {
        Q_EMIT profileError(resultText);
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
            Q_EMIT profileError(QStringLiteral("cannot write profile file"));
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

    activate(id);
    Q_EMIT profileImported(id);
}

void ProfileController::importFromFile(const QString &path, const QString &name)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        Q_EMIT profileError(QStringLiteral("cannot read %1").arg(path));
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

void ProfileController::importFromUrl(const QString &url, const QString &name)
{
    QNetworkRequest request{QUrl(url)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    QNetworkReply *reply = m_nam.get(request);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, url, name]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            Q_EMIT profileError(reply->errorString());
            return;
        }

        const QString content = QString::fromUtf8(reply->readAll());
        if (!verifyContent(content.toUtf8())) {
            return;
        }

        const QVariantMap userInfo = parseSubscriptionUserInfo(
            reply->rawHeader(QByteArrayLiteral("subscription-userinfo")));

        QString profileName = name;
        if (profileName.isEmpty()) {
            profileName = QUrl(url).host();
        }

        addProfile(profileName, url, content, userInfo);
    });
}

void ProfileController::updateProfile(const QString &id)
{
    const QVariantMap profile = findProfile(id);
    const QString source = profile.value(QStringLiteral("source")).toString();
    if (profile.isEmpty() || !source.startsWith(QStringLiteral("http"))) {
        return;
    }

    QNetworkRequest request{QUrl(source)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    QNetworkReply *reply = m_nam.get(request);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, id]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            Q_EMIT profileError(reply->errorString());
            return;
        }

        const QString content = QString::fromUtf8(reply->readAll());
        if (!verifyContent(content.toUtf8())) {
            return;
        }

        const QVariantMap userInfo = parseSubscriptionUserInfo(
            reply->rawHeader(QByteArrayLiteral("subscription-userinfo")));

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
                    Q_EMIT profileError(QStringLiteral("cannot write profile file"));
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
            break;
        }

        saveIndex();
        Q_EMIT profilesChanged();
    });
}

bool ProfileController::reloadRunningCore(const QString &path)
{
    if (!KlashCore::instance()->coreRunning()) {
        return true;
    }

    QByteArray pathBytes = path.toUtf8();
    char *result = clashUpdateConfig(pathBytes.data());
    const QString resultText = QString::fromUtf8(result);
    free(result);
    if (resultText != QStringLiteral("success")) {
        Q_EMIT profileError(resultText);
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

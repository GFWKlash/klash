/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashCoreClient.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QMutexLocker>

#include "klash_core.h"

QByteArray KlashCgoTransport::call(const QByteArray &request)
{
    // klashCall only reads the request (C.GoString copies it)
    char *response = klashCall(const_cast<char *>(request.constData()));
    const QByteArray out(response);
    klashFree(response);
    return out;
}

KlashCoreClient::KlashCoreClient()
    : m_transport(std::make_shared<KlashCgoTransport>())
{
}

KlashCoreClient *KlashCoreClient::instance()
{
    static KlashCoreClient client;
    return &client;
}

void KlashCoreClient::setTransport(std::shared_ptr<KlashCoreTransport> transport)
{
    QMutexLocker locker(&m_mutex);
    m_transport = std::move(transport);
}

std::shared_ptr<KlashCoreTransport> KlashCoreClient::transport() const
{
    QMutexLocker locker(&m_mutex);
    return m_transport;
}

QJsonValue KlashCoreClient::call(const QString &method, const QJsonObject &params, QString *error) const
{
    QJsonObject request{{QStringLiteral("method"), method}};
    if (!params.isEmpty()) {
        request.insert(QStringLiteral("params"), params);
    }

    const auto t = transport();
    const QByteArray raw = t ? t->call(QJsonDocument(request).toJson(QJsonDocument::Compact)) : QByteArray();

    const QJsonObject response = QJsonDocument::fromJson(raw).object();
    if (!response.value(QStringLiteral("ok")).toBool()) {
        if (error) {
            *error = response.value(QStringLiteral("error")).toString();
            if (error->isEmpty()) {
                *error = QStringLiteral("no response from the core");
            }
        }
        return {};
    }
    if (error) {
        error->clear();
    }
    return response.value(QStringLiteral("result"));
}

// ---- lifecycle ----

QString KlashCoreClient::init(const QString &homeDir, QString *configPath) const
{
    QString error;
    const QJsonObject r = call(QStringLiteral("core.init"), {{QStringLiteral("home"), homeDir}}, &error).toObject();
    if (configPath) {
        *configPath = r.value(QStringLiteral("configPath")).toString();
    }
    return error;
}

QString KlashCoreClient::version() const
{
    return call(QStringLiteral("core.version")).toString();
}

KlashStartResult KlashCoreClient::start(const QString &configFile, bool checkPort, int tunFd) const
{
    QJsonObject params{
        {QStringLiteral("config"), configFile},
        {QStringLiteral("checkPort"), checkPort},
    };
    if (tunFd > 0) {
        params.insert(QStringLiteral("tunFd"), tunFd);
    }

    KlashStartResult result;
    const QJsonObject r = call(QStringLiteral("core.start"), params, &result.error).toObject();
    result.requestedMixedPort = r.value(QStringLiteral("requestedMixedPort")).toInt();
    result.mixedPort = r.value(QStringLiteral("mixedPort")).toInt();
    return result;
}

QString KlashCoreClient::stop() const
{
    QString error;
    call(QStringLiteral("core.stop"), {}, &error);
    return error;
}

QString KlashCoreClient::reload(const QString &configFile) const
{
    QString error;
    call(QStringLiteral("core.reload"), {{QStringLiteral("config"), configFile}}, &error);
    return error;
}

void KlashCoreClient::setSystemDns(const QStringList &servers) const
{
    call(QStringLiteral("dns.setSystem"), {{QStringLiteral("servers"), QJsonArray::fromStringList(servers)}});
}

// ---- config ----

QString KlashCoreClient::verify(const QByteArray &content) const
{
    QString error;
    call(QStringLiteral("config.verify"), {{QStringLiteral("content"), QString::fromUtf8(content)}}, &error);
    return error;
}

namespace
{
KlashGeneral generalFrom(const QJsonObject &o)
{
    KlashGeneral g;
    if (o.isEmpty()) {
        return g;
    }
    g.mode = o.value(QStringLiteral("mode")).toInt(-1);
    g.mixedPort = o.value(QStringLiteral("mixedPort")).toInt();
    g.httpPort = o.value(QStringLiteral("httpPort")).toInt();
    g.socksPort = o.value(QStringLiteral("socksPort")).toInt();
    g.redirPort = o.value(QStringLiteral("redirPort")).toInt();
    g.tproxyPort = o.value(QStringLiteral("tproxyPort")).toInt();
    g.ipv6 = o.value(QStringLiteral("ipv6")).toBool();
    g.allowLan = o.value(QStringLiteral("allowLan")).toBool();
    g.bindAddress = o.value(QStringLiteral("bindAddress")).toString();
    g.logLevel = o.value(QStringLiteral("logLevel")).toInt(-1);
    return g;
}
} // namespace

KlashGeneral KlashCoreClient::general() const
{
    return generalFrom(call(QStringLiteral("config.general")).toObject());
}

KlashGeneral KlashCoreClient::patch(const QJsonObject &fields, QString *error) const
{
    return generalFrom(call(QStringLiteral("config.patch"), fields, error).toObject());
}

// ---- proxies ----

QVector<KlashProxy> KlashCoreClient::proxies() const
{
    QVector<KlashProxy> list;
    const QJsonArray array = call(QStringLiteral("proxies.list")).toArray();
    list.reserve(array.size());
    for (const QJsonValue &v : array) {
        const QJsonObject o = v.toObject();
        KlashProxy p;
        p.name = o.value(QStringLiteral("name")).toString();
        p.type = o.value(QStringLiteral("type")).toString();
        p.isGroup = o.value(QStringLiteral("isGroup")).toBool();
        p.now = o.value(QStringLiteral("now")).toString();
        for (const QJsonValue &m : o.value(QStringLiteral("members")).toArray()) {
            p.members.append(m.toString());
        }
        p.delay = o.value(QStringLiteral("delay")).toInt();
        p.alive = o.value(QStringLiteral("alive")).toBool();
        p.udp = o.value(QStringLiteral("udp")).toBool();
        list.append(p);
    }
    return list;
}

QString KlashCoreClient::selectProxy(const QString &group, const QString &name) const
{
    QString error;
    call(QStringLiteral("proxies.select"), {{QStringLiteral("group"), group}, {QStringLiteral("name"), name}}, &error);
    return error;
}

int KlashCoreClient::testProxy(const QString &name, int timeoutMs) const
{
    const QJsonObject r = call(QStringLiteral("proxies.test"),
                               {{QStringLiteral("name"), name}, {QStringLiteral("timeout"), timeoutMs}})
                              .toObject();
    return r.value(QStringLiteral("delay")).toInt();
}

QHash<QString, int> KlashCoreClient::testGroup(const QString &group, int timeoutMs, QString *error) const
{
    QHash<QString, int> delays;
    const QJsonObject r = call(QStringLiteral("proxies.testGroup"),
                               {{QStringLiteral("group"), group}, {QStringLiteral("timeout"), timeoutMs}}, error)
                              .toObject();
    const QJsonObject map = r.value(QStringLiteral("delays")).toObject();
    for (auto it = map.begin(); it != map.end(); ++it) {
        delays.insert(it.key(), it.value().toInt());
    }
    return delays;
}

// ---- observability ----

QVector<KlashRule> KlashCoreClient::rules() const
{
    QVector<KlashRule> list;
    const QJsonArray array = call(QStringLiteral("rules.list")).toArray();
    list.reserve(array.size());
    for (const QJsonValue &v : array) {
        const QJsonObject o = v.toObject();
        list.append(KlashRule{o.value(QStringLiteral("type")).toString(),
                              o.value(QStringLiteral("payload")).toString(),
                              o.value(QStringLiteral("proxy")).toString()});
    }
    return list;
}

QVector<KlashConnection> KlashCoreClient::connections() const
{
    QVector<KlashConnection> list;
    const QJsonArray array = call(QStringLiteral("connections.list")).toArray();
    list.reserve(array.size());
    for (const QJsonValue &v : array) {
        const QJsonObject o = v.toObject();
        KlashConnection c;
        c.id = o.value(QStringLiteral("id")).toString();
        c.host = o.value(QStringLiteral("host")).toString();
        c.network = o.value(QStringLiteral("network")).toString();
        c.type = o.value(QStringLiteral("type")).toString();
        c.chains = o.value(QStringLiteral("chains")).toString();
        c.rule = o.value(QStringLiteral("rule")).toString();
        c.process = o.value(QStringLiteral("process")).toString();
        c.upload = o.value(QStringLiteral("upload")).toInteger();
        c.download = o.value(QStringLiteral("download")).toInteger();
        c.start = o.value(QStringLiteral("start")).toInteger();
        list.append(c);
    }
    return list;
}

QString KlashCoreClient::closeConnection(const QString &id) const
{
    QString error;
    call(QStringLiteral("connections.close"), {{QStringLiteral("id"), id}}, &error);
    return error;
}

void KlashCoreClient::closeAllConnections() const
{
    call(QStringLiteral("connections.closeAll"));
}

KlashTraffic KlashCoreClient::traffic() const
{
    const QJsonObject o = call(QStringLiteral("traffic.get")).toObject();
    KlashTraffic t;
    t.up = o.value(QStringLiteral("up")).toInteger();
    t.down = o.value(QStringLiteral("down")).toInteger();
    t.totalUp = o.value(QStringLiteral("totalUp")).toInteger();
    t.totalDown = o.value(QStringLiteral("totalDown")).toInteger();
    return t;
}

QVector<KlashLogEntry> KlashCoreClient::pollLogs(quint64 since, quint64 *last) const
{
    QVector<KlashLogEntry> entries;
    // JSON numbers are doubles; seq stays far below 2^53
    const QJsonObject r = call(QStringLiteral("logs.poll"), {{QStringLiteral("since"), static_cast<qint64>(since)}})
                              .toObject();
    if (last) {
        *last = r.isEmpty() ? since : static_cast<quint64>(r.value(QStringLiteral("last")).toInteger());
    }
    const QJsonArray array = r.value(QStringLiteral("entries")).toArray();
    entries.reserve(array.size());
    for (const QJsonValue &v : array) {
        const QJsonObject o = v.toObject();
        KlashLogEntry e;
        e.seq = static_cast<quint64>(o.value(QStringLiteral("seq")).toInteger());
        e.level = o.value(QStringLiteral("level")).toInt();
        e.time = o.value(QStringLiteral("time")).toInteger();
        e.message = o.value(QStringLiteral("message")).toString();
        entries.append(e);
    }
    return entries;
}

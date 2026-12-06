/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QByteArray>
#include <QHash>
#include <QJsonObject>
#include <QJsonValue>
#include <QMutex>
#include <QString>
#include <QStringList>
#include <QVector>

#include <memory>

// Typed C++ access to the embedded mihomo core.
//
// The core exposes a single C function, klashCall(json) -> json (see
// clash/api.go). KlashCoreClient turns that into typed calls and plain
// value structs, and is the only place in the app that knows the request
// format. Nothing else includes clash.h.
//
// The raw JSON exchange goes through a KlashCoreTransport so the core does
// not have to live in this process: the default transport calls the
// linked archive directly, the iOS app swaps in one that relays requests
// to the Network Extension, and tests can install a fake.
//
// All methods are thread-safe and blocking; long ones (start, delay tests)
// belong on a worker thread.

struct KlashProxy {
    QString name;
    QString type;
    bool isGroup = false;
    QString now;           // current selection, groups only
    QStringList members;   // groups only, in config order
    int delay = 0;         // ms; 0 never tested; -1 last test failed
    bool alive = false;
    bool udp = false;

    bool operator==(const KlashProxy &o) const
    {
        return name == o.name && type == o.type && isGroup == o.isGroup && now == o.now
            && members == o.members && delay == o.delay && alive == o.alive && udp == o.udp;
    }
    bool operator!=(const KlashProxy &o) const { return !(*this == o); }
};

struct KlashRule {
    QString type;
    QString payload;
    QString proxy;
};

struct KlashConnection {
    QString id;
    QString host;
    QString network;
    QString type;
    QString chains;
    QString rule;
    QString process;
    qint64 upload = 0;
    qint64 download = 0;
    qint64 start = 0; // ms since epoch

    bool operator==(const KlashConnection &o) const
    {
        return id == o.id && host == o.host && network == o.network && type == o.type
            && chains == o.chains && rule == o.rule && process == o.process
            && upload == o.upload && download == o.download && start == o.start;
    }
    bool operator!=(const KlashConnection &o) const { return !(*this == o); }
};

struct KlashGeneral {
    int mode = -1; // Global=0 Rule=1 Direct=2
    int mixedPort = 0;
    int httpPort = 0;
    int socksPort = 0;
    int redirPort = 0;
    int tproxyPort = 0;
    bool ipv6 = false;
    bool allowLan = false;
    QString bindAddress;
    int logLevel = -1; // Debug=0 Info=1 Warning=2 Error=3 Silent=4
};

struct KlashTraffic {
    qint64 up = 0;
    qint64 down = 0;
    qint64 totalUp = 0;
    qint64 totalDown = 0;
};

struct KlashLogEntry {
    quint64 seq = 0;
    int level = 1;
    qint64 time = 0; // ms since epoch, when the core logged it
    QString message;
};

struct KlashStartResult {
    QString error; // empty on success
    int requestedMixedPort = 0;
    int mixedPort = 0;
};

class KlashCoreTransport
{
public:
    virtual ~KlashCoreTransport() = default;
    // Sends one JSON request and returns the JSON response
    virtual QByteArray call(const QByteArray &request) = 0;
};

// In-process transport: the mihomo archive linked into this binary
class KlashCgoTransport : public KlashCoreTransport
{
public:
    QByteArray call(const QByteArray &request) override;
};

class KlashCoreClient
{
public:
    static KlashCoreClient *instance();

    // Replace the transport (iOS extension relay, tests). Calls already in
    // flight finish on the previous one.
    void setTransport(std::shared_ptr<KlashCoreTransport> transport);

    // Generic call; returns the "result" member, or sets *error
    QJsonValue call(const QString &method, const QJsonObject &params = {}, QString *error = nullptr) const;

    // Lifecycle
    QString init(const QString &homeDir, QString *configPath = nullptr) const;
    QString version() const;
    KlashStartResult start(const QString &configFile, bool checkPort, int tunFd = 0) const;
    // Returns the error; a failed stop leaves the core running
    QString stop() const;
    QString reload(const QString &configFile) const;

    // Resolvers used for "system" DNS (Android; a no-op elsewhere)
    void setSystemDns(const QStringList &servers) const;

    // Config
    QString verify(const QByteArray &content) const;
    KlashGeneral general() const;
    // Applies the given fields (see config.patch in api.go)
    KlashGeneral patch(const QJsonObject &fields, QString *error = nullptr) const;

    // Proxies
    QVector<KlashProxy> proxies() const;
    QString selectProxy(const QString &group, const QString &name) const;
    // Delay in ms, -1 when the node failed
    int testProxy(const QString &name, int timeoutMs = 5000) const;
    QHash<QString, int> testGroup(const QString &group, int timeoutMs = 5000, QString *error = nullptr) const;

    // Observability
    QVector<KlashRule> rules() const;
    QVector<KlashConnection> connections() const;
    QString closeConnection(const QString &id) const;
    void closeAllConnections() const;
    KlashTraffic traffic() const;
    // Entries with seq > since; *last receives the seq to pass next time
    QVector<KlashLogEntry> pollLogs(quint64 since, quint64 *last) const;

private:
    KlashCoreClient();

    std::shared_ptr<KlashCoreTransport> transport() const;

    mutable QMutex m_mutex;
    std::shared_ptr<KlashCoreTransport> m_transport;
};

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashCore.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QtConcurrent/QtConcurrentRun>

#include <cstdlib>

#include "clash.h"
#include "SystemProxyHelper.h"
#include "MacOSDesktopProxyHelper.h"
#include "UnixDesktopProxyHelper.h"

namespace
{

// Minimal config written on first run so the core has something to load;
// users import their real profiles from the Profiles page later (M5).
const char *DEFAULT_CONFIG = R"(mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
profile:
  store-selected: true
rules:
  - MATCH,DIRECT
)";

bool ensureConfigExists(const QString &path)
{
    if (QFile::exists(path)) {
        return true;
    }

    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text)) {
        return false;
    }
    file.write(DEFAULT_CONFIG);
    return true;
}

// The cgo header emits GoUint64* on some platforms and uint64_t* on
// others; uint64_t aliases to the same type on every one of them
uint64_t *upArg(qint64 *v)
{
    return reinterpret_cast<uint64_t *>(v);
}

} // namespace

KlashCore::KlashCore(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_startCoreAtLaunch = settings.value(QStringLiteral("gui/startCoreAtLaunch"), true).toBool();
    m_systemProxyFollowsCore = settings.value(QStringLiteral("gui/systemProxyFollowsCore"), false).toBool();

#if defined(Q_OS_MAC) && !defined(Q_OS_IOS)
    m_systemProxyHelper = new MacOSDesktopProxyHelper();
#elif defined(Q_OS_UNIX) && !defined(Q_OS_ANDROID) && !defined(Q_OS_IOS)
    m_systemProxyHelper = new UnixDesktopProxyHelper();
#endif
// Android / iOS: no system-wide proxy API, the helper stays null

    if (m_systemProxyHelper) {
        // A previous session set the OS proxy and never cleared it (crash,
        // kill, power loss): it still points at a port nobody listens on,
        // which breaks every proxied app. Clear it before anything else.
        if (settings.value(QStringLiteral("gui/systemProxyDirty"), false).toBool()) {
            qWarning() << "[Klash] Clearing a system proxy left over by a previous session";
            m_systemProxyHelper->stopSystemProxy();
            setSystemProxyDirty(false);
        }

        // Never leave the OS proxy pointing at a core that is going away
        if (auto *app = QCoreApplication::instance()) {
            connect(app, &QCoreApplication::aboutToQuit, this, [this]() {
                if (m_systemProxyActive) {
                    clearSystemProxy();
                }
            });
        }
    }

    char *version = getClashVersion();
    m_coreVersion = QString::fromUtf8(version);
    free(version);

    char *configPath = getClashConfigPath();
    m_configPath = QString::fromUtf8(configPath);
    free(configPath);

    connect(&m_trafficTimer, &QTimer::timeout, this, &KlashCore::updateTraffic);

    // System proxy follows the core lifecycle when enabled
    connect(this, &KlashCore::coreStarted, this, [this]() { applySystemProxyForState(); });
    connect(this, &KlashCore::coreStopped, this, [this]() { applySystemProxyForState(); });
}

KlashCore *KlashCore::instance()
{
    static KlashCore core;
    return &core;
}

bool KlashCore::coreRunning() const
{
    return m_coreRunning;
}

bool KlashCore::coreStarting() const
{
    return m_coreStarting;
}

QString KlashCore::coreVersion() const
{
    return m_coreVersion;
}

QString KlashCore::configPath() const
{
    return m_configPath;
}

int KlashCore::mode() const
{
    return m_mode;
}

int KlashCore::mixedPort() const
{
    return m_mixedPort;
}

int KlashCore::httpPort() const
{
    uint16_t port = 0;
    getConfigHTTPPort(&port);
    return static_cast<int>(port);
}

int KlashCore::socksPort() const
{
    uint16_t port = 0;
    getConfigSocksPort(&port);
    return static_cast<int>(port);
}

int KlashCore::redirPort() const
{
    uint16_t port = 0;
    getConfigRedirPort(&port);
    return static_cast<int>(port);
}

int KlashCore::tproxyPort() const
{
    uint16_t port = 0;
    getConfigTProxyPort(&port);
    return static_cast<int>(port);
}

bool KlashCore::ipv6() const
{
    int32_t enabled = 0;
    getConfigEnableIPv6(&enabled);
    return enabled != 0;
}

bool KlashCore::allowLan() const
{
    int32_t allowed = 0;
    getConfigAllowLan(&allowed);
    return allowed != 0;
}

QString KlashCore::boundAddress() const
{
    char *value = getConfigBoundAddress();
    const QString address = QString::fromUtf8(value);
    free(value);
    return address;
}

int KlashCore::logLevel() const
{
    int32_t level = -1;
    getConfigLogLevel(&level);
    return static_cast<int>(level);
}

bool KlashCore::startCoreAtLaunch() const
{
    return m_startCoreAtLaunch;
}

void KlashCore::setStartCoreAtLaunch(bool enabled)
{
    if (m_startCoreAtLaunch == enabled) {
        return;
    }
    m_startCoreAtLaunch = enabled;
    QSettings settings;
    settings.setValue(QStringLiteral("gui/startCoreAtLaunch"), enabled);
    Q_EMIT startCoreAtLaunchChanged();
}

QString KlashCore::externalController() const
{
    return m_externalController;
}

QString KlashCore::secret() const
{
    return m_secret;
}

qint64 KlashCore::realtimeUp() const
{
    return m_realtimeUp;
}

qint64 KlashCore::realtimeDown() const
{
    return m_realtimeDown;
}

qint64 KlashCore::totalUp() const
{
    return m_totalUp;
}

qint64 KlashCore::totalDown() const
{
    return m_totalDown;
}

QString KlashCore::lastError() const
{
    return m_lastError;
}

void KlashCore::setCoreRunning(bool running)
{
    if (m_coreRunning == running) {
        return;
    }
    m_coreRunning = running;
    Q_EMIT coreRunningChanged();
}

void KlashCore::setCoreStarting(bool starting)
{
    if (m_coreStarting == starting) {
        return;
    }
    m_coreStarting = starting;
    Q_EMIT coreStartingChanged();
}

void KlashCore::setLastError(const QString &error)
{
    if (m_lastError == error) {
        return;
    }
    m_lastError = error;
    Q_EMIT lastErrorChanged();
}

void KlashCore::readModeFromCore()
{
    int32_t mode = -1;
    getConfigTunnelMode(&mode);
    if (mode >= 0 && m_mode != static_cast<int>(mode)) {
        m_mode = static_cast<int>(mode);
        Q_EMIT modeChanged();
    }
}

void KlashCore::readPortsFromCore()
{
    uint16_t mixed = 0;
    getConfigMixedPort(&mixed);
    if (m_mixedPort != static_cast<int>(mixed)) {
        m_mixedPort = static_cast<int>(mixed);
        Q_EMIT portsChanged();
    }
}

void KlashCore::updateTraffic()
{
    qint64 up = 0;
    qint64 down = 0;
    getRealtimeTrafficStatistic(upArg(&up), upArg(&down));
    if (m_realtimeUp != up || m_realtimeDown != down) {
        m_realtimeUp = up;
        m_realtimeDown = down;
        Q_EMIT realtimeTrafficChanged();
    }

    qint64 totalU = 0;
    qint64 totalD = 0;
    getTotalTrafficStatistic(upArg(&totalU), upArg(&totalD));
    if (m_totalUp != totalU || m_totalDown != totalD) {
        m_totalUp = totalU;
        m_totalDown = totalD;
        Q_EMIT totalTrafficChanged();
    }
}

void KlashCore::setConfigOverride(const QString &path)
{
    m_configOverride = path;
}

void KlashCore::startCore()
{
    if (m_coreRunning || m_coreStarting) {
        return;
    }

    setCoreStarting(true);
    setLastError({});

    // Snapshot the config choice on the GUI thread; the worker must not
    // read members the GUI thread can change meanwhile
    const bool useDefaultConfig = m_configOverride.isEmpty();
    const QString configFile = useDefaultConfig ? m_configPath : m_configOverride;

    (void)QtConcurrent::run([this, useDefaultConfig, configFile]() {
        // initClashCore() must have been called first (done in main()).
        if (useDefaultConfig) {
            ensureConfigExists(configFile);
        }
        setClashConfigFile(configFile.toUtf8().data());

        // checkConfig = true lets the core pick free ports when the
        // configured ones are busy; allowLan = false
        char *resultString = run(true, false);
        const QString result = QString::fromUtf8(resultString);
        free(resultString);
        qDebug() << "[Klash] worker: run() result:" << result.left(60);

        bool ok = false;
        QString controller;
        QString secret;
        int requestedMixedPort = 0;
        int actualMixedPort = 0;
        const QJsonDocument doc = QJsonDocument::fromJson(result.toUtf8());
        if (doc.isObject()) {
            const QJsonObject obj = doc.object();
            if (obj.contains(QStringLiteral("externalController"))) {
                controller = obj.value(QStringLiteral("externalController")).toString();
                secret = obj.value(QStringLiteral("secret")).toString();
                requestedMixedPort = obj.value(QStringLiteral("requestedMixedPort")).toInt();
                actualMixedPort = obj.value(QStringLiteral("mixedPort")).toInt();
                ok = true;
            }
        }

        QMetaObject::invokeMethod(
            this,
            [this, ok, controller, secret, result, requestedMixedPort, actualMixedPort]() {
                setCoreStarting(false);
                if (!ok) {
                    setLastError(result);
                    Q_EMIT coreStartFailed(result);
                    return;
                }

                m_externalController = controller;
                m_secret = secret;
                Q_EMIT externalControllerChanged();
                qDebug() << "[Klash] Core started, controller:" << controller;

                forceUpdateGeneralConfig();
                readModeFromCore();
                readPortsFromCore();

                setCoreRunning(true);
                m_trafficTimer.start(1000);
                Q_EMIT coreStarted();

                if (requestedMixedPort > 0 && actualMixedPort > 0
                    && requestedMixedPort != actualMixedPort) {
                    qWarning() << "[Klash] Mixed port" << requestedMixedPort
                               << "is busy, core bound" << actualMixedPort;
                    Q_EMIT mixedPortFallback(requestedMixedPort, actualMixedPort);
                }
            },
            Qt::QueuedConnection);
    });
}

void KlashCore::stopCore()
{
    if (!m_coreRunning) {
        return;
    }

    setCoreStarting(true);

    (void)QtConcurrent::run([this]() {
        stopClashCore();

        QMetaObject::invokeMethod(
            this,
            [this]() {
                setCoreStarting(false);
                setCoreRunning(false);
                m_trafficTimer.stop();

                m_realtimeUp = 0;
                m_realtimeDown = 0;
                Q_EMIT realtimeTrafficChanged();

                Q_EMIT coreStopped();
            },
            Qt::QueuedConnection);
    });
}

bool KlashCore::setMode(int mode)
{
    int32_t coreMode = static_cast<int32_t>(mode);
    const bool changed = setConfigTunnelMode(&coreMode);
    if (m_mode != static_cast<int>(coreMode)) {
        m_mode = static_cast<int>(coreMode);
        Q_EMIT modeChanged();
    }
    return changed;
}

void KlashCore::setMixedPort(int port)
{
    uint16_t value = static_cast<uint16_t>(port);
    setConfigMixedPort(&value);
    // Read back what the core actually bound
    readPortsFromCore();
    // The OS proxy must follow the new port
    if (m_systemProxyActive) {
        applySystemProxy();
    }
}

void KlashCore::setHttpPort(int port)
{
    uint16_t value = static_cast<uint16_t>(port);
    setConfigHTTPPort(&value);
    Q_EMIT portsChanged();
}

void KlashCore::setSocksPort(int port)
{
    uint16_t value = static_cast<uint16_t>(port);
    setConfigSocksPort(&value);
    Q_EMIT portsChanged();
}

void KlashCore::setRedirPort(int port)
{
    uint16_t value = static_cast<uint16_t>(port);
    setConfigRedirPort(&value);
    Q_EMIT portsChanged();
}

void KlashCore::setTproxyPort(int port)
{
    uint16_t value = static_cast<uint16_t>(port);
    setConfigTProxyPort(&value);
    Q_EMIT portsChanged();
}

void KlashCore::setIpv6(bool enabled)
{
    int32_t value = enabled ? 1 : 0;
    setConfigEnableIPv6(&value);
    Q_EMIT coreSettingsChanged();
}

void KlashCore::setAllowLan(bool allowed)
{
    int32_t value = allowed ? 1 : 0;
    setConfigAllowLan(&value);
    Q_EMIT coreSettingsChanged();
}

void KlashCore::setBoundAddress(const QString &address)
{
    QByteArray bytes = address.toUtf8();
    setConfigBoundAddress(bytes.data());
    Q_EMIT coreSettingsChanged();
}

void KlashCore::setLogLevel(int level)
{
    int32_t value = static_cast<int32_t>(level);
    setConfigLogLevel(&value);
    Q_EMIT coreSettingsChanged();
}

bool KlashCore::systemProxyFollowsCore() const
{
    return m_systemProxyFollowsCore;
}

bool KlashCore::systemProxyActive() const
{
    return m_systemProxyActive;
}

void KlashCore::setSystemProxyFollowsCore(bool follows)
{
    if (m_systemProxyFollowsCore == follows) {
        return;
    }
    m_systemProxyFollowsCore = follows;

    QSettings settings;
    settings.setValue(QStringLiteral("gui/systemProxyFollowsCore"), follows);

    if (m_systemProxyHelper) {
        // Follow the current core state right away
        applySystemProxyForState();
    }

    Q_EMIT systemProxyFollowsCoreChanged();
}

bool KlashCore::applySystemProxy()
{
    if (!m_systemProxyHelper) {
        return false;
    }
    const int port = m_mixedPort > 0 ? m_mixedPort : 7890;
    const bool ok = m_systemProxyHelper->startSystemProxy(port);
    // Mark it even on partial failure: some services may have been set
    setSystemProxyDirty(true);
    if (m_systemProxyActive != ok) {
        m_systemProxyActive = ok;
        Q_EMIT systemProxyActiveChanged();
    }
    return ok;
}

bool KlashCore::clearSystemProxy()
{
    if (!m_systemProxyHelper) {
        return false;
    }
    const bool ok = m_systemProxyHelper->stopSystemProxy();
    if (ok) {
        setSystemProxyDirty(false);
    }
    if (m_systemProxyActive) {
        m_systemProxyActive = false;
        Q_EMIT systemProxyActiveChanged();
    }
    return ok;
}

void KlashCore::setSystemProxyDirty(bool dirty)
{
    QSettings settings;
    settings.setValue(QStringLiteral("gui/systemProxyDirty"), dirty);
    // Survive a crash right after this call
    settings.sync();
}

void KlashCore::applySystemProxyForState()
{
    if (!m_systemProxyHelper) {
        return;
    }
    if (m_coreRunning && m_systemProxyFollowsCore) {
        applySystemProxy();
    } else if (m_systemProxyActive) {
        clearSystemProxy();
    }
}

QString KlashCore::getConfigsJson() const
{
    char *json = clashGetConfigs();
    const QString configs = QString::fromUtf8(json);
    free(json);
    return configs;
}

bool KlashCore::selectProxy(const QString &group, const QString &name)
{
    QByteArray groupName = group.toUtf8();
    QByteArray nodeName = name.toUtf8();
    char *result = ::selectProxy(groupName.data(), nodeName.data());
    const QString resultText = QString::fromUtf8(result);
    free(result);

    if (resultText != QStringLiteral("success")) {
        setLastError(resultText);
        return false;
    }

    Q_EMIT proxiesChanged();
    return true;
}

void KlashCore::testProxy(const QString &name)
{
    (void)QtConcurrent::run([this, name]() {
        QByteArray nodeName = name.toUtf8();
        char url[] = "";
        urlTestDelay(nodeName.data(), url, 5000);

        QMetaObject::invokeMethod(
            this,
            [this, name]() { Q_EMIT proxyTested(name); },
            Qt::QueuedConnection);
    });
}

void KlashCore::testGroup(const QString &group)
{
    (void)QtConcurrent::run([this, group]() {
        QByteArray groupName = group.toUtf8();
        char url[] = "";
        char *result = ::urlTestGroup(groupName.data(), url, 5000);
        const QString resultText = QString::fromUtf8(result);
        free(result);

        QMetaObject::invokeMethod(
            this,
            [this, group, resultText]() {
                if (!resultText.startsWith(QStringLiteral("{"))) {
                    setLastError(resultText);
                }
                Q_EMIT groupTested(group);
            },
            Qt::QueuedConnection);
    });
}

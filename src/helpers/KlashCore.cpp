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
#include <QJsonObject>
#include <QMetaObject>
#include <QtConcurrent/QtConcurrentRun>

#include "SystemProxyHelper.h"
#if defined(Q_OS_MACOS)
#include "MacOSDesktopProxyHelper.h"
#elif defined(Q_OS_UNIX) && !defined(Q_OS_ANDROID) && !defined(Q_OS_IOS)
#include "UnixDesktopProxyHelper.h"
#endif

namespace
{

// Minimal config written on first run so the core has something to load;
// users import their real profiles from the Profiles page.
const char *DEFAULT_CONFIG = R"(mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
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

KlashCoreClient *client()
{
    return KlashCoreClient::instance();
}

} // namespace

KlashCore::KlashCore(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_startCoreAtLaunch = settings.value(QStringLiteral("gui/startCoreAtLaunch"), true).toBool();
    m_systemProxyFollowsCore = settings.value(QStringLiteral("gui/systemProxyFollowsCore"), false).toBool();
    m_preferredMode = settings.value(QStringLiteral("core/mode"), -1).toInt();
    m_preferredLogLevel = settings.value(QStringLiteral("core/logLevel"), -1).toInt();
    m_pendingSettings = settings.value(QStringLiteral("core/patch")).toMap();

#if defined(Q_OS_MACOS)
    m_systemProxyHelper = new MacOSDesktopProxyHelper();
#elif defined(Q_OS_UNIX) && !defined(Q_OS_ANDROID) && !defined(Q_OS_IOS)
    m_systemProxyHelper = new UnixDesktopProxyHelper();
#endif
    // Android / iOS: no system-wide proxy API, the helper stays null; the
    // VPN (TUN) path covers system traffic there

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

void KlashCore::initialize(const QString &homeDir)
{
    QDir().mkpath(homeDir);
    const QString error = client()->init(homeDir, &m_configPath);
    if (!error.isEmpty()) {
        qWarning() << "[Klash] core init failed:" << error;
    }
    m_coreVersion = client()->version();
    // The default config has to exist on disk before anything starts the
    // core, possibly from another process (iOS Network Extension)
    ensureConfigExists(m_configPath);
}

bool KlashCore::coreRunning() const
{
    return m_coreRunning;
}

bool KlashCore::coreStarting() const
{
    return m_coreStarting;
}

bool KlashCore::tunActive() const
{
    return m_tunActive;
}

QString KlashCore::coreVersion() const
{
    return m_coreVersion;
}

QString KlashCore::configPath() const
{
    return m_configPath;
}

QString KlashCore::resetDefaultConfig()
{
    QFile::remove(m_configPath);
    ensureConfigExists(m_configPath);
    return m_configPath;
}

bool KlashCore::coreBusy() const
{
    return m_coreStarting || m_reloadsInFlight > 0;
}

void KlashCore::beginReload()
{
    ++m_reloadsInFlight;
}

void KlashCore::endReload()
{
    if (m_reloadsInFlight > 0) {
        --m_reloadsInFlight;
    }
}

int KlashCore::mode() const
{
    // While stopped, show the mode the next start will use; while busy,
    // the one the next patch will apply
    if ((!m_coreRunning || coreBusy()) && m_preferredMode >= 0) {
        return m_preferredMode;
    }
    // Never ran and nothing picked: mihomo's default, Rule
    return m_general.mode >= 0 ? m_general.mode : 1;
}

int KlashCore::mixedPort() const
{
    // A setting the user picked (possibly while the core was stopped)
    // stands until the core has applied it
    const QVariant pending = m_pendingSettings.value(QStringLiteral("mixedPort"));
    if (pending.isValid()) {
        return pending.toInt();
    }
    return m_general.mixedPort;
}

int KlashCore::httpPort() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("httpPort"));
    if (pending.isValid()) {
        return pending.toInt();
    }
    return m_general.httpPort;
}

int KlashCore::socksPort() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("socksPort"));
    if (pending.isValid()) {
        return pending.toInt();
    }
    return m_general.socksPort;
}

int KlashCore::redirPort() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("redirPort"));
    if (pending.isValid()) {
        return pending.toInt();
    }
    return m_general.redirPort;
}

int KlashCore::tproxyPort() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("tproxyPort"));
    if (pending.isValid()) {
        return pending.toInt();
    }
    return m_general.tproxyPort;
}

bool KlashCore::ipv6() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("ipv6"));
    if (pending.isValid()) {
        return pending.toBool();
    }
    return m_general.ipv6;
}

bool KlashCore::allowLan() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("allowLan"));
    if (pending.isValid()) {
        return pending.toBool();
    }
    return m_general.allowLan;
}

QString KlashCore::boundAddress() const
{
    const QVariant pending = m_pendingSettings.value(QStringLiteral("bindAddress"));
    if (pending.isValid()) {
        return pending.toString();
    }
    return m_general.bindAddress;
}

int KlashCore::logLevel() const
{
    if (m_coreRunning && !coreBusy() && m_general.logLevel >= 0) {
        return m_general.logLevel;
    }
    // Stopped: what the next start will use - the user's choice, else
    // the last level the core ran with, else mihomo's default (Info)
    if (m_preferredLogLevel >= 0) {
        return m_preferredLogLevel;
    }
    return m_general.logLevel >= 0 ? m_general.logLevel : 1;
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

qint64 KlashCore::realtimeUp() const
{
    return m_traffic.up;
}

qint64 KlashCore::realtimeDown() const
{
    return m_traffic.down;
}

qint64 KlashCore::totalUp() const
{
    return m_traffic.totalUp;
}

qint64 KlashCore::totalDown() const
{
    return m_traffic.totalDown;
}

QString KlashCore::lastError() const
{
    return m_lastError;
}

QString KlashCore::startError() const
{
    return m_startError;
}

void KlashCore::setStartError(const QString &error)
{
    if (m_startError == error) {
        return;
    }
    m_startError = error;
    Q_EMIT startErrorChanged();
}

void KlashCore::setCoreRunning(bool running)
{
    if (m_coreRunning == running) {
        return;
    }
    m_coreRunning = running;
    Q_EMIT coreRunningChanged();
    // mode() and logLevel() read the preference while stopped
    Q_EMIT modeChanged();
    Q_EMIT coreSettingsChanged();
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

void KlashCore::setGeneral(const KlashGeneral &general)
{
    const KlashGeneral old = m_general;
    m_general = general;

    if (old.mode != general.mode) {
        Q_EMIT modeChanged();
    }
    if (old.mixedPort != general.mixedPort || old.httpPort != general.httpPort
        || old.socksPort != general.socksPort || old.redirPort != general.redirPort
        || old.tproxyPort != general.tproxyPort) {
        Q_EMIT portsChanged();
    }
    if (old.ipv6 != general.ipv6 || old.allowLan != general.allowLan
        || old.bindAddress != general.bindAddress || old.logLevel != general.logLevel) {
        Q_EMIT coreSettingsChanged();
    }
}

void KlashCore::patch(const QJsonObject &fields)
{
    if (coreBusy()) {
        // The preferences behind these fields are recorded; the start or
        // reload completion applies them (applyPreferences)
        return;
    }
    QString error;
    const KlashGeneral general = client()->patch(fields, &error);
    if (!error.isEmpty()) {
        setLastError(error);
        // Re-emit so bound controls snap back to the real value
        Q_EMIT portsChanged();
        Q_EMIT coreSettingsChanged();
        Q_EMIT modeChanged();
        return;
    }
    setGeneral(general);
}

void KlashCore::updateTraffic()
{
    const KlashTraffic t = client()->traffic();
    const bool realtime = t.up != m_traffic.up || t.down != m_traffic.down;
    const bool total = t.totalUp != m_traffic.totalUp || t.totalDown != m_traffic.totalDown;
    m_traffic = t;
    if (realtime) {
        Q_EMIT realtimeTrafficChanged();
    }
    if (total) {
        Q_EMIT totalTrafficChanged();
    }
}

void KlashCore::setConfigOverride(const QString &path)
{
    m_configOverride = path;
}

QString KlashCore::configOverride() const
{
    return m_configOverride;
}

void KlashCore::startCore()
{
    start(0);
}

void KlashCore::startCoreWithTun(int tunFd)
{
    start(tunFd);
}

void KlashCore::start(int tunFd)
{
    if (m_coreRunning || m_coreStarting) {
        return;
    }

    setCoreStarting(true);
    m_startInFlight = true;
    setLastError({});
    setStartError({});

    // Snapshot the config choice on the GUI thread; the worker must not
    // read members the GUI thread can change meanwhile
    const bool useDefaultConfig = m_configOverride.isEmpty();
    const QString configFile = useDefaultConfig ? m_configPath : m_configOverride;

    (void)QtConcurrent::run([this, useDefaultConfig, configFile, tunFd]() {
        if (useDefaultConfig) {
            ensureConfigExists(configFile);
        }
        // Let the core pick a nearby port when the configured one is busy
        const KlashStartResult result = client()->start(configFile, true, tunFd);
        const KlashGeneral general = result.error.isEmpty() ? client()->general() : KlashGeneral{};
        const QVector<KlashProxy> proxies = result.error.isEmpty() ? client()->proxies() : QVector<KlashProxy>{};

        QMetaObject::invokeMethod(
            this,
            [this, result, general, proxies, tunFd]() {
                m_startInFlight = false;
                setCoreStarting(false);
                if (!result.error.isEmpty()) {
                    // A stop requested while starting is moot: nothing came up
                    m_stopAfterStart = false;
                    setLastError(result.error);
                    setStartError(result.error);
                    Q_EMIT coreStartFailed(result.error);
                    return;
                }

                setGeneral(general);
                setProxies(proxies);
                m_tunActive = tunFd > 0;
                setCoreRunning(true);

                if (m_stopAfterStart) {
                    // A stop was requested while the core was starting: it
                    // is up now, so take it down again instead of leaving
                    // the caller (and the interface it holds) hanging
                    m_stopAfterStart = false;
                    Q_EMIT coreStarted();
                    stopCore();
                    return;
                }

                applyPreferences();
                m_trafficTimer.start(1000);
                Q_EMIT coreStarted();

                if (result.requestedMixedPort > 0 && result.mixedPort > 0
                    && result.requestedMixedPort != result.mixedPort) {
                    qWarning() << "[Klash] Mixed port" << result.requestedMixedPort
                               << "is busy, core bound" << result.mixedPort;
                    Q_EMIT mixedPortFallback(result.requestedMixedPort, result.mixedPort);
                }
            },
            Qt::QueuedConnection);
    });
}

void KlashCore::stopCore()
{
    if (m_startInFlight) {
        // The start owns the core right now: remember the request instead
        // of silently returning, and the start completion stops the core
        // as soon as it reports back
        m_stopAfterStart = true;
        return;
    }
    if (!m_coreRunning) {
        return;
    }

    setCoreStarting(true);

    (void)QtConcurrent::run([this]() {
        const QString error = client()->stop();

        QMetaObject::invokeMethod(
            this,
            [this, error]() {
                setCoreStarting(false);
                if (!error.isEmpty()) {
                    // A failed stop leaves the core running: keep the state
                    // that says so instead of reporting a stop that never
                    // happened
                    setLastError(error);
                    Q_EMIT coreStopFailed(error);
                    return;
                }

                m_tunActive = false;
                setCoreRunning(false);
                m_trafficTimer.stop();

                m_traffic.up = 0;
                m_traffic.down = 0;
                Q_EMIT realtimeTrafficChanged();
                setProxies({});

                // A deliberate stop is not a failure: neither a start error
                // nor anything else the core reported stays on show
                setLastError({});
                setStartError({});

                Q_EMIT coreStopped();
            },
            Qt::QueuedConnection);
    });
}

void KlashCore::attachRunningCore(bool tun)
{
    setCoreStarting(false);
    setLastError({});
    setStartError({});
    setGeneral(client()->general());
    m_tunActive = tun;
    // refreshProxies only reads from a running core: mark it first
    setCoreRunning(true);
    applyPreferences();
    refreshProxies();
    m_trafficTimer.start(1000);
    Q_EMIT coreStarted();
}

void KlashCore::detachCore()
{
    if (!m_coreRunning && !m_coreStarting) {
        return;
    }
    setCoreStarting(false);
    m_tunActive = false;
    setCoreRunning(false);
    m_trafficTimer.stop();
    m_traffic.up = 0;
    m_traffic.down = 0;
    Q_EMIT realtimeTrafficChanged();
    setProxies({});
    setStartError({});
    Q_EMIT coreStopped();
}

// The reload itself blocks (a full config parse) and belongs on a worker;
// whoever reloaded the core through the client directly calls this on the
// GUI thread afterwards to bring the cached state back in step
void KlashCore::adoptReloadedConfig()
{
    if (coreBusy()) {
        // Another reload (or a stop) is already on its way and holds the
        // core: the last one to finish brings the state back in step
        return;
    }
    setGeneral(client()->general());
    applyPreferences();
    refreshProxies();
    Q_EMIT configReloaded();
}

bool KlashCore::setMode(int mode)
{
    if (mode < 0 || mode > 2) {
        return false;
    }
    m_preferredMode = mode;
    QSettings().setValue(QStringLiteral("core/mode"), mode);
    if (!m_coreRunning || coreBusy()) {
        // Applied when the core starts, or when the start, stop or reload
        // in flight is done
        Q_EMIT modeChanged();
        return true;
    }
    patch({{QStringLiteral("mode"), mode}});
    return m_general.mode == mode;
}

void KlashCore::applyPreferences()
{
    QJsonObject fields;
    if (m_preferredMode >= 0 && m_preferredMode != m_general.mode) {
        fields.insert(QStringLiteral("mode"), m_preferredMode);
    }
    if (m_preferredLogLevel >= 0 && m_preferredLogLevel != m_general.logLevel) {
        fields.insert(QStringLiteral("logLevel"), m_preferredLogLevel);
    }
    // The patchable settings, where they differ from what the profile
    // brought in
    const auto runningValue = [this](const QString &field) -> QJsonValue {
        if (field == QLatin1String("mixedPort")) return m_general.mixedPort;
        if (field == QLatin1String("httpPort")) return m_general.httpPort;
        if (field == QLatin1String("socksPort")) return m_general.socksPort;
        if (field == QLatin1String("redirPort")) return m_general.redirPort;
        if (field == QLatin1String("tproxyPort")) return m_general.tproxyPort;
        if (field == QLatin1String("ipv6")) return m_general.ipv6;
        if (field == QLatin1String("allowLan")) return m_general.allowLan;
        if (field == QLatin1String("bindAddress")) return m_general.bindAddress;
        return {};
    };
    for (auto it = m_pendingSettings.constBegin(); it != m_pendingSettings.constEnd(); ++it) {
        if (runningValue(it.key()) != QJsonValue::fromVariant(it.value())) {
            fields.insert(it.key(), QJsonValue::fromVariant(it.value()));
        }
    }
    if (!fields.isEmpty()) {
        patch(fields);
    }
}

void KlashCore::setPreference(const QString &field, const QVariant &value)
{
    m_pendingSettings.insert(field, value);
    QSettings settings;
    settings.setValue(QStringLiteral("core/patch"), m_pendingSettings);

    if (m_coreRunning && !coreBusy()) {
        patch({{field, QJsonValue::fromVariant(value)}});
        return;
    }
    // No core to patch: the getters read the pending value, and the
    // controls bound to them follow
    if (field.endsWith(QLatin1String("Port"))) {
        Q_EMIT portsChanged();
    } else {
        Q_EMIT coreSettingsChanged();
    }
}

void KlashCore::setMixedPort(int port)
{
    setPreference(QStringLiteral("mixedPort"), port);
    // The OS proxy must follow the new port
    if (m_systemProxyActive) {
        applySystemProxy();
    }
}

void KlashCore::setHttpPort(int port)
{
    setPreference(QStringLiteral("httpPort"), port);
}

void KlashCore::setSocksPort(int port)
{
    setPreference(QStringLiteral("socksPort"), port);
}

void KlashCore::setRedirPort(int port)
{
    setPreference(QStringLiteral("redirPort"), port);
}

void KlashCore::setTproxyPort(int port)
{
    setPreference(QStringLiteral("tproxyPort"), port);
}

void KlashCore::setIpv6(bool enabled)
{
    setPreference(QStringLiteral("ipv6"), enabled);
}

void KlashCore::setAllowLan(bool allowed)
{
    setPreference(QStringLiteral("allowLan"), allowed);
}

void KlashCore::setBoundAddress(const QString &address)
{
    setPreference(QStringLiteral("bindAddress"), address);
}

void KlashCore::setLogLevel(int level)
{
    if (level < 0 || level > 4) {
        return;
    }
    m_preferredLogLevel = level;
    QSettings().setValue(QStringLiteral("core/logLevel"), level);
    if (!m_coreRunning || coreBusy()) {
        Q_EMIT coreSettingsChanged();
        return;
    }
    patch({{QStringLiteral("logLevel"), level}});
}

// ---- system proxy ----

bool KlashCore::systemProxyFollowsCore() const
{
    return m_systemProxyFollowsCore;
}

bool KlashCore::systemProxyActive() const
{
    return m_systemProxyActive;
}

bool KlashCore::systemProxySupported() const
{
    return m_systemProxyHelper != nullptr;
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
    const int port = m_general.mixedPort > 0 ? m_general.mixedPort : 7890;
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

// ---- proxies ----

const QVector<KlashProxy> &KlashCore::proxies() const
{
    return m_proxies;
}

const KlashProxy *KlashCore::proxy(const QString &name) const
{
    const auto it = m_proxyIndex.constFind(name);
    return it == m_proxyIndex.constEnd() ? nullptr : &m_proxies.at(it.value());
}

void KlashCore::setProxies(const QVector<KlashProxy> &proxies)
{
    if (proxies == m_proxies) {
        return;
    }
    m_proxies = proxies;
    m_proxyIndex.clear();
    m_proxyIndex.reserve(m_proxies.size());
    for (int i = 0; i < m_proxies.size(); ++i) {
        m_proxyIndex.insert(m_proxies.at(i).name, i);
    }
    Q_EMIT proxiesChanged();
}

void KlashCore::refreshProxies()
{
    if (coreBusy()) {
        // The start, stop or reload completion brings its own snapshot
        return;
    }
    setProxies(m_coreRunning ? client()->proxies() : QVector<KlashProxy>{});
}

void KlashCore::refreshGeneral()
{
    if (m_coreRunning && !coreBusy()) {
        setGeneral(client()->general());
    }
}

bool KlashCore::selectProxy(const QString &group, const QString &name)
{
    if (coreBusy()) {
        // A selection cannot be recorded for later like a mode: the
        // reload in flight may not even have this group
        setLastError(tr("The core is busy loading a profile. Try again in a moment."));
        return false;
    }
    const QString error = client()->selectProxy(group, name);
    if (!error.isEmpty()) {
        setLastError(error);
        return false;
    }

    // Selecting can change other groups too (a group nested in another
    // follows its selection), so re-read the snapshot
    refreshProxies();
    return true;
}

void KlashCore::testProxy(const QString &name)
{
    (void)QtConcurrent::run([this, name]() {
        const int delay = client()->testProxy(name);

        QMetaObject::invokeMethod(
            this,
            [this, name, delay]() {
                // Patch the snapshot in place: re-reading every proxy for
                // each streamed result would scale with the profile size
                const auto it = m_proxyIndex.constFind(name);
                if (it != m_proxyIndex.constEnd()) {
                    KlashProxy &p = m_proxies[it.value()];
                    if (p.delay != delay || p.alive != (delay > 0)) {
                        // delay is -1 for a failed test (see KlashProxy)
                        p.delay = delay;
                        p.alive = delay > 0;
                        Q_EMIT proxiesChanged();
                    }
                }
                Q_EMIT proxyTested(name);
            },
            Qt::QueuedConnection);
    });
}

void KlashCore::testGroup(const QString &group)
{
    (void)QtConcurrent::run([this, group]() {
        QString error;
        client()->testGroup(group, 5000, &error);

        QMetaObject::invokeMethod(
            this,
            [this, group, error]() {
                if (!error.isEmpty()) {
                    setLastError(error);
                }
                refreshProxies();
                Q_EMIT groupTested(group);
            },
            Qt::QueuedConnection);
    });
}

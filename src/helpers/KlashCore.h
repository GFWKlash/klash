/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QHash>
#include <QObject>
#include <QSettings>
#include <QTimer>
#include <QVector>

#include "KlashCoreClient.h"

class SystemProxyHelper;

// GUI-facing state of the embedded core: lifecycle, general settings,
// traffic and the proxy snapshot the proxy models read from. All core
// access goes through KlashCoreClient; this class adds caching, signals
// and threading so QML property reads never reach the core.
class KlashCore : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool coreRunning READ coreRunning NOTIFY coreRunningChanged)
    Q_PROPERTY(bool coreStarting READ coreStarting NOTIFY coreStartingChanged)
    Q_PROPERTY(QString coreVersion READ coreVersion CONSTANT)
    Q_PROPERTY(QString configPath READ configPath CONSTANT)
    // True while the core reads packets from a platform TUN (mobile VPN)
    Q_PROPERTY(bool tunActive READ tunActive NOTIFY coreRunningChanged)
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY modeChanged)
    Q_PROPERTY(int mixedPort READ mixedPort WRITE setMixedPort NOTIFY portsChanged)
    Q_PROPERTY(int httpPort READ httpPort WRITE setHttpPort NOTIFY portsChanged)
    Q_PROPERTY(int socksPort READ socksPort WRITE setSocksPort NOTIFY portsChanged)
    Q_PROPERTY(int redirPort READ redirPort WRITE setRedirPort NOTIFY portsChanged)
    Q_PROPERTY(int tproxyPort READ tproxyPort WRITE setTproxyPort NOTIFY portsChanged)
    Q_PROPERTY(bool ipv6 READ ipv6 WRITE setIpv6 NOTIFY coreSettingsChanged)
    Q_PROPERTY(bool allowLan READ allowLan WRITE setAllowLan NOTIFY coreSettingsChanged)
    Q_PROPERTY(QString boundAddress READ boundAddress WRITE setBoundAddress NOTIFY coreSettingsChanged)
    // mihomo log levels: Debug=0, Info=1, Warning=2, Error=3, Silent=4
    Q_PROPERTY(int logLevel READ logLevel WRITE setLogLevel NOTIFY coreSettingsChanged)
    Q_PROPERTY(bool startCoreAtLaunch READ startCoreAtLaunch WRITE setStartCoreAtLaunch NOTIFY startCoreAtLaunchChanged)
    // When set the OS proxy settings follow the core lifecycle
    Q_PROPERTY(bool systemProxyFollowsCore READ systemProxyFollowsCore WRITE setSystemProxyFollowsCore NOTIFY systemProxyFollowsCoreChanged)
    Q_PROPERTY(bool systemProxyActive READ systemProxyActive NOTIFY systemProxyActiveChanged)
    // False on platforms without a system proxy API (mobile)
    Q_PROPERTY(bool systemProxySupported READ systemProxySupported CONSTANT)
    Q_PROPERTY(qint64 realtimeUp READ realtimeUp NOTIFY realtimeTrafficChanged)
    Q_PROPERTY(qint64 realtimeDown READ realtimeDown NOTIFY realtimeTrafficChanged)
    Q_PROPERTY(qint64 totalUp READ totalUp NOTIFY totalTrafficChanged)
    Q_PROPERTY(qint64 totalDown READ totalDown NOTIFY totalTrafficChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    // Why the last start failed, empty otherwise. Kept apart from
    // lastError: select, patch and test failures also write lastError,
    // and a stale one of those must not turn a merely stopped core into
    // "start failed"
    Q_PROPERTY(QString startError READ startError NOTIFY startErrorChanged)

public:
    static KlashCore *instance();

    // Points the core at its home dir; call once before anything else
    void initialize(const QString &homeDir);

    bool coreRunning() const;
    bool coreStarting() const;
    bool tunActive() const;
    QString coreVersion() const;
    QString configPath() const;
    // Rewrites the default config with the built-in content and returns
    // its path: what a removed active profile falls back to
    QString resetDefaultConfig();
    int mode() const;
    int mixedPort() const;
    int httpPort() const;
    int socksPort() const;
    int redirPort() const;
    int tproxyPort() const;
    bool ipv6() const;
    bool allowLan() const;
    QString boundAddress() const;
    int logLevel() const;
    bool startCoreAtLaunch() const;
    void setStartCoreAtLaunch(bool enabled);
    bool systemProxyFollowsCore() const;
    void setSystemProxyFollowsCore(bool follows);
    bool systemProxyActive() const;
    bool systemProxySupported() const;
    qint64 realtimeUp() const;
    qint64 realtimeDown() const;
    qint64 totalUp() const;
    qint64 totalDown() const;
    QString lastError() const;
    QString startError() const;

    // Starts the core as a local proxy (desktop, or mobile without VPN)
    Q_INVOKABLE void startCore();
    // Starts the core on a TUN descriptor owned by the platform VPN
    void startCoreWithTun(int tunFd);
    Q_INVOKABLE void stopCore();
    // For a core that another process started (iOS Network Extension):
    // mark it running and load its state through the current transport,
    // or forget it again without sending a stop
    void attachRunningCore(bool tun);
    void detachCore();
    // Re-reads what a reload changed (mode, ports, proxies), on the GUI
    // thread, after a worker ran the blocking reload itself
    // (ProfileController::reloadCoreAsync)
    Q_INVOKABLE void adoptReloadedConfig();
    // Bracket a reload that runs on a worker (ProfileController). The core
    // holds its state lock through a start, a stop or a reload, so while
    // one is in flight nothing here calls into it from the GUI thread:
    // mode and setting changes are recorded and applied once it is done,
    // a node selection is refused, and refreshes wait for the reload's own
    void beginReload();
    void endReload();
    // Use a specific config file for the next start (profile support);
    // an empty path falls back to the default config
    Q_INVOKABLE void setConfigOverride(const QString &path);
    QString configOverride() const;
    // Mode enum follows mihomo: Global=0, Rule=1, Direct=2
    Q_INVOKABLE bool setMode(int mode);

    // Select the active node of a proxy group
    Q_INVOKABLE bool selectProxy(const QString &group, const QString &name);
    // Async delay test of a single proxy
    Q_INVOKABLE void testProxy(const QString &name);
    // Async parallel delay test of a whole proxy group
    Q_INVOKABLE void testGroup(const QString &group);

    // Proxy snapshot shared by the proxy models; refreshProxies() re-reads
    // it from the core and emits proxiesChanged only when it changed
    Q_INVOKABLE void refreshProxies();
    // Re-reads the running core's general config (Ctrl+R on Settings)
    Q_INVOKABLE void refreshGeneral();
    const QVector<KlashProxy> &proxies() const;
    // nullptr when unknown
    const KlashProxy *proxy(const QString &name) const;

    // Apply / clear the OS-wide proxy settings
    Q_INVOKABLE bool applySystemProxy();
    Q_INVOKABLE bool clearSystemProxy();

    void setMixedPort(int port);
    void setHttpPort(int port);
    void setSocksPort(int port);
    void setRedirPort(int port);
    void setTproxyPort(int port);
    void setIpv6(bool enabled);
    void setAllowLan(bool allowed);
    void setBoundAddress(const QString &address);
    void setLogLevel(int level);

signals:
    void coreRunningChanged();
    void coreStartingChanged();
    void modeChanged();
    void portsChanged();
    void coreSettingsChanged();
    void startCoreAtLaunchChanged();
    void systemProxyFollowsCoreChanged();
    void systemProxyActiveChanged();
    void realtimeTrafficChanged();
    void totalTrafficChanged();
    void lastErrorChanged();
    void startErrorChanged();
    void coreStarted();
    void coreStopped();
    void coreStartFailed(const QString &reason);
    // The core could not be stopped; it keeps running
    void coreStopFailed(const QString &reason);
    // The configured mixed port was busy and the core bound another one
    void mixedPortFallback(int requested, int actual);
    void proxiesChanged();
    // The running core switched to another config file (profile switch)
    void configReloaded();
    void proxyTested(const QString &name);
    void groupTested(const QString &group);

private:
    explicit KlashCore(QObject *parent = nullptr);

    void start(int tunFd);
    void setCoreRunning(bool running);
    void setCoreStarting(bool starting);
    void setLastError(const QString &error);
    void setStartError(const QString &error);
    void setGeneral(const KlashGeneral &general);
    void patch(const QJsonObject &fields);
    // Re-applies the mode and log level the user picked: they outlive core
    // restarts and can be chosen before the core runs
    void applyPreferences();
    // Records a patchable setting (ports, ipv6, allowLan, bind address) as
    // a preference: applied to the running core right away, and to every
    // later start, so changes made while stopped are not lost
    void setPreference(const QString &field, const QVariant &value);
    void updateTraffic();
    void applySystemProxyForState();
    void setSystemProxyDirty(bool dirty);
    void setProxies(const QVector<KlashProxy> &proxies);

    QTimer m_trafficTimer;
    SystemProxyHelper *m_systemProxyHelper = nullptr;
    bool m_systemProxyFollowsCore = false;
    bool m_systemProxyActive = false;

    bool m_coreRunning = false;
    bool m_coreStarting = false;
    // True from start() until the start completion has run: a stop issued
    // meanwhile cannot reach the core yet and is remembered instead
    bool m_startInFlight = false;
    bool m_stopAfterStart = false;
    int m_reloadsInFlight = 0;
    // A start, a stop or a reload holds the core's state lock (see
    // beginReload): calls from the GUI thread would wait for it
    bool coreBusy() const;
    bool m_tunActive = false;
    QString m_coreVersion;
    QString m_configPath;
    QString m_configOverride;
    KlashGeneral m_general;
    bool m_startCoreAtLaunch = true;
    int m_preferredMode = -1; // -1: follow the profile
    int m_preferredLogLevel = -1; // -1: follow the profile
    // Patchable settings the user picked, by config field name; the getters
    // read them ahead of the core's state, and applyPreferences() patches
    // them into every start
    QVariantMap m_pendingSettings;
    KlashTraffic m_traffic;
    QString m_lastError;
    QString m_startError;

    QVector<KlashProxy> m_proxies;
    QHash<QString, int> m_proxyIndex;
};

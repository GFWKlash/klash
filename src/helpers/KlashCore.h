/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QObject>
#include <QSettings>
#include <QTimer>

class SystemProxyHelper;

class KlashCore : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool coreRunning READ coreRunning NOTIFY coreRunningChanged)
    Q_PROPERTY(bool coreStarting READ coreStarting NOTIFY coreStartingChanged)
    Q_PROPERTY(QString coreVersion READ coreVersion CONSTANT)
    Q_PROPERTY(QString configPath READ configPath CONSTANT)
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
    Q_PROPERTY(QString externalController READ externalController NOTIFY externalControllerChanged)
    Q_PROPERTY(qint64 realtimeUp READ realtimeUp NOTIFY realtimeTrafficChanged)
    Q_PROPERTY(qint64 realtimeDown READ realtimeDown NOTIFY realtimeTrafficChanged)
    Q_PROPERTY(qint64 totalUp READ totalUp NOTIFY totalTrafficChanged)
    Q_PROPERTY(qint64 totalDown READ totalDown NOTIFY totalTrafficChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    static KlashCore *instance();

    bool coreRunning() const;
    bool coreStarting() const;
    QString coreVersion() const;
    QString configPath() const;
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
    QString externalController() const;
    QString secret() const;
    qint64 realtimeUp() const;
    qint64 realtimeDown() const;
    qint64 totalUp() const;
    qint64 totalDown() const;
    QString lastError() const;

    Q_INVOKABLE void startCore();
    Q_INVOKABLE void stopCore();
    // Use a specific config file for the next start (profile support);
    // an empty path falls back to the default config
    Q_INVOKABLE void setConfigOverride(const QString &path);
    // Mode enum follows mihomo: Global=0, Rule=1, Direct=2
    Q_INVOKABLE bool setMode(int mode);
    Q_INVOKABLE QString getConfigsJson() const;

    // Select the active node of a proxy group
    Q_INVOKABLE bool selectProxy(const QString &group, const QString &name);
    // Async delay test of a single proxy
    Q_INVOKABLE void testProxy(const QString &name);
    // Async parallel delay test of a whole proxy group
    Q_INVOKABLE void testGroup(const QString &group);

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
    void externalControllerChanged();
    void realtimeTrafficChanged();
    void totalTrafficChanged();
    void lastErrorChanged();
    void coreStarted();
    void coreStopped();
    void coreStartFailed(const QString &reason);
    // The configured mixed port was busy and the core bound another one
    void mixedPortFallback(int requested, int actual);
    void proxiesChanged();
    void proxyTested(const QString &name);
    void groupTested(const QString &group);

private:
    explicit KlashCore(QObject *parent = nullptr);

    void setCoreRunning(bool running);
    void setCoreStarting(bool starting);
    void setLastError(const QString &error);
    void readModeFromCore();
    void readPortsFromCore();
    void updateTraffic();
    void applySystemProxyForState();
    void setSystemProxyDirty(bool dirty);

    QTimer m_trafficTimer;
    SystemProxyHelper *m_systemProxyHelper = nullptr;
    bool m_systemProxyFollowsCore = false;
    bool m_systemProxyActive = false;

    bool m_coreRunning = false;
    bool m_coreStarting = false;
    QString m_coreVersion;
    QString m_configPath;
    QString m_configOverride;
    int m_mode = -1;
    int m_mixedPort = 0;
    bool m_startCoreAtLaunch = true;
    QString m_externalController;
    QString m_secret;
    qint64 m_realtimeUp = 0;
    qint64 m_realtimeDown = 0;
    qint64 m_totalUp = 0;
    qint64 m_totalDown = 0;
    QString m_lastError;
};

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QObject>

#include <memory>

class VpnController;

// Platform half of the VPN: brings the system interface up and down.
// Android: VpnService in this process, the core gets the TUN descriptor.
// iOS: a Network Extension running its own copy of the core.
class VpnBackend
{
public:
    explicit VpnBackend(VpnController *controller)
        : m_controller(controller)
    {
    }
    virtual ~VpnBackend() = default;

    // Both address families always ride the tunnel (leaving IPv6 out
    // would leak it around the VPN); whether AAAA records resolve is the
    // core's own ipv6 setting
    virtual void start() = 0;
    virtual void stop() = 0;
    // Called once at startup, e.g. to pick up a tunnel that is still up
    virtual void restore() {}

protected:
    VpnController *m_controller;
};

// Defined per platform; returns nullptr where there is no VPN (desktop)
std::unique_ptr<VpnBackend> createVpnBackend(VpnController *controller);

// Mobile "connect" button: routes all device traffic through the core
// with the platform VPN instead of exposing a local proxy port. Exposed
// to QML as the Vpn singleton.
class VpnController : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool supported READ supported CONSTANT)
    Q_PROPERTY(State state READ state NOTIFY stateChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY stateChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)

public:
    enum State {
        Disconnected,
        Connecting,
        Connected,
        Disconnecting
    };
    Q_ENUM(State)

    static VpnController *instance();

    bool supported() const;
    State state() const;
    bool connected() const;
    bool busy() const;

    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void toggle();

    // ---- called by the platform backend (any thread) ----
    // Android: the TUN interface is up; the core takes ownership of fd.
    // dnsServers are the underlying network's, for "system" DNS
    void onTunEstablished(int fd, const QStringList &dnsServers = {});
    // iOS: the extension's core is running
    void onRemoteConnected();
    // The system VPN went down; reason is empty for a requested stop
    void onVpnStopped(const QString &reason);

    // Unit tests only: puts a fake platform half in place and forgets any
    // state, so the state machine can be driven without a real VPN
    void setBackendForTesting(std::unique_ptr<VpnBackend> backend);

signals:
    void stateChanged();
    void error(const QString &message);

private:
    explicit VpnController(QObject *parent = nullptr);

    void setState(State state);
    void beginStart();

    std::unique_ptr<VpnBackend> m_backend;
    State m_state = Disconnected;
    // Start was requested while a local (non-VPN) core was still running
    bool m_startAfterStop = false;
    // The running core is being stopped because the system tore the VPN
    // down (revoke, another VPN app): the service then needs no stop call
    bool m_vpnStopInProgress = false;
};

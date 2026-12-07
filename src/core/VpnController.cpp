/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "VpnController.h"

#include <QDebug>
#include <QMetaObject>

#include <unistd.h>

#include "KlashCore.h"
#include "KlashCoreClient.h"

#if defined(Q_OS_ANDROID)
#include <QCoreApplication>
#include <QJniEnvironment>
#include <QJniObject>
#include <jni.h>
#endif

VpnController::VpnController(QObject *parent)
    : QObject(parent)
    // KLASH_NO_VPN=1 runs as a local proxy even where a VPN exists: the
    // iOS Simulator cannot run Network Extensions, and this is the only
    // way to see the connected screens there
    , m_backend(qEnvironmentVariableIsSet("KLASH_NO_VPN") ? nullptr : createVpnBackend(this))
{
    auto *core = KlashCore::instance();

    connect(core, &KlashCore::coreStarted, this, [this, core]() {
        if (m_state == Connecting && core->tunActive()) {
            setState(Connected);
        }
    });

    connect(core, &KlashCore::coreStartFailed, this, [this](const QString &reason) {
        if (m_state != Connecting && m_state != Disconnecting) {
            return;
        }
        // The interface is up but nothing reads it: take it down again.
        // Disconnecting lands here when a stop was requested while the
        // core was still starting and that start then failed on its own.
        // After a system revoke the service is already gone
        if (m_backend && !m_vpnStopInProgress) {
            m_backend->stop();
        }
        m_vpnStopInProgress = false;
        setState(Disconnected);
        Q_EMIT error(reason);
    });

    connect(core, &KlashCore::coreStopFailed, this, [this](const QString &reason) {
        if (m_startAfterStop) {
            // The local proxy still holds the ports, so the VPN start
            // that waited for it cannot go ahead
            m_startAfterStop = false;
            m_vpnStopInProgress = false;
            setState(Disconnected);
            Q_EMIT error(reason);
            return;
        }
        if (m_state != Disconnecting) {
            return;
        }
        if (m_vpnStopInProgress) {
            // The system already tore the tunnel down: whatever the core
            // says, there is no VPN left to call connected
            m_vpnStopInProgress = false;
            setState(Disconnected);
            Q_EMIT error(reason);
            return;
        }
        // The stop did not happen: the core and the tunnel are still up,
        // so the honest state is connected again
        setState(Connected);
        Q_EMIT error(reason);
    });

    connect(core, &KlashCore::coreStopped, this, [this]() {
        if (m_startAfterStop) {
            // The local proxy is down, ports are free: bring the VPN up
            m_startAfterStop = false;
            beginStart();
            return;
        }
        if (m_state == Connected || m_state == Disconnecting) {
            if (m_vpnStopInProgress) {
                // The system tore the VPN down itself (the user revoked
                // it, another VPN app took over): the service has already
                // removed its own interface and foreground notification,
                // and from the background we could not even reach it with
                // another stop (Android background start limits)
                m_vpnStopInProgress = false;
                setState(Disconnected);
                return;
            }
            // Stopped from the UI (or the core went away): the interface
            // must not stay up with nothing behind it
            if (m_backend) {
                m_backend->stop();
            }
            setState(Disconnected);
        }
    });

    if (m_backend) {
        m_backend->restore();
    }
}

void VpnController::setBackendForTesting(std::unique_ptr<VpnBackend> backend)
{
    m_backend = std::move(backend);
    m_startAfterStop = false;
    m_vpnStopInProgress = false;
    setState(Disconnected);
}

VpnController *VpnController::instance()
{
    static VpnController controller;
    return &controller;
}

bool VpnController::supported() const
{
    return m_backend != nullptr;
}

VpnController::State VpnController::state() const
{
    return m_state;
}

bool VpnController::connected() const
{
    return m_state == Connected;
}

bool VpnController::busy() const
{
    return m_state == Connecting || m_state == Disconnecting;
}

void VpnController::setState(State state)
{
    if (m_state == state) {
        return;
    }
    m_state = state;
    Q_EMIT stateChanged();
}

void VpnController::start()
{
    if (!m_backend || m_state != Disconnected) {
        return;
    }
    setState(Connecting);

    auto *core = KlashCore::instance();
    if (core->coreRunning()) {
        // A local proxy core holds the ports; replace it
        m_startAfterStop = true;
        core->stopCore();
        return;
    }
    beginStart();
}

void VpnController::beginStart()
{
    m_backend->start();
}

void VpnController::stop()
{
    if (!m_backend || m_state == Disconnected || m_state == Disconnecting) {
        return;
    }
    setState(Disconnecting);
    m_startAfterStop = false;

    auto *core = KlashCore::instance();
    if (core->coreRunning() || core->coreStarting()) {
        // Stop the core first; coreStopped then takes the interface down
        core->stopCore();
    } else {
        m_backend->stop();
        setState(Disconnected);
    }
}

void VpnController::toggle()
{
    if (m_state == Disconnected) {
        start();
    } else {
        stop();
    }
}

void VpnController::onTunEstablished(int fd, const QStringList &dnsServers)
{
    QMetaObject::invokeMethod(this, [this, fd, dnsServers]() {
        if (m_state != Connecting) {
            // Stopped while the system was setting the interface up. The
            // fd has no owner left: close it, or the interface stays up
            // with nobody reading it
            qWarning() << "[Klash] TUN established after the VPN was cancelled";
            if (m_backend) {
                m_backend->stop();
            }
            close(fd);
            return;
        }
        KlashCoreClient::instance()->setSystemDns(dnsServers);
        KlashCore::instance()->startCoreWithTun(fd);
    }, Qt::QueuedConnection);
}

void VpnController::onRemoteConnected()
{
    QMetaObject::invokeMethod(this, [this]() {
        KlashCore::instance()->attachRunningCore(true);
        setState(Connected);
    }, Qt::QueuedConnection);
}

void VpnController::onVpnStopped(const QString &reason)
{
    QMetaObject::invokeMethod(this, [this, reason]() {
        auto *core = KlashCore::instance();
        // A start still in flight already holds the descriptor too: it
        // must be stopped as soon as it reports back, or the core would
        // come up on a dead interface while the UI says disconnected
        const bool startingOnTun = m_state == Connecting && core->coreStarting() && !core->coreRunning();
        if ((core->tunActive() && core->coreRunning()) || startingOnTun) {
            // The descriptor is gone; the core must let go of it too.
            // The stop that follows was asked for by the system: when the
            // core reports back, the interface is already gone and the
            // service must not be reached again
            setState(Disconnecting);
            m_vpnStopInProgress = true;
            core->stopCore();
        } else {
            setState(Disconnected);
        }
        if (!reason.isEmpty()) {
            Q_EMIT error(reason);
        }
    }, Qt::QueuedConnection);
}

// ---- platform backends ----

#if defined(Q_OS_ANDROID)

namespace
{

class AndroidVpnBackend : public VpnBackend
{
public:
    using VpnBackend::VpnBackend;

    void start() override
    {
        const QJniObject activity = QNativeInterface::QAndroidApplication::context();
        QJniObject::callStaticMethod<void>("org/maui/klash/KlashVpn", "start",
                                           "(Landroid/app/Activity;)V", activity.object());
    }

    void stop() override
    {
        const QJniObject context = QNativeInterface::QAndroidApplication::context();
        QJniObject::callStaticMethod<void>("org/maui/klash/KlashVpn", "stop",
                                           "(Landroid/content/Context;)V", context.object());
    }
};

} // namespace

// JNI entry points of org.maui.klash.KlashVpn, resolved by name when Java
// first calls them (the app library is already loaded by then)
extern "C" JNIEXPORT void JNICALL Java_org_maui_klash_KlashVpn_nativeOnEstablished(JNIEnv *env, jclass, jint fd,
                                                                                     jobjectArray dnsServers)
{
    QStringList servers;
    const jsize count = dnsServers ? env->GetArrayLength(dnsServers) : 0;
    for (jsize i = 0; i < count; ++i) {
        auto server = static_cast<jstring>(env->GetObjectArrayElement(dnsServers, i));
        const char *chars = env->GetStringUTFChars(server, nullptr);
        servers.append(QString::fromUtf8(chars));
        env->ReleaseStringUTFChars(server, chars);
        env->DeleteLocalRef(server);
    }
    VpnController::instance()->onTunEstablished(fd, servers);
}

extern "C" JNIEXPORT void JNICALL Java_org_maui_klash_KlashVpn_nativeOnStopped(JNIEnv *env, jclass, jstring reason)
{
    QString text;
    if (reason) {
        const char *chars = env->GetStringUTFChars(reason, nullptr);
        text = QString::fromUtf8(chars);
        env->ReleaseStringUTFChars(reason, chars);
    }
    VpnController::instance()->onVpnStopped(text);
}

std::unique_ptr<VpnBackend> createVpnBackend(VpnController *controller)
{
    return std::make_unique<AndroidVpnBackend>(controller);
}

#elif !defined(Q_OS_IOS)

// Desktop: system proxy instead of a VPN
std::unique_ptr<VpnBackend> createVpnBackend(VpnController *)
{
    return nullptr;
}

#endif
// iOS: createVpnBackend lives in VpnController_ios.mm

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// iOS VPN: the core runs inside the KlashTunnel Network Extension (a
// separate process the system keeps alive), not in the app. While the
// tunnel is up the app's KlashCoreClient is switched to a transport that
// relays every klashCall request to the extension over
// NETunnelProviderSession, so the rest of the app is unchanged.

#include "VpnController.h"

#include <QDebug>
#include <QDeadlineTimer>
#include <QMutex>
#include <QThread>

#include "KlashCore.h"
#include "KlashCoreClient.h"
#include "KlashIos.h"
#include "KlashPaths.h"

#import <Foundation/Foundation.h>
#import <NetworkExtension/NetworkExtension.h>

namespace
{

// Workers (delay tests, reloads, starts) wait long enough for any single
// core call: a whole-group delay test takes up to 5 s in the extension
constexpr double kRelayTimeoutSeconds = 15.0;
// The GUI thread waits far less: every second it spends here is a frozen
// screen, and what it asks (polls, patches, selections) answers in
// milliseconds from a healthy extension
constexpr double kRelayMainThreadTimeoutSeconds = 2.0;
// After a timed-out call, further calls fail fast for a while: a dead
// extension must not stall every 250 ms log poll behind a timeout. The
// pause doubles with each consecutive timeout, up to the cap
constexpr int kRelayBackoffMs = 3000;
constexpr int kRelayBackoffMaxMs = 60000;

// Turns an NE error into a sentence a user can act on; the system text
// ("IPC failed", "permission denied") only goes in parentheses
QString describeVpnError(NSError *error, const QString &fallback)
{
    if (!error) {
        return fallback;
    }
    const QString detail = QString::fromNSString(error.localizedDescription);
    QString message;
    if ([error.domain isEqualToString:NEVPNErrorDomain]) {
        switch (error.code) {
        case NEVPNErrorConfigurationInvalid:
        case NEVPNErrorConfigurationUnknown:
            message = QObject::tr("The VPN configuration is invalid. Remove Klash in Settings > VPN and connect again.");
            break;
        case NEVPNErrorConfigurationDisabled:
            message = QObject::tr("The Klash VPN is turned off in Settings > VPN.");
            break;
        case NEVPNErrorConnectionFailed:
            message = QObject::tr("The VPN could not connect.");
            break;
        case NEVPNErrorConfigurationStale:
            message = QObject::tr("The VPN configuration changed in the meantime. Try again.");
            break;
        case NEVPNErrorConfigurationReadWriteFailed:
            message = QObject::tr("Klash is not allowed to add a VPN configuration.");
            break;
        default:
            break;
        }
    }
    if (message.isEmpty()) {
        message = fallback;
    }
    return detail.isEmpty() ? message : QStringLiteral("%1 (%2)").arg(message, detail);
}

// klashCall over the provider message channel of a connected tunnel
class TunnelTransport : public KlashCoreTransport
{
public:
    explicit TunnelTransport(NETunnelProviderSession *session)
        : m_session(session)
    {
    }

    QByteArray call(const QByteArray &request) override
    {
        // Calls come from the GUI thread (the models' poll timers live
        // there) and from pool workers alike
        {
            QMutexLocker lock(&m_mutex);
            if (!m_backoff.hasExpired()) {
                return errorResponse(QStringLiteral("the tunnel is not responding"));
            }
        }

        __block NSData *reply = nil;
        dispatch_semaphore_t semaphore = dispatch_semaphore_create(0);

        NSError *error = nil;
        const BOOL sent = [m_session sendProviderMessage:request.toNSData()
                                             returnError:&error
                                         responseHandler:^(NSData *response) {
                                             reply = response;
                                             // The signal publishes reply to the waiter
                                             dispatch_semaphore_signal(semaphore);
                                         }];
        if (!sent) {
            return errorResponse(error ? QString::fromNSString(error.localizedDescription)
                                       : QStringLiteral("the tunnel is not reachable"));
        }

        bool answered = false;
        if ([NSThread isMainThread]) {
            // The response handler may be scheduled on the main queue:
            // keep the run loop turning instead of blocking it, and take
            // the semaphore (never a plain flag) to see the answer
            const NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:kRelayMainThreadTimeoutSeconds];
            while (!(answered = dispatch_semaphore_wait(semaphore, DISPATCH_TIME_NOW) == 0)
                   && [deadline timeIntervalSinceNow] > 0) {
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
            }
        } else {
            answered = dispatch_semaphore_wait(
                           semaphore,
                           dispatch_time(DISPATCH_TIME_NOW, int64_t(kRelayTimeoutSeconds * NSEC_PER_SEC)))
                == 0;
        }

        QMutexLocker lock(&m_mutex);
        if (!answered || !reply) {
            m_backoffMs = m_backoffMs == 0 ? kRelayBackoffMs : qMin(m_backoffMs * 2, kRelayBackoffMaxMs);
            m_backoff.setRemainingTime(m_backoffMs, Qt::CoarseTimer);
            return errorResponse(QStringLiteral("the tunnel did not answer"));
        }
        m_backoffMs = 0;
        m_backoff = QDeadlineTimer();
        return QByteArray::fromNSData(reply);
    }

private:
    static QByteArray errorResponse(const QString &message)
    {
        QString escaped = message;
        escaped.replace(QLatin1Char('\\'), QStringLiteral("\\\\")).replace(QLatin1Char('"'), QStringLiteral("\\\""));
        return QStringLiteral(R"({"ok":false,"error":"%1"})").arg(escaped).toUtf8();
    }

    NETunnelProviderSession *m_session;
    QMutex m_mutex;
    // Expired (a default QDeadlineTimer) while the tunnel answers; after a
    // timeout, the window during which calls fail fast instead of waiting
    QDeadlineTimer m_backoff;
    int m_backoffMs = 0;
};

class IosVpnBackend : public VpnBackend
{
public:
    explicit IosVpnBackend(VpnController *controller)
        : VpnBackend(controller)
    {
    }

    ~IosVpnBackend() override
    {
        if (m_observer) {
            [[NSNotificationCenter defaultCenter] removeObserver:m_observer];
        }
    }

    void restore() override
    {
        // Pick up a tunnel left running by a previous launch
        withManager(NO, ^(NETunnelProviderManager *manager, NSError *) {
            if (manager) {
                observe(manager);
                statusChanged(manager.connection);
            }
        });
    }

    void start() override
    {
        auto *core = KlashCore::instance();
        const QString config = core->configOverride().isEmpty() ? core->configPath() : core->configOverride();
        NSDictionary *options = @{
            @"config" : config.toNSString(),
            @"home" : KlashPaths::coreHome().toNSString(),
        };

        withManager(YES, ^(NETunnelProviderManager *manager, NSError *error) {
            if (!manager) {
                m_controller->onVpnStopped(
                    // Typically an unsigned build or a simulator: no NE entitlement
                    describeVpnError(error, QObject::tr("The VPN could not be set up. This build may lack "
                                                        "the Network Extension permission.")));
                return;
            }
            observe(manager);
            NSError *startError = nil;
            NETunnelProviderSession *session = (NETunnelProviderSession *)manager.connection;
            if (![session startVPNTunnelWithOptions:options andReturnError:&startError]) {
                m_controller->onVpnStopped(describeVpnError(startError, QObject::tr("The VPN could not start.")));
            }
        });
    }

    void stop() override
    {
        if (m_manager) {
            [m_manager.connection stopVPNTunnel];
        }
    }

private:
    // Loads the app's tunnel configuration, creating and saving it when
    // create is set (the first save shows the system's VPN consent sheet)
    void withManager(BOOL create, void (^done)(NETunnelProviderManager *, NSError *))
    {
        [NETunnelProviderManager loadAllFromPreferencesWithCompletionHandler:^(
                                     NSArray<NETunnelProviderManager *> *managers, NSError *error) {
            NETunnelProviderManager *manager = managers.firstObject;
            if (!manager && !create) {
                done(nil, error);
                return;
            }
            if (!manager) {
                manager = [[NETunnelProviderManager alloc] init];
            }

            NETunnelProviderProtocol *protocol = [[NETunnelProviderProtocol alloc] init];
            protocol.providerBundleIdentifier = @KLASH_IOS_TUNNEL_BUNDLE_ID;
            protocol.serverAddress = @"Klash";
            manager.protocolConfiguration = protocol;
            manager.localizedDescription = @"Klash";
            manager.enabled = YES;

            if (!create) {
                done(manager, nil);
                return;
            }
            [manager saveToPreferencesWithCompletionHandler:^(NSError *saveError) {
                if (saveError) {
                    done(nil, saveError);
                    return;
                }
                // Reload: a freshly saved configuration cannot start until
                // it has been read back
                [manager loadFromPreferencesWithCompletionHandler:^(NSError *loadError) {
                    done(loadError ? nil : manager, loadError);
                }];
            }];
        }];
    }

    void observe(NETunnelProviderManager *manager)
    {
        m_manager = manager;
        if (m_observer) {
            return;
        }
        m_observer = [[NSNotificationCenter defaultCenter]
            addObserverForName:NEVPNStatusDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        NEVPNConnection *connection = (NEVPNConnection *)note.object;
                        if (m_manager && connection == m_manager.connection) {
                            statusChanged(connection);
                        }
                    }];
    }

    void statusChanged(NEVPNConnection *connection)
    {
        switch (connection.status) {
        case NEVPNStatusConnected:
            if (!m_relaying) {
                m_relaying = true;
                KlashCoreClient::instance()->setTransport(
                    std::make_shared<TunnelTransport>((NETunnelProviderSession *)connection));
                m_controller->onRemoteConnected();
            }
            break;
        case NEVPNStatusDisconnected:
        case NEVPNStatusInvalid:
            if (m_relaying) {
                m_relaying = false;
                // Back to the in-app core (stopped) for config checks
                KlashCoreClient::instance()->setTransport(std::make_shared<KlashCgoTransport>());
                KlashCore::instance()->detachCore();
            }
            reportStop(connection);
            break;
        default:
            break;
        }
    }

    void reportStop(NEVPNConnection *connection)
    {
        if (@available(iOS 16.0, *)) {
            [connection fetchLastDisconnectErrorWithCompletionHandler:^(NSError *error) {
                m_controller->onVpnStopped(error ? describeVpnError(error, QObject::tr("The VPN disconnected."))
                                                 : QString());
            }];
        } else {
            m_controller->onVpnStopped(QString());
        }
    }

    NETunnelProviderManager *m_manager = nil;
    id m_observer = nil;
    bool m_relaying = false;
};

} // namespace

std::unique_ptr<VpnBackend> createVpnBackend(VpnController *controller)
{
    return std::make_unique<IosVpnBackend>(controller);
}

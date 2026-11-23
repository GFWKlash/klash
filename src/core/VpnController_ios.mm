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
#include <QThread>

#include "KlashCore.h"
#include "KlashCoreClient.h"
#include "KlashIos.h"
#include "KlashPaths.h"

#import <Foundation/Foundation.h>
#import <NetworkExtension/NetworkExtension.h>

namespace
{

constexpr double kRelayTimeoutSeconds = 5.0;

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
        __block NSData *reply = nil;
        __block BOOL done = NO;
        dispatch_semaphore_t semaphore = dispatch_semaphore_create(0);

        NSError *error = nil;
        const BOOL sent = [m_session sendProviderMessage:request.toNSData()
                                             returnError:&error
                                         responseHandler:^(NSData *response) {
                                             reply = response;
                                             done = YES;
                                             dispatch_semaphore_signal(semaphore);
                                         }];
        if (!sent) {
            return errorResponse(error ? QString::fromNSString(error.localizedDescription)
                                       : QStringLiteral("the tunnel is not reachable"));
        }

        const NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:kRelayTimeoutSeconds];
        if ([NSThread isMainThread]) {
            // The response handler may be scheduled on the main queue:
            // keep the run loop turning instead of blocking it
            while (!done && [deadline timeIntervalSinceNow] > 0) {
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
            }
        } else {
            dispatch_semaphore_wait(semaphore,
                                    dispatch_time(DISPATCH_TIME_NOW, int64_t(kRelayTimeoutSeconds * NSEC_PER_SEC)));
        }

        if (!done || !reply) {
            return errorResponse(QStringLiteral("the tunnel did not answer"));
        }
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

    void start(bool ipv6) override
    {
        auto *core = KlashCore::instance();
        const QString config = core->configOverride().isEmpty() ? core->configPath() : core->configOverride();
        NSDictionary *options = @{
            @"config" : config.toNSString(),
            @"home" : KlashPaths::coreHome().toNSString(),
            @"ipv6" : @(ipv6),
        };

        withManager(YES, ^(NETunnelProviderManager *manager, NSError *error) {
            if (!manager) {
                m_controller->onVpnStopped(error ? QString::fromNSString(error.localizedDescription)
                                                 : QStringLiteral("cannot create the VPN configuration"));
                return;
            }
            observe(manager);
            NSError *startError = nil;
            NETunnelProviderSession *session = (NETunnelProviderSession *)manager.connection;
            if (![session startVPNTunnelWithOptions:options andReturnError:&startError]) {
                m_controller->onVpnStopped(QString::fromNSString(startError.localizedDescription));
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
                m_controller->onVpnStopped(error ? QString::fromNSString(error.localizedDescription) : QString());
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

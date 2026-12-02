#ifndef MACOS_DESKTOP_PROXY_HELPER_H
#define MACOS_DESKTOP_PROXY_HELPER_H

#include "DesktopProxyHelper.h"

#include <QStringList>

/*
 * Configures the macOS system proxy through networksetup(8) for every
 * enabled network service (web, secure web and socks all point at the
 * mixed port).
 */
class MacOSDesktopProxyHelper : public DesktopProxyHelper
{
public:
    bool startSystemProxy(int port) override;
    bool stopSystemProxy() override;
    bool resetSystemProxy() override;

    QStringList networkServices() const;

private:
    bool runForAllServices(const QStringList &arguments) const;
};

#endif

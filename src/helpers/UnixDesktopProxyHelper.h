#ifndef UNIX_DESKTOP_PROXY_HELPER_H
#define UNIX_DESKTOP_PROXY_HELPER_H

#include "DesktopProxyHelper.h"

#include <QStringList>

/*
 * Configures desktop Linux proxies: GNOME via gsettings and KDE via
 * kioslaverc (kwriteconfig6/5), best effort per desktop environment.
 */
class UnixDesktopProxyHelper : public DesktopProxyHelper
{
public:
    bool startSystemProxy(int port) override;
    bool stopSystemProxy() override;
    bool resetSystemProxy() override;

    QStringList desktopEnvironments() const;
};

#endif

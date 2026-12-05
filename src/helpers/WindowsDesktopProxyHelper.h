#ifndef WIN_DESKTOP_PROXY_HELPER_H
#define WIN_DESKTOP_PROXY_HELPER_H

#include "DesktopProxyHelper.h"

#include <QString>
#include <QtGlobal>

/*
 * Configures the Windows system proxy: the settings of the Internet
 * Options, which are what browsers and most applications go by. They are
 * changed through WinINet, which keeps them where the system keeps them
 * and tells what is running. Only for the LAN connection, which is what
 * Ethernet and Wi-Fi use: dial-up and VPN entries have settings of their
 * own, and the proxy the services go by (WinHTTP) is another setting
 * again; neither is touched. All protocols are sent to the mixed port.
 *
 * What the settings were before is read back first, and put back when the
 * proxy is switched off. They are kept in Klash's own settings as well:
 * a run that starts after a crashed one finds nothing of Klash's in its
 * process, and puts back from there what the crashed one changed.
 */
class WinDesktopProxyHelper : public DesktopProxyHelper
{
public:
    bool startSystemProxy(int port) override;
    bool stopSystemProxy() override;
    bool resetSystemProxy() override;

private:
    // The settings of the LAN connection. A string that is null leaves
    // its setting as it is.
    static bool setLan(quint32 flags, const wchar_t *server, const wchar_t *bypass);

    // As they were before Klash's, from the first call to
    // startSystemProxy() until they are put back
    bool m_saved = false;
    quint32 m_savedFlags = 0;
    QString m_savedServer;
    QString m_savedBypass;
};

#endif

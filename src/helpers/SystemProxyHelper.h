#ifndef SYSTEM_PROXY_HELPER_H
#define SYSTEM_PROXY_HELPER_H

/* Abstract interface for the system-wide proxy configuration */
class SystemProxyHelper
{
public:
    virtual ~SystemProxyHelper() = default;

    // Point the OS proxy settings at 127.0.0.1:port
    virtual bool startSystemProxy(int port) = 0;
    // Turn the OS proxy settings off
    virtual bool stopSystemProxy() = 0;
    // Restore whatever was configured before startSystemProxy
    virtual bool resetSystemProxy() = 0;
};

#endif

#ifndef DESKTOP_PROXY_HELPER_H
#define DESKTOP_PROXY_HELPER_H

#include "SystemProxyHelper.h"

/* Base class for desktop system proxy helpers */
class DesktopProxyHelper : public SystemProxyHelper
{
public:
    ~DesktopProxyHelper() override = default;
};

#endif

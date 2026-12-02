// SPDX-License-Identifier: GPL-3.0-or-later
package org.maui.klash;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.net.VpnService;
import android.os.Build;

// Entry points called from C++ (VpnController_android.cpp) and the native
// callbacks going the other way. The VPN itself lives in KlashVpnService.
public final class KlashVpn
{
    static final int REQUEST_VPN_CONSENT = 0x4b4c;

    private KlashVpn() {}

    // Asks for VPN consent when needed, then starts the service
    public static void start(Activity activity, boolean ipv6)
    {
        sIpv6 = ipv6;
        Intent consent = VpnService.prepare(activity);
        if (consent != null) {
            activity.startActivityForResult(consent, REQUEST_VPN_CONSENT);
            return;
        }
        startService(activity);
    }

    public static void stop(Context context)
    {
        Intent intent = new Intent(context, KlashVpnService.class);
        intent.setAction(KlashVpnService.ACTION_STOP);
        context.startService(intent);
    }

    static void onConsentResult(Activity activity, boolean granted)
    {
        if (granted) {
            startService(activity);
        } else {
            nativeOnStopped("VPN permission denied");
        }
    }

    private static boolean sIpv6 = false;

    private static void startService(Context context)
    {
        Intent intent = new Intent(context, KlashVpnService.class);
        intent.setAction(KlashVpnService.ACTION_START);
        intent.putExtra(KlashVpnService.EXTRA_IPV6, sIpv6);
        if (Build.VERSION.SDK_INT >= 26) {
            context.startForegroundService(intent);
        } else {
            context.startService(intent);
        }
    }

    // The interface is up; ownership of fd passes to the core. dnsServers
    // are those of the underlying network, for "system" DNS in profiles
    static native void nativeOnEstablished(int fd, String[] dnsServers);
    // The VPN went down (revoked by the user or another VPN, or failed)
    static native void nativeOnStopped(String reason);
}

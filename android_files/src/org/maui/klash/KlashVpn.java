// SPDX-License-Identifier: GPL-3.0-or-later
package org.maui.klash;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.VpnService;
import android.os.Build;
import android.util.Log;

// Entry points called from C++ (src/core/VpnController.cpp) and the native
// callbacks going the other way. The VPN itself lives in KlashVpnService.
public final class KlashVpn
{
    static final int REQUEST_VPN_CONSENT = 0x4b4c;
    static final int REQUEST_POST_NOTIFICATIONS = 0x4b4d;

    private static final String TAG = "KlashVpn";
    private static final String NOTIFICATIONS_PERMISSION = "android.permission.POST_NOTIFICATIONS";

    private KlashVpn() {}

    // Asks for what is needed (VPN consent, and on Android 13+ the
    // notification permission), then starts the service
    public static void start(Activity activity, boolean ipv6)
    {
        if (Build.VERSION.SDK_INT >= 33
            && activity.checkSelfPermission(NOTIFICATIONS_PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            // The foreground notification is the system-visible VPN status
            // with its Disconnect action; Android 13+ suppresses it until
            // the permission is asked in app. Denied, the VPN still runs -
            // the notification just stays hidden.
            activity.requestPermissions(new String[] {NOTIFICATIONS_PERMISSION},
                                        REQUEST_POST_NOTIFICATIONS);
            return; // the result comes back through the activity
        }
        startVpn(activity);
    }

    // Called by KlashActivity with the answer to the notification prompt
    static void onPermissionResult(Activity activity, boolean granted)
    {
        if (!granted) {
            Log.i(TAG, "notification permission denied; the VPN status stays hidden");
        }
        startVpn(activity);
    }

    private static void startVpn(Activity activity)
    {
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
        try {
            context.startService(intent);
        } catch (IllegalStateException e) {
            // The app is in the background, and background services cannot
            // be started. This path runs after onRevoke or the
            // notification's Disconnect, where the service tears itself
            // down anyway - nothing is left for this call to do.
            Log.w(TAG, "cannot stop the service from the background", e);
        }
    }

    static void onConsentResult(Activity activity, boolean granted)
    {
        if (granted) {
            startService(activity);
        } else {
            nativeOnStopped("VPN permission denied");
        }
    }

    private static void startService(Context context)
    {
        Intent intent = new Intent(context, KlashVpnService.class);
        intent.setAction(KlashVpnService.ACTION_START);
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

// SPDX-License-Identifier: GPL-3.0-or-later
package org.maui.klash;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;
import android.net.VpnService;
import android.os.Build;
import android.os.ParcelFileDescriptor;
import android.util.Log;

import java.net.InetAddress;
import java.util.List;

// Creates the TUN interface and hands its descriptor to the embedded core,
// which reads and writes packets on it (mihomo tun.file-descriptor). Runs
// in the app process as a foreground service so the core keeps running in
// the background.
public class KlashVpnService extends VpnService
{
    static final String ACTION_START = "org.maui.klash.START";
    static final String ACTION_STOP = "org.maui.klash.STOP";
    static final String EXTRA_IPV6 = "ipv6";

    private static final String TAG = "KlashVpn";
    private static final String CHANNEL_ID = "klash_vpn";
    private static final int NOTIFICATION_ID = 1;

    // Private ranges for the interface; the DNS address is captured by the
    // core's dns-hijack, it does not need to exist
    private static final String ADDRESS4 = "172.19.0.1";
    private static final String DNS4 = "172.19.0.2";
    private static final String ADDRESS6 = "fdfe:dcba:9876::1";

    private boolean mRunning = false;

    @Override
    public int onStartCommand(Intent intent, int flags, int startId)
    {
        final String action = intent != null ? intent.getAction() : null;
        if (ACTION_STOP.equals(action)) {
            shutdown(null);
            return START_NOT_STICKY;
        }
        if (mRunning) {
            return START_NOT_STICKY;
        }

        goForeground();

        // Read before establish(): afterwards the active network is the VPN
        // itself. The core uses them where a profile says "system" DNS.
        final String[] underlyingDnsServers = underlyingDnsServers();

        final boolean ipv6 = intent != null && intent.getBooleanExtra(EXTRA_IPV6, false);
        Builder builder = new Builder()
            .setSession("Klash")
            .setMtu(9000)
            .addAddress(ADDRESS4, 30)
            .addRoute("0.0.0.0", 0)
            .addDnsServer(DNS4);
        if (ipv6) {
            builder.addAddress(ADDRESS6, 126).addRoute("::", 0);
        }
        if (Build.VERSION.SDK_INT >= 29) {
            builder.setMetered(false);
        }
        try {
            // The core's own sockets must bypass the tunnel, or every
            // outbound connection would loop back into it
            builder.addDisallowedApplication(getPackageName());
        } catch (Exception e) {
            Log.w(TAG, "cannot exclude own package", e);
        }

        ParcelFileDescriptor pfd;
        try {
            pfd = builder.establish();
        } catch (Exception e) {
            Log.e(TAG, "establish failed", e);
            shutdown("Cannot create the VPN interface: " + e.getMessage());
            return START_NOT_STICKY;
        }
        if (pfd == null) {
            // Consent was revoked between prepare() and establish()
            shutdown("VPN permission was revoked");
            return START_NOT_STICKY;
        }

        mRunning = true;
        // The core owns the descriptor from here and closes it on stop
        KlashVpn.nativeOnEstablished(pfd.detachFd(), underlyingDnsServers);
        return START_STICKY;
    }

    @Override
    public void onRevoke()
    {
        // Another VPN took over, or the user disconnected from Settings
        shutdown("The VPN was disconnected by the system");
    }

    @Override
    public void onDestroy()
    {
        if (mRunning) {
            mRunning = false;
            KlashVpn.nativeOnStopped(null);
        }
        super.onDestroy();
    }

    private void shutdown(String reason)
    {
        final boolean wasRunning = mRunning;
        mRunning = false;
        if (wasRunning || reason != null) {
            KlashVpn.nativeOnStopped(reason);
        }
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE);
        } else {
            stopForeground(true);
        }
        stopSelf();
    }

    private String[] underlyingDnsServers()
    {
        try {
            ConnectivityManager cm = getSystemService(ConnectivityManager.class);
            Network network = cm.getActiveNetwork();
            LinkProperties props = network != null ? cm.getLinkProperties(network) : null;
            if (props == null) {
                return new String[0];
            }
            List<InetAddress> servers = props.getDnsServers();
            String[] out = new String[servers.size()];
            for (int i = 0; i < servers.size(); i++) {
                out[i] = servers.get(i).getHostAddress();
            }
            return out;
        } catch (Exception e) {
            Log.w(TAG, "cannot read the system DNS servers", e);
            return new String[0];
        }
    }

    private void goForeground()
    {
        NotificationManager nm = getSystemService(NotificationManager.class);
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(new NotificationChannel(
                CHANNEL_ID, "VPN status", NotificationManager.IMPORTANCE_LOW));
        }

        Intent open = new Intent(this, KlashActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent content = PendingIntent.getActivity(
            this, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Intent stop = new Intent(this, KlashVpnService.class).setAction(ACTION_STOP);
        PendingIntent stopIntent = PendingIntent.getService(
            this, 1, stop, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Notification.Builder nb = Build.VERSION.SDK_INT >= 26
            ? new Notification.Builder(this, CHANNEL_ID)
            : new Notification.Builder(this);
        Notification notification = nb
            .setContentTitle("Klash")
            .setContentText("Routing traffic through the proxy")
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(content)
            .setOngoing(true)
            .addAction(new Notification.Action.Builder(null, "Disconnect", stopIntent).build())
            .build();

        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, notification,
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        } else {
            startForeground(NOTIFICATION_ID, notification);
        }
    }
}

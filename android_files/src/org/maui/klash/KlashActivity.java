// SPDX-License-Identifier: GPL-3.0-or-later
package org.maui.klash;

import android.content.Intent;
import android.content.pm.PackageManager;

import org.qtproject.qt.android.bindings.QtActivity;

// QtActivity with two additions: it forwards the result of the system VPN
// consent dialog (started by KlashVpn.startVpn) and of the notification
// permission prompt back to KlashVpn.
public class KlashActivity extends QtActivity
{
    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data)
    {
        if (requestCode == KlashVpn.REQUEST_VPN_CONSENT) {
            KlashVpn.onConsentResult(this, resultCode == RESULT_OK);
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults)
    {
        if (requestCode == KlashVpn.REQUEST_POST_NOTIFICATIONS) {
            KlashVpn.onPermissionResult(this,
                                        grantResults.length > 0
                                        && grantResults[0] == PackageManager.PERMISSION_GRANTED);
            return;
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later
package org.maui.klash;

import android.content.Intent;

import org.qtproject.qt.android.bindings.QtActivity;

// QtActivity with one addition: it forwards the result of the system VPN
// consent dialog (started by KlashVpn.start) back to KlashVpn.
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
}

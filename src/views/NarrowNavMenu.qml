/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// The head bar's navigation menu button, shown only in the narrow layout,
// where the sidebar has given way to it. Every page puts it at the left of
// its head bar, so the rule lives here once.
NavMenuButton
{
    visible: !root.isWide

    onNavigate: (index) => root.openPage(index)
}

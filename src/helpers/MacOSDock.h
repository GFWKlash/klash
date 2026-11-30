/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

class QWindow;

// The app's place in the macOS Dock (docs/UX.md §2.6).
namespace MacOSDock
{
// While the window is closed the app leaves the Dock and the app switcher
// and lives in the tray icon alone; showing the window again brings it
// back. The tray icon has to be there for that, so only call it when one
// is shown.
void hideWhileClosed(QWindow *window);

// Whether the app is in the Dock right now (for checks).
bool visible();
}

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

class QWindow;

// Opening the app again on macOS (docs/UX.md §2.6).
namespace MacOSReopen
{
// From then on, opening the app again brings the window back. A bundled
// app gets that as a request to the process already running rather than a
// second one starting up, and Qt only activates the app for it: a window
// that is closed or hidden stays so, with the app back in the Dock and
// nothing to show for it.
void showWindowOnReopen(QWindow *window);
}

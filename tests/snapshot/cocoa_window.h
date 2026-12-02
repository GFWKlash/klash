/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

class QString;
class QWindow;

// What the macOS window system made of a window: whether it got the
// system title bar with its buttons. The window has to be shown.
void logWindowFrame(QWindow *window);

// Do what the window's close button and its minimize button do. The
// window has to have the system title bar for them to be there.
void pressCloseButton(QWindow *window);
void pressMinimizeButton(QWindow *window);

// Saves the window as it stands on screen, title bar included, which
// grabWindow() leaves out. Needs the screen recording permission for
// whoever runs this program; without it the image comes out empty.
void captureWindowFrame(QWindow *window, const QString &path);

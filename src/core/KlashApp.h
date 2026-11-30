/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

class QQmlEngine;
class QWindow;

// Bootstrap shared by every entry point (desktop, mobile, snapshot
// harness) so they cannot drift apart.
namespace KlashApp
{
// Points the core at KlashPaths::coreHome(); call once QCoreApplication
// exists and the organization / application names are set
void initializeCore();

// Registers the org.maui.klash QML module (singletons and model types)
void registerQmlTypes();

// Brings the main window back and to the front: shown again when closed
// or hidden, restored when minimized, and activated. Every way of getting
// at the window from outside it comes through here: the tray, another
// launch of the app, the app being opened again.
void showWindow(QWindow *window);

// Asks before the core is stopped, through the main window's dialog
// (ConfirmDialog, opened by its requestStopCore()). A closed or hidden
// window is brought back first (showWindow): out of the way, it may be
// out of the macOS Dock too, and anything the app shows instead is left
// behind other windows. Returns false when there is no window to ask in.
bool askStopCore(QWindow *window);

// Snapshot hook: KLASH_SNAPSHOT_THEME=dark applies a dark palette. Offscreen
// there is no colour scheme to go by, so this moves what follows the palette:
// the semantic tokens and the custom mobile controls.
void applySnapshotTheme();
}

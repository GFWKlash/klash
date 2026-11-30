/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

class QQmlEngine;

// Bootstrap shared by every entry point (desktop, mobile, snapshot
// harness) so they cannot drift apart.
namespace KlashApp
{
// Points the core at KlashPaths::coreHome(); call once QCoreApplication
// exists and the organization / application names are set
void initializeCore();

// Registers the org.maui.klash QML module (singletons and model types)
void registerQmlTypes();

// Snapshot hook: KLASH_SNAPSHOT_THEME=dark applies a dark palette. Offscreen
// there is no colour scheme to go by, so this moves what follows the palette:
// the semantic tokens and the custom mobile controls.
void applySnapshotTheme();
}

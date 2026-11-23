/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QString>

namespace KlashPaths
{
// Root of everything Klash stores: profiles, their index and the core's
// home dir. On iOS this is the App Group container shared with the
// Network Extension, which runs the core and must read the profiles;
// elsewhere the app data location.
QString dataDir();

inline QString coreHome()
{
    return dataDir() + QStringLiteral("/core");
}

inline QString profilesDir()
{
    return dataDir() + QStringLiteral("/profiles");
}
}

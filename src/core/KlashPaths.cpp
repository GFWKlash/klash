/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashPaths.h"

#include <QtGlobal>

#if !defined(Q_OS_IOS)
#include <QStandardPaths>

QString KlashPaths::dataDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
}
#endif
// iOS: KlashPaths_ios.mm

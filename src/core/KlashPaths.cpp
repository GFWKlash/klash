/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashPaths.h"

#include <QtGlobal>

#if !defined(Q_OS_IOS)
#include <QDir>
#include <QStandardPaths>

QString KlashPaths::dataDir()
{
    // The snapshot harness points the whole store at a scratch dir with
    // KLASH_DATA_DIR, so importing a profile for a screenshot never adds it
    // to the real store. The app itself leaves the variable unset.
    const QByteArray redirect = qgetenv("KLASH_DATA_DIR");
    if (!redirect.isEmpty()) {
        return QDir::cleanPath(QString::fromLocal8Bit(redirect));
    }
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
}
#endif
// iOS: KlashPaths_ios.mm

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashPaths.h"

#include <QStandardPaths>

#import <Foundation/Foundation.h>

#include "KlashIos.h"

QString KlashPaths::dataDir()
{
    NSURL *url = [[NSFileManager defaultManager]
        containerURLForSecurityApplicationGroupIdentifier:@KLASH_IOS_APP_GROUP];
    if (url) {
        return QString::fromNSString(url.path);
    }
    // Unsigned / simulator builds without the entitlement: no extension
    // either, so the private container is fine
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
}

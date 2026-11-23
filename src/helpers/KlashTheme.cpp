/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashTheme.h"

#include <QFontDatabase>
#include <QGuiApplication>
#include <QPalette>
#include <QSettings>

KlashTheme::KlashTheme(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_reducedMotion = settings.value(QStringLiteral("gui/reducedMotion"), false).toBool();

    // Re-evaluate the semantic colors when the platform palette flips
    // between light and dark (paletteChanged() itself is deprecated in Qt6)
    qGuiApp->installEventFilter(this);
}

bool KlashTheme::eventFilter(QObject *watched, QEvent *event)
{
    if (watched == qGuiApp && event->type() == QEvent::ApplicationPaletteChange)
        Q_EMIT paletteChanged();

    return QObject::eventFilter(watched, event);
}

KlashTheme *KlashTheme::instance()
{
    static KlashTheme theme;
    return &theme;
}

bool KlashTheme::isDarkPalette()
{
    return QGuiApplication::palette().color(QPalette::Window).lightness() < 128;
}

bool KlashTheme::reducedMotion() const
{
    return m_reducedMotion;
}

void KlashTheme::setReducedMotion(bool reduced)
{
    if (m_reducedMotion == reduced)
        return;

    m_reducedMotion = reduced;
    QSettings settings;
    settings.setValue(QStringLiteral("gui/reducedMotion"), reduced);
    Q_EMIT reducedMotionChanged();
}

QString KlashTheme::systemFixedFontFamily() const
{
    return QFontDatabase::systemFont(QFontDatabase::FixedFont).family();
}

QColor KlashTheme::successColor() const
{
    // Darker shades on light palettes and lighter ones on dark palettes so
    // both dot fills and badge text keep contrast in either theme
    return isDarkPalette() ? QColor(0x81, 0xc7, 0x84) : QColor(0x2e, 0x7d, 0x32);
}

QColor KlashTheme::warningColor() const
{
    return isDarkPalette() ? QColor(0xff, 0xb7, 0x4d) : QColor(0xb2, 0x6a, 0x00);
}

QColor KlashTheme::errorColor() const
{
    return isDarkPalette() ? QColor(0xef, 0x53, 0x50) : QColor(0xc6, 0x28, 0x28);
}

QColor KlashTheme::unknownColor() const
{
    return isDarkPalette() ? QColor(0x9e, 0x9e, 0x9e) : QColor(0x75, 0x75, 0x75);
}

QColor KlashTheme::interactiveColor() const
{
    return isDarkPalette() ? QColor(0x64, 0xb5, 0xf6) : QColor(0x1d, 0x99, 0xf3);
}

QColor KlashTheme::delayColor(int delay) const
{
    // 0 = never tested, negative = the last test failed
    if (delay == 0)
        return unknownColor();
    if (delay < 0)
        return errorColor();
    if (delay < 200)
        return successColor();
    if (delay < 500)
        return warningColor();
    return errorColor();
}

QString KlashTheme::formatBytes(qint64 bytes) const
{
    if (bytes < 1024)
        return QString::number(bytes) + QStringLiteral(" B");

    static const char *units[] = {"KB", "MB", "GB", "TB"};
    double value = bytes / 1024.0;
    int unit = 0;

    while (value >= 1024.0 && unit < 3)
    {
        value /= 1024.0;
        unit++;
    }

    // One decimal below MB, two from MB up (matches the previous QML output)
    return QString::number(value, 'f', unit < 2 ? 1 : 2)
           + QStringLiteral(" ") + QLatin1String(units[unit]);
}

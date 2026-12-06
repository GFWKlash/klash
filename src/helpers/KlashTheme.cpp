/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "KlashTheme.h"

#include <QClipboard>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QPalette>
#include <QSettings>
#include <QStyleHints>

KlashTheme::KlashTheme(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_reducedMotion = settings.value(QStringLiteral("gui/reducedMotion"), false).toBool();

    // Re-evaluate the semantic colors when the platform flips between
    // light and dark (paletteChanged() itself is deprecated in Qt6)
    qGuiApp->installEventFilter(this);
    // MauiKit picks its light or dark theme from the colour scheme, so the
    // tokens follow the same signal and cannot end up mixed with it
    connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged,
            this, &KlashTheme::paletteChanged);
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
    const Qt::ColorScheme scheme = QGuiApplication::styleHints()->colorScheme();
    if (scheme != Qt::ColorScheme::Unknown)
        return scheme == Qt::ColorScheme::Dark;

    // No scheme reported: go by the palette as before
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

// The two shades of every role are picked against the darkest surface of
// their theme, the head bar (#d6d9dd light, #2d3139 dark): each keeps at
// least 4.5:1 there, so the color works as text on any surface, the head
// bar and the cards included. Darker shades on light palettes and lighter
// ones on dark palettes.

QColor KlashTheme::successColor() const
{
    return isDarkPalette() ? QColor(0x81, 0xc7, 0x84) : QColor(0x1f, 0x64, 0x24);
}

QColor KlashTheme::warningColor() const
{
    return isDarkPalette() ? QColor(0xff, 0xb7, 0x4d) : QColor(0x8a, 0x52, 0x00);
}

QColor KlashTheme::errorColor() const
{
    return isDarkPalette() ? QColor(0xf2, 0x8b, 0x82) : QColor(0xb7, 0x1c, 0x1c);
}

QColor KlashTheme::unknownColor() const
{
    return isDarkPalette() ? QColor(0x9e, 0x9e, 0x9e) : QColor(0x5c, 0x5c, 0x5c);
}

QColor KlashTheme::interactiveColor() const
{
    // Dark enough in the light theme to carry white and to stand off the
    // window as a selection fill; light in the dark theme, where it carries
    // dark ink instead
    return isDarkPalette() ? QColor(0x64, 0xb5, 0xf6) : QColor(0x15, 0x65, 0xc0);
}

QColor KlashTheme::textOnInteractive() const
{
    return isDarkPalette() ? QColor(0x1b, 0x1b, 0x1c) : QColor(0xff, 0xff, 0xff);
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

void KlashTheme::copyToClipboard(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QColor>
#include <QObject>
#include <QEvent>

// Shared design tokens for the desktop and mobile UIs (docs/UX.md §6):
// semantic status colors that adapt to a light/dark palette, the shared
// byte formatter, the system fixed-pitch font and the reduced-motion
// preference. Registered as a QML singleton so QML never hardcodes hex
// values or font names.
class KlashTheme : public QObject
{
    Q_OBJECT

    // Motion budget (UX §6.5): non-essential UI transitions gate on this
    Q_PROPERTY(bool reducedMotion READ reducedMotion WRITE setReducedMotion NOTIFY reducedMotionChanged)
    // Semantic status colors (UX §6.1); re-evaluated when the palette flips
    Q_PROPERTY(QColor successColor READ successColor NOTIFY paletteChanged)
    Q_PROPERTY(QColor warningColor READ warningColor NOTIFY paletteChanged)
    Q_PROPERTY(QColor errorColor READ errorColor NOTIFY paletteChanged)
    Q_PROPERTY(QColor unknownColor READ unknownColor NOTIFY paletteChanged)
    // Interactive accent for tappable elements (UX §6.1); decorative uses
    // are forbidden so that color keeps signalling interactivity. The
    // desktop UI also hands it to MauiKit as its accent, so selection,
    // switches and focus rings share it
    Q_PROPERTY(QColor interactiveColor READ interactiveColor NOTIFY paletteChanged)
    // Label for text placed on interactiveColor: white on the dark accent
    // of the light theme, dark ink on the light one of the dark theme
    Q_PROPERTY(QColor textOnInteractive READ textOnInteractive NOTIFY paletteChanged)
    // System monospace font (UX §6.3), replaces hardcoded font names
    Q_PROPERTY(QString systemFixedFontFamily READ systemFixedFontFamily CONSTANT)

public:
    static KlashTheme *instance();

    bool reducedMotion() const;
    void setReducedMotion(bool reduced);
    QString systemFixedFontFamily() const;

    QColor successColor() const;
    QColor warningColor() const;
    QColor errorColor() const;
    QColor unknownColor() const;
    QColor interactiveColor() const;
    QColor textOnInteractive() const;

    // Delay badge color: <200ms success, <500ms warning, >=500ms or failed
    // (negative) error, never tested (0) unknown (UX §6.2)
    Q_INVOKABLE QColor delayColor(int delay) const;
    Q_INVOKABLE QString formatBytes(qint64 bytes) const;
    // QML has no clipboard of its own (UX §4.2 node menu)
    Q_INVOKABLE void copyToClipboard(const QString &text);

signals:
    void reducedMotionChanged();
    void paletteChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    explicit KlashTheme(QObject *parent = nullptr);
    static bool isDarkPalette();

    bool m_reducedMotion = false;
};

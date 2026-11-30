/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "cocoa_window.h"

#import <AppKit/NSButton.h>
#import <AppKit/NSWindow.h>

#include <QDebug>
#include <QGuiApplication>
#include <QtGui/qpa/qplatformnativeinterface.h>
#include <QProcess>
#include <QString>
#include <QWindow>

static NSWindow *nativeWindow(QWindow *window)
{
    return (__bridge NSWindow *)QGuiApplication::platformNativeInterface()
        ->nativeResourceForWindow("nswindow", window);
}

void logWindowFrame(QWindow *window)
{
    NSWindow *nsWindow = nativeWindow(window);
    if (!nsWindow) {
        qInfo() << "WINDOW FRAME: no native window";
        return;
    }
    const auto style = nsWindow.styleMask;
    const NSRect frame = nsWindow.frame;
    const NSRect content = [nsWindow contentRectForFrameRect:frame];
    // A button missing, hidden or out of the view hierarchy is not one
    const auto shown = [](NSWindow *w, NSWindowButton which) {
        NSButton *button = [w standardWindowButton:which];
        return button && !button.hidden && button.superview;
    };
    // The buttons together, in points from the window's top-left corner
    NSRect buttons = NSZeroRect;
    for (NSWindowButton which : {NSWindowCloseButton, NSWindowMiniaturizeButton, NSWindowZoomButton}) {
        NSButton *button = [nsWindow standardWindowButton:which];
        if (button && !button.hidden && button.superview) {
            buttons = NSUnionRect(buttons, [button.superview convertRect:button.frame toView:nil]);
        }
    }
    if (!NSEqualRects(buttons, NSZeroRect)) {
        // AppKit counts from the bottom
        buttons.origin.y = frame.size.height - (buttons.origin.y + buttons.size.height);
    }
    qInfo() << "WINDOW FRAME: titled =" << bool(style & NSWindowStyleMaskTitled)
            << "closable =" << bool(style & NSWindowStyleMaskClosable)
            << "miniaturizable =" << bool(style & NSWindowStyleMaskMiniaturizable)
            << "close button =" << shown(nsWindow, NSWindowCloseButton)
            << "minimize button =" << shown(nsWindow, NSWindowMiniaturizeButton)
            << "zoom button =" << shown(nsWindow, NSWindowZoomButton)
            << "title bar height =" << (frame.size.height - content.size.height)
            << "page under the title bar =" << bool(style & NSWindowStyleMaskFullSizeContentView)
            << "title bar transparent =" << nsWindow.titlebarAppearsTransparent
            << "title shown =" << (nsWindow.titleVisibility == NSWindowTitleVisible)
            << "buttons at x" << buttons.origin.x << ".." << NSMaxX(buttons)
            << "y" << buttons.origin.y << ".." << NSMaxY(buttons)
            << "title =" << QString::fromNSString(nsWindow.title);
}

void pressCloseButton(QWindow *window)
{
    [nativeWindow(window) performClose:nil];
}

void pressMinimizeButton(QWindow *window)
{
    [nativeWindow(window) performMiniaturize:nil];
}

void captureWindowFrame(QWindow *window, const QString &path)
{
    // winId() is the window number on macOS
    QProcess capture;
    capture.start(QStringLiteral("screencapture"), {QStringLiteral("-x"), QStringLiteral("-o"),
                                                     QStringLiteral("-l%1").arg(window->winId()), path});
    capture.waitForFinished(5000);
    qInfo() << "WINDOW CAPTURE:" << path << "exit =" << capture.exitCode();
}

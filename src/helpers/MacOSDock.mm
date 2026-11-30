/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "MacOSDock.h"

#import <AppKit/NSApplication.h>
#import <AppKit/NSImage.h>

#include <QEvent>
#include <QGuiApplication>
#include <QObject>
#include <QTimer>
#include <QWindow>

namespace
{
// An app's presence follows its activation policy: a regular app has a
// Dock icon and a menu bar, an accessory one has only the windows it
// shows. The policy here follows the main window's.
class DockPresence : public QObject
{
public:
    explicit DockPresence(QWindow *window)
        : QObject(window)
    {
        window->installEventFilter(this);
    }

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        switch (event->type()) {
        case QEvent::Show:
            // Before the window handles the event, so that an activation
            // asked for right after showing comes from a regular app
            setInDock(true);
            break;
        case QEvent::Hide:
        case QEvent::Close:
            // Decided once the window has settled rather than now: it may
            // be shown again within the same transition
            QTimer::singleShot(0, this, &DockPresence::followWindow);
            break;
        default:
            break;
        }
        return QObject::eventFilter(watched, event);
    }

private:
    void followWindow()
    {
        // A minimized window stays in the Dock, so it is still "visible"
        // here, which is what keeps the app there with it
        setInDock(qobject_cast<QWindow *>(parent())->isVisible());
    }

    static void setInDock(bool inDock)
    {
        const auto policy = inDock ? NSApplicationActivationPolicyRegular
                                   : NSApplicationActivationPolicyAccessory;
        if ([NSApp activationPolicy] == policy) {
            return;
        }
        [NSApp setActivationPolicy:policy];
        if (inDock) {
            // The Dock tile is made anew on the way back, and starts out
            // with the icon the system has on file for the app, which can
            // be the generic one rather than the bundle's. The app's own
            // (the bundle's) is set again, and once more in a moment as the
            // tile may not be there at the same instant as the policy
            setAppIconAgain();
            QTimer::singleShot(300, qApp, []() { setAppIconAgain(); });
        }
    }

    static void setAppIconAgain()
    {
        // A copy, as setting the very same image may well count as no change
        NSImage *icon = [[NSApp applicationIconImage] copy];
        if (icon) {
            [NSApp setApplicationIconImage:icon];
            [icon release];
        }
    }
};
}

void MacOSDock::hideWhileClosed(QWindow *window)
{
    new DockPresence(window);
}

bool MacOSDock::visible()
{
    // 0 is the regular policy, and what a missing NSApplication reports
    return [NSApp activationPolicy] != NSApplicationActivationPolicyAccessory;
}

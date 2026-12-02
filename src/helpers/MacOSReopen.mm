/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "MacOSReopen.h"

#import <AppKit/NSApplication.h>
#include <objc/runtime.h>

#include <QWindow>

#include "KlashApp.h"

namespace
{
QWindow *g_window = nullptr;
}

void MacOSReopen::showWindowOnReopen(QWindow *window)
{
    g_window = window;
    // The request goes to the application delegate, which is Qt's. What Qt
    // does for it is kept, and the window is brought back after that.
    id delegate = NSApp.delegate;
    if (!delegate) {
        return;
    }
    Class delegateClass = object_getClass(delegate);
    const SEL selector = @selector(applicationShouldHandleReopen:hasVisibleWindows:);
    Method method = class_getInstanceMethod(delegateClass, selector);
    // The implementation in effect, also when the class only inherits it
    const auto original = method ? (BOOL (*)(id, SEL, NSApplication *, BOOL))method_getImplementation(method)
                                 : nullptr;
    const IMP withWindow = imp_implementationWithBlock(^BOOL(id self, NSApplication *application, BOOL hasVisibleWindows) {
        const bool keep = original ? original(self, selector, application, hasVisibleWindows) : YES;
        KlashApp::showWindow(g_window);
        return keep;
    });
    if (method) {
        // Adding fails when the class has the method itself, which is when it is replaced instead
        if (!class_addMethod(delegateClass, selector, withWindow, method_getTypeEncoding(method))) {
            method_setImplementation(method, withWindow);
        }
    } else {
        // Not handled at all then: the system's own reopening is left on
        class_addMethod(delegateClass, selector, withWindow, "B@:@B");
    }
}

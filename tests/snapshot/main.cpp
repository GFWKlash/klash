/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/*
 * Offscreen snapshot harness: renders the real QML UI and grabs it to a PNG
 * without needing a desktop session or screen-recording permissions.
 *
 * Usage: klash_snapshot <output.png> [startup-ms] [page] [group] [dataTab] [width] [height]
 *
 * Profiles, the core home and QSettings go to a scratch dir under the temp
 * location, so importing a profile for a screenshot never adds it to the
 * real store and the window size never overwrites the saved one.
 *
 * Offscreen renders with the software renderer and a generic platform
 * theme: no shadows, dialog buttons ordered the other way round, and Tab
 * reaching every control. Judge those on the real window system
 * (KLASH_SNAPSHOT_PLATFORM=cocoa), where the window needs to be active
 * for KLASH_SNAPSHOT_KEY to reach anything.
 *
 * Environment:
 *   KLASH_SNAPSHOT_IMPORT_FILE, KLASH_SNAPSHOT_IMPORT_URL   seed profiles
 *   KLASH_SNAPSHOT_PROXY=1        apply the OS proxy once the core is up
 *   KLASH_SNAPSHOT_THEME=dark     render the dark theme (light otherwise)
 *   KLASH_SNAPSHOT_CORE=stopped   leave the core stopped; =failed fails its start
 *   KLASH_SNAPSHOT_ROUNDTRIP=1    leave the page and come back before the grab
 *   KLASH_SNAPSHOT_RESIZE=WIDTHxHEIGHT@MS[,...]  resize the window at those times
 *   KLASH_SNAPSHOT_ICONS=NAME[,NAME...]  show those theme icons, to pick icons with
 *   KLASH_SNAPSHOT_CALL=MS:METHOD[,...]  call methods on the window at those times;
 *                                 NAME.METHOD calls that method on that child
 *   KLASH_SNAPSHOT_KEY=MS:KEY[,...]  press that key in the window at that time
 *   KLASH_SNAPSHOT_HOVER=MS:X,Y[;...]  move the pointer to that point, without pressing
 *   KLASH_SNAPSHOT_DRAG=MS:NAME:X1,Y1-X2,Y2  drag in the window; reports the handlers of NAME
 *   KLASH_SNAPSHOT_DOCK=1 (macOS)  use the close and minimize buttons, logging the Dock state
 *   KLASH_SNAPSHOT_TRAY_STOP=1     close the window, then ask to stop the core as the tray menu does
 *   KLASH_SNAPSHOT_PLATFORM=NAME   another windowing platform than offscreen
 *   KLASH_SNAPSHOT_CAPTURE=PATH (macOS, cocoa)  also save the window with its title bar
 *   KLASH_SNAPSHOT_ITEMS=1 (cocoa) list the item tree's top levels with their geometry;
 *                                 =2 everything in the window's top-left corner
 *   KLASH_SNAPSHOT_OPEN_PAGE=MS:PAGE   open that page at that time
 *   KLASH_SNAPSHOT_REAL_DATA=1    use the real store instead of the scratch one
 */

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>
#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QIcon>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QMetaEnum>
#include <QStandardPaths>
#include <QSettings>
#include <QStyleHints>
#include <QDebug>
#include <QQmlEngine>
#include <QQuickStyle>

#include <functional>

#include <KLocalizedContext>
#include <KLocalizedString>
#include <mauiapp.h>

#include "KlashApp.h"
#include "KlashCore.h"
#include "ProfileController.h"

#ifdef Q_OS_MACOS
#include "MacOSDock.h"
#include "cocoa_window.h"
#endif


int main(int argc, char *argv[])
{
    // The same controls as the app. It gets MauiKit's style as a side
    // effect of creating MauiKit's app object before any QML is loaded;
    // here that object only appears once the QML asks for it, too late for
    // Qt to change the style, so ask for it explicitly.
    QQuickStyle::setStyle(QStringLiteral("org.mauikit.style"));

    // Offscreen, unless KLASH_SNAPSHOT_PLATFORM names another one for a
    // check that needs the real window system
    if (qgetenv("KLASH_SNAPSHOT_PLATFORM").isEmpty())
        qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    // Offscreen no windowing session provides the platform's interface font,
    // which would leave the app on a smaller default one: every size derived
    // from the font, the grid unit included, would differ from what a
    // desktop session shows
    app.setFont(QFontDatabase::systemFont(QFontDatabase::GeneralFont));
    // Same organization / application names as the real app
    QGuiApplication::setOrganizationName("Maui");
    QGuiApplication::setApplicationName("klash");
    KLocalizedString::setApplicationDomain("klash");

    if (qgetenv("KLASH_SNAPSHOT_REAL_DATA") != "1") {
        const QString scratch = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
                + QStringLiteral("/klash-snapshot");
        qputenv("KLASH_DATA_DIR", QFile::encodeName(scratch + QStringLiteral("/data")));
        // The INI format keeps the window geometry and the GUI preferences
        // out of the platform's real settings too
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                           scratch + QStringLiteral("/settings"));
    }

    // Touch MauiKit from C++ just as main.cpp does: on Windows PE/COFF,
    // import libraries are only linked when a symbol is referenced, and
    // libMauiKit4 must be loaded in the process for Maui.* QML types to
    // register.
    MauiApp::instance()->setIconName(QStringLiteral("qrc:/assets/logo.png"));

    const QString outputPath = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QStringLiteral("/tmp/klash_snapshot.png");
    const int startupMs = argc > 2 ? QString::fromLocal8Bit(argv[2]).toInt() : 3500;
    // Navigate to a page before grabbing (0 = Home, 1 = Proxies, ...)
    const int page = argc > 3 ? QString::fromLocal8Bit(argv[3]).toInt() : 0;

    // Same core home setup as the real app
    KlashApp::initializeCore();
    // The dark palette goes in before the QML resolves its colors
    KlashApp::applySnapshotTheme();

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
#ifdef KLASH_QML_IMPORT_DIR
        engine.addImportPath(QStringLiteral(KLASH_QML_IMPORT_DIR));
#endif
    KlashApp::registerQmlTypes();
    // As the app does, before the window is created
    KlashApp::disableClientSideDecorations(engine);

    // page < 0 loads a page directly to surface its own compile errors
    const QUrl directUrl = page == -1 ? QUrl(QStringLiteral("qrc:/views/ProxiesPage.qml"))
                                      : page == -2 ? QUrl(QStringLiteral("qrc:/views/HomePage.qml"))
                                      : page == -3 ? QUrl(QStringLiteral("qrc:/views/DesktopSidebar.qml"))
                                                   : QUrl();
    if (directUrl.isValid()) {
        engine.load(directUrl);
    } else {
        engine.load(QUrl(QStringLiteral("qrc:/main.qml")));
    }
    if (engine.rootObjects().isEmpty()) {
        qWarning() << "failed to load main.qml";
        return 1;
    }

    // Offscreen there is no windowing session and so no colour scheme: the
    // theme would stay in its fallback palette instead of the light or dark
    // definition a desktop session gets. applySnapshotTheme() has moved the
    // palette-bound parts. MauiKit's style type is a QML property, so that
    // one is switched through a snippet evaluated in the engine after its
    // style singleton exists.
    const bool dark = qgetenv("KLASH_SNAPSHOT_THEME") == "dark";
    QQmlComponent themeSwitch(&engine);
    themeSwitch.setData("import QtQuick\n"
                        "import org.mauikit.controls as Maui\n"
                        "QtObject { Component.onCompleted: Maui.Style.styleType = Maui.Style."
                        + QByteArray(dark ? "Dark" : "Light") + " }\n",
                        QUrl());
    themeSwitch.create();

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    // Optional window size override (argv[6] width, argv[7] height) to
    // exercise the narrow-window layouts
    const int grabWidth = argc > 6 ? QString::fromLocal8Bit(argv[6]).toInt() : 1100;
    const int grabHeight = argc > 7 ? QString::fromLocal8Bit(argv[7]).toInt() : 720;
    window->resize(grabWidth, grabHeight);

    // KLASH_SNAPSHOT_RESIZE=<width>x<height>@<ms>[,...] resizes the window
    // at those times, so the grab shows a layout that has been through
    // other window widths first. An entry at 0 ms is the starting size.
    for (const QByteArray &step : qgetenv("KLASH_SNAPSHOT_RESIZE").split(',')) {
        const int xAt = step.indexOf('x');
        const int atAt = step.lastIndexOf('@');
        if (xAt > 0 && atAt > xAt) {
            QTimer::singleShot(step.mid(atAt + 1).toInt(), [window,
                                                            w = step.left(xAt).toInt(),
                                                            h = step.mid(xAt + 1, atAt - xAt - 1).toInt()]() {
                window->resize(w, h);
            });
        }
    }

    // KLASH_SNAPSHOT_ICONS=<name>[,<name>...] covers the window with those
    // theme icons, each as the sidebar draws it and in its original colours
    // next to its name: to pick icons with. Names the bundled theme lacks
    // are reported on the console.
    const QByteArray iconNames = qgetenv("KLASH_SNAPSHOT_ICONS");
    if (!iconNames.isEmpty()) {
        for (const QByteArray &name : iconNames.split(',')) {
            qInfo().noquote() << "ICON" << name
                              << (QIcon::hasThemeIcon(name) ? "in theme" : "NOT IN THEME");
        }
        QByteArray iconList = iconNames;
        iconList.replace(',', "\",\"");
        QQmlComponent gallery(&engine);
        gallery.setData("import QtQuick\n"
                        "import QtQuick.Controls\n"
                        "import QtQuick.Layouts\n"
                        "import org.kde.kirigami as Kirigami\n"
                        "Rectangle {\n"
                        "    color: \"#f5f7f9\"\n"
                        "    anchors.fill: parent\n"
                        "    Flow {\n"
                        "        anchors.fill: parent\n"
                        "        anchors.margins: 16\n"
                        "        spacing: 12\n"
                        "        Repeater {\n"
                        "            model: [\"" + iconList + "\"]\n"
                        "            delegate: Rectangle {\n"
                        "                width: 180\n"
                        "                height: 64\n"
                        "                radius: 6\n"
                        "                color: \"#ffffff\"\n"
                        "                RowLayout {\n"
                        "                    anchors.fill: parent\n"
                        "                    anchors.margins: 8\n"
                        "                    spacing: 14\n"
                        "                    Kirigami.Icon {\n"
                        "                        source: modelData\n"
                        "                        isMask: true\n"
                        "                        color: \"#31363b\"\n"
                        "                        Layout.preferredWidth: 22\n"
                        "                        Layout.preferredHeight: 22\n"
                        "                    }\n"
                        "                    Kirigami.Icon {\n"
                        "                        source: modelData\n"
                        "                        Layout.preferredWidth: 32\n"
                        "                        Layout.preferredHeight: 32\n"
                        "                    }\n"
                        "                    Label {\n"
                        "                        Layout.fillWidth: true\n"
                        "                        font.pixelSize: 12\n"
                        "                        elide: Text.ElideRight\n"
                        "                        text: modelData\n"
                        "                    }\n"
                        "                }\n"
                        "            }\n"
                        "        }\n"
                        "    }\n"
                        "}\n",
                        QUrl());
        if (auto *galleryItem = qobject_cast<QQuickItem *>(gallery.create()))
            galleryItem->setParentItem(window->contentItem());
    }

    // KLASH_SNAPSHOT_OPEN_PAGE=<ms>:<page> opens that page at that time,
    // to lay a page out while it is hidden and show it afterwards
    const QByteArray openPage = qgetenv("KLASH_SNAPSHOT_OPEN_PAGE");
    const int colonAt = openPage.indexOf(':');
    if (colonAt > 0) {
        QTimer::singleShot(openPage.left(colonAt).toInt(), [window, target = openPage.mid(colonAt + 1).toInt()]() {
            QMetaObject::invokeMethod(window, "openPage",
                                      Q_ARG(QVariant, target),
                                      Q_ARG(QVariant, QString()));
        });
    }

    // KLASH_SNAPSHOT_CALL=<ms>:<method>[,...] calls methods on the window at
    // those times, to bring a dialog up before the grab and answer it. A
    // call written <objectName>.<method> goes to that child of the window
    for (const QByteArray &call : qgetenv("KLASH_SNAPSHOT_CALL").split(',')) {
        const int callColon = call.indexOf(':');
        if (callColon <= 0) {
            continue;
        }
        QTimer::singleShot(call.left(callColon).toInt(), [window, target = call.mid(callColon + 1)]() {
            const int dotAt = target.indexOf('.');
            QObject *object = dotAt > 0 ? window->findChild<QObject *>(QString::fromLatin1(target.left(dotAt)))
                                        : window;
            const bool called = object && QMetaObject::invokeMethod(object, target.mid(dotAt + 1));
            qInfo() << "CALL" << target << (called ? "ok" : "FAILED");
        });
    }

    // KLASH_SNAPSHOT_KEY=<ms>:<key>[,...] presses that key in the window at
    // that time (Qt key names, such as Key_Return), to answer a dialog the
    // way the keyboard would
    for (const QByteArray &key : qgetenv("KLASH_SNAPSHOT_KEY").split(',')) {
        const int keyColon = key.indexOf(':');
        if (keyColon <= 0) {
            continue;
        }
        QTimer::singleShot(key.left(keyColon).toInt(), window, [window, &app, name = key.mid(keyColon + 1)]() {
            const int code = QMetaEnum::fromType<Qt::Key>().keyToValue(name.constData());
            if (code < 0) {
                qWarning() << "KEY: unknown key" << name;
                return;
            }
            QKeyEvent press(QEvent::KeyPress, code, Qt::NoModifier);
            QKeyEvent release(QEvent::KeyRelease, code, Qt::NoModifier);
            QCoreApplication::sendEvent(window, &press);
            QCoreApplication::sendEvent(window, &release);
            const QObject *focused = QGuiApplication::focusObject();
            qInfo() << "KEY" << name << "focus object:" << (focused ? focused->metaObject()->className() : "none")
                    << focused->property("text").toString()
                    // Which controls Tab reaches differs per platform and,
                    // on macOS, with the system's keyboard navigation setting
                    << "tab focus behavior:" << app.styleHints()->tabFocusBehavior();
        });
    }

    // KLASH_SNAPSHOT_HOVER=<ms>:<x>,<y>[;...] moves the pointer to that
    // point in the window at that time, without pressing: what a control
    // looks like under a resting pointer. The point is in window
    // coordinates.
    for (const QByteArray &hover : qgetenv("KLASH_SNAPSHOT_HOVER").split(';'))
    {
        const QList<QByteArray> parts = hover.split(':');
        const QList<QByteArray> point = parts.value(1).split(',');
        if (parts.size() == 2 && point.size() == 2)
        {
            QTimer::singleShot(parts.first().toInt(), window, [window,
                                                               at = QPointF(point.first().toDouble(), point.last().toDouble())]() {
                QMouseEvent move(QEvent::MouseMove, at, at, at, Qt::NoButton, Qt::NoButton, Qt::NoModifier);
                QCoreApplication::sendEvent(window, &move);
                qInfo() << "HOVER at" << at;
            });
        }
    }

    // KLASH_SNAPSHOT_DRAG=<ms>:<name>:<x1>,<y1>-<x2>,<y2> presses in the
    // window at that time and drags to the second point, logging after
    // each step whether the handlers of the child item called <name> are
    // active: a drag handler that took the gesture went so. The points are
    // in window coordinates.
    {
        const QList<QByteArray> parts = qgetenv("KLASH_SNAPSHOT_DRAG").split(':');
        const QList<QByteArray> from = parts.value(2).split('-').first().split(',');
        const QList<QByteArray> to = parts.value(2).split('-').last().split(',');
        if (parts.size() == 3 && from.size() == 2 && to.size() == 2) {
            QTimer::singleShot(parts.first().toInt(), window, [window, name = parts.at(1),
                                                               from = QPointF(from.first().toDouble(), from.last().toDouble()),
                                                               to = QPointF(to.first().toDouble(), to.last().toDouble())]() {
                QObject *item = window->findChild<QObject *>(QString::fromLatin1(name));
                if (!item) {
                    qWarning() << "DRAG: no item called" << name;
                    return;
                }
                // The handlers' active state after each step of the gesture
                const QList<QObject *> handlers = item->findChildren<QObject *>();
                QStringList activity;
                const auto sample = [&activity, handlers]() {
                    QStringList states;
                    for (QObject *handler : handlers) {
                        const QVariant active = handler->property("active");
                        if (active.isValid()) {
                            states << QString::fromLatin1(handler->metaObject()->className()) + (active.toBool() ? ":active" : ":idle");
                        }
                    }
                    activity << states.join(QLatin1Char(' '));
                };
                const auto mouse = [window](QEvent::Type type, const QPointF &at, Qt::MouseButton buttons) {
                    QMouseEvent event(type, at, at, at, Qt::LeftButton, buttons, Qt::NoModifier);
                    QCoreApplication::sendEvent(window, &event);
                };
                mouse(QEvent::MouseButtonPress, from, Qt::LeftButton);
                sample();
                for (int step = 1; step <= 5; ++step) {
                    mouse(QEvent::MouseMove, from + (to - from) * (step / 5.0), Qt::LeftButton);
                    sample();
                }
                mouse(QEvent::MouseButtonRelease, to, Qt::NoButton);
                sample();
                qInfo().noquote() << "DRAG" << name << "after press, each move, release:" << activity.join(QStringLiteral(" | "));
            });
        }
    }

#ifdef Q_OS_MACOS
    // KLASH_SNAPSHOT_DOCK=1 exercises the Dock behaviour on the real window
    // system (see MacOSDock): the window is closed by its close button,
    // shown again and minimized by its minimize button, logging the app's
    // presence in the Dock after each. Those buttons need the system title
    // bar, so the cocoa platform; offscreen the window is closed directly
    // and minimizing is skipped
    if (qgetenv("KLASH_SNAPSHOT_DOCK") == "1") {
        app.setQuitOnLastWindowClosed(false);
        MacOSDock::hideWhileClosed(window);
        const bool cocoa = QGuiApplication::platformName() == "cocoa";
        QTimer::singleShot(4000, window, [window, cocoa]() {
            if (cocoa) {
                pressCloseButton(window);
            } else {
                window->close();
            }
        });
        QTimer::singleShot(4500, window, [window]() {
            qInfo() << "DOCK after close: in Dock =" << MacOSDock::visible() << "window visible =" << window->isVisible();
        });
        // As showing the window from the tray does
        QTimer::singleShot(5000, window, [window]() {
            window->show();
            window->raise();
            window->requestActivate();
        });
        QTimer::singleShot(5500, window, [window]() {
            qInfo() << "DOCK after show: in Dock =" << MacOSDock::visible() << "active window =" << window->isActive();
        });
        if (cocoa) {
            QTimer::singleShot(6000, window, [window]() { pressMinimizeButton(window); });
            // The minimized state is only reported once the animation into
            // the Dock has run its course
            QTimer::singleShot(8300, window, [window]() {
                qInfo() << "DOCK after minimize: in Dock =" << MacOSDock::visible()
                        << "window visible =" << window->isVisible()
                        << "minimized =" << bool(window->windowStates() & Qt::WindowMinimized);
                window->showNormal();
            });
        }
    }
#endif

    // KLASH_SNAPSHOT_TRAY_STOP=1 runs what the tray menu's "Stop core" runs
    // (KlashApp::askStopCore) once the window has been closed at 4 s, so
    // the grab shows whether the window came back with the question
    if (qgetenv("KLASH_SNAPSHOT_TRAY_STOP") == "1") {
        app.setQuitOnLastWindowClosed(false);
#ifdef Q_OS_MACOS
        MacOSDock::hideWhileClosed(window);
#endif
        QTimer::singleShot(4000, window, [window]() { window->close(); });
        QTimer::singleShot(6000, window, [window]() {
            const bool asked = KlashApp::askStopCore(window);
            const QObject *dialog = window->findChild<QObject *>("stopCoreDialog");
            qInfo() << "TRAY STOP: asked =" << asked << "window visible =" << window->isVisible()
                    << "dialog open =" << (dialog && dialog->property("visible").toBool());
        });
#ifdef Q_OS_MACOS
        QTimer::singleShot(6500, window, [window]() {
            qInfo() << "TRAY STOP after: in Dock =" << MacOSDock::visible() << "active window =" << window->isActive();
        });
#endif
    }

    // KLASH_SNAPSHOT_CORE=stopped leaves the core stopped and =failed makes
    // its start fail, to render the stopped and error states
    const QByteArray coreState = qgetenv("KLASH_SNAPSHOT_CORE");
    if (coreState == "failed") {
        KlashCore::instance()->setConfigOverride(QStringLiteral("/nonexistent/klash-snapshot.yaml"));
    }
    if (coreState != "stopped") {
        KlashCore::instance()->startCore();
    }

    // E2E helpers: import a profile once the core is up, to exercise the
    // real hot-switch path (activate() -> clashUpdateConfig)
    QTimer::singleShot(2500, []() {
        const QByteArray importFile = qgetenv("KLASH_SNAPSHOT_IMPORT_FILE");
        if (!importFile.isEmpty()) {
            ProfileController::instance()->importFromFile(
                QString::fromLocal8Bit(importFile), QStringLiteral("Imported File"));
        }
        const QByteArray importUrl = qgetenv("KLASH_SNAPSHOT_IMPORT_URL");
        if (!importUrl.isEmpty()) {
            ProfileController::instance()->importFromUrl(
                QString::fromLocal8Bit(importUrl), QStringLiteral("Imported URL"));
        }
    });

    if (argc > 5) {
        window->setProperty("initialDataTab", QString::fromLocal8Bit(argv[5]).toInt());
    }
    // E2E helper: apply the OS proxy settings once the core is up
    if (qgetenv("KLASH_SNAPSHOT_PROXY") == "1") {
        QTimer::singleShot(3500, []() {
            ProfileController::instance(); // ensure singletons exist
            const bool ok = KlashCore::instance()->applySystemProxy();
            qDebug() << "[snapshot] applySystemProxy:" << ok
                     << "mixedPort:" << KlashCore::instance()->mixedPort();
        });
    }

    if (page > 0) {
        // Optional group name drills into the proxies page member list
        const QString group = argc > 4 ? QString::fromLocal8Bit(argv[4]) : QString();
        QMetaObject::invokeMethod(window, "openPage",
                                  Q_ARG(QVariant, page),
                                  Q_ARG(QVariant, group));
    }

    // KLASH_SNAPSHOT_ROUNDTRIP=1: leave the page for the next one at 5 s and
    // come back a second later, so the grab shows whether a page kept its
    // state across the navigation
    if (page >= 0 && qgetenv("KLASH_SNAPSHOT_ROUNDTRIP") == "1") {
        QTimer::singleShot(5000, [window, page]() {
            QMetaObject::invokeMethod(window, "openPage",
                                      Q_ARG(QVariant, (page + 1) % 5),
                                      Q_ARG(QVariant, QString()));
            QTimer::singleShot(1000, [window, page]() {
                QMetaObject::invokeMethod(window, "openPage",
                                          Q_ARG(QVariant, page),
                                          Q_ARG(QVariant, QString()));
            });
        });
    }
    Q_UNUSED(page)

    QTimer::singleShot(startupMs, [window, outputPath]() {
        qInfo() << "STATE at grab: core running =" << KlashCore::instance()->coreRunning();
        qInfo() << "WINDOW FLAGS: frameless ="
                << bool(window->flags() & Qt::FramelessWindowHint) << "frame margins =" << window->frameMargins();
#ifdef Q_OS_MACOS
        // On the real window system only: offscreen there is no frame to
        // report, and grabWindow() leaves it out either way
        if (QGuiApplication::platformName() == "cocoa") {
            logWindowFrame(window);
            // The items that take presses in and around the top-left corner,
            // bar the likes of full-page lists, and whichever of any size
            // lies on the point the window is dragged from (KLASH_SNAPSHOT_
            // DRAG): to see that nothing sits on the window buttons but
            // what is meant to. The buttons take 80x32 points there.
            const QRectF buttonBand(0, 0, 80, 32);
            const QRectF around(0, 0, 200, 60);
            const QPointF dragPoint(90, 16);
            const std::function<void(QQuickItem *)> listControls = [&](QQuickItem *item) {
                for (QQuickItem *child : item->childItems()) {
                    const QRectF scene = child->mapRectToScene(QRectF(0, 0, child->width(), child->height()));
                    const bool takesPresses = child->isVisible() && child->acceptedMouseButtons() != Qt::NoButton;
                    if (takesPresses && ((child->height() <= 100 && scene.intersects(around)) || scene.contains(dragPoint))) {
                        qInfo().noquote() << "  item taking presses:"
                                          << (scene.intersects(buttonBand) ? "ON the window buttons" : "")
                                          << (scene.contains(dragPoint) ? "under them" : "")
                                          << child->metaObject()->className() << child->objectName()
                                          << "x" << int(scene.x()) << ".." << int(scene.right())
                                          << "y" << int(scene.y()) << ".." << int(scene.bottom());
                    }
                    listControls(child);
                }
            };
            listControls(window->contentItem());
            // KLASH_SNAPSHOT_ITEMS=1 also lists the item tree's first
            // levels with their geometry, =2 everything in the top-left corner
            if (!qgetenv("KLASH_SNAPSHOT_ITEMS").isEmpty()) {
                const std::function<void(QQuickItem *, int)> listItems = [&](QQuickItem *item, int depth) {
                    const QRectF scene = item->mapRectToScene(QRectF(0, 0, item->width(), item->height()));
                    qInfo().noquote() << QString(depth * 2, QChar(' ')) << item->metaObject()->className()
                                      << (item->objectName().isEmpty() ? QString() : '"' + item->objectName() + '"')
                                      << "x" << int(scene.x()) << "y" << int(scene.y())
                                      << "size" << int(item->width()) << "x" << int(item->height())
                                      << (item->isVisible() ? QString() : "hidden");
                    // KLASH_SNAPSHOT_ITEMS=2 goes deeper, for what sits in the top-left corner
                    const bool deep = qgetenv("KLASH_SNAPSHOT_ITEMS") == "2";
                    if (depth < (deep ? 20 : 4)) {
                        for (QQuickItem *child : item->childItems()) {
                            if (!deep || child->mapRectToScene(QRectF(0, 0, child->width(), child->height())).intersects(QRectF(0, 0, 260, 60)))
                                listItems(child, depth + 1);
                        }
                    }
                };
                listItems(window->contentItem(), 0);
            }
            const QByteArray capturePath = qgetenv("KLASH_SNAPSHOT_CAPTURE");
            if (!capturePath.isEmpty()) {
                captureWindowFrame(window, QString::fromLocal8Bit(capturePath));
            }
        }
#endif
        const QImage image = window->grabWindow();
        if (image.save(outputPath)) {
            qDebug() << "snapshot saved:" << outputPath << image.size();
        } else {
            qWarning() << "snapshot save failed";
        }
        QCoreApplication::exit(0);
    });

    return app.exec();
}

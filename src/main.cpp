#include <QCommandLineParser>
#include <QDate>
#include <QDir>
#include <QIcon>
#include <QLockFile>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQuickWindow>
#include <QStandardPaths>

#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QtQml/QQmlEngine>
#include <QTimer>
#include <QDebug>

#ifdef Q_OS_MACOS
#include "MacOSDock.h"
#include "MacOSReopen.h"
#endif

#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

#ifdef Q_OS_ANDROID
#include <QGuiApplication>
#include <mauiandroid.h>
#else
#include <QApplication>
#include <QSystemTrayIcon>
#include <QMenu>
#endif

#include <mauiapp.h>

#include <KLocalizedString>
#include <KLocalizedContext>

#include "../klash_version.h"

#include <KlashApp.h>
#include <KlashCore.h>
#include <ProfileController.h>

#define KLASH_URI "org.maui.klash"

#ifdef Q_OS_WIN
// Klash.exe is built without a console of its own, so double-clicking it
// opens none. Started from a terminal, this attaches the terminal's, and
// the warnings show up there as they do on the other systems; --version and
// --help are written there too. A stream the caller sent to a file or a
// pipe is left where it was sent.
static void writeToConsole(FILE *stream, DWORD which)
{
    const DWORD type = GetFileType(GetStdHandle(which));
    if (type != FILE_TYPE_DISK && type != FILE_TYPE_PIPE) {
        freopen("CONOUT$", "w", stream);
    }
}

// From a terminal, the closing of the terminal, a Ctrl+C and the logoff
// and shutdown of the system reach this process as console events. The
// close, the logoff and the shutdown end the process when the handler
// returns, and the handling they get by default ends it at once: the core
// stops halfway, and the system proxy is left pointing at a port that is
// about to have no listener. They become an ordinary quit instead, which
// stops the core and puts the proxy back, and most of the few seconds the
// system allows the handler is given to the quit. A Ctrl+C the console
// hands to every process attached to it, so it arrives even when another
// command of the terminal is the one being interrupted: the app lives in
// the tray, where its end is asked for, and is left alone. The record the
// proxy helper keeps makes even a hard end of the process recoverable at
// the next start.
static BOOL WINAPI handleConsoleCtrl(DWORD type)
{
    if (type == CTRL_C_EVENT || type == CTRL_BREAK_EVENT) {
        return QCoreApplication::instance() ? TRUE : FALSE;
    }
    if (QCoreApplication *app = QCoreApplication::instance()) {
        QMetaObject::invokeMethod(app, "quit", Qt::QueuedConnection);
        // The process ends when this returns: the quit is given most of
        // the few seconds the system allows for it, the core and the
        // proxy usually being done well within
        Sleep(4000);
        return TRUE;
    }
    return FALSE; // Before the app exists, the default ends the process
}
#endif

int main(int argc, char *argv[])
{
#ifdef Q_OS_WIN
    if (AttachConsole(ATTACH_PARENT_PROCESS)) {
        writeToConsole(stdout, STD_OUTPUT_HANDLE);
        writeToConsole(stderr, STD_ERROR_HANDLE);
    }
    SetConsoleCtrlHandler(handleConsoleCtrl, TRUE);
#endif

#ifdef Q_OS_ANDROID
    QGuiApplication app(argc, argv);
    // TODO(M8): runtime permissions handling with the Qt6 Android APIs
#else
    QApplication app(argc, argv);
#endif

    app.setOrganizationName("Maui");
    // The identity is settled before anything reads or writes settings:
    // the core is initialised below, and its constructor reads the
    // preferences and undoes a proxy a crashed session left on, so
    // QSettings has to have its final scope by then. Without this, the
    // reads at startup land in the empty name's scope and see none of
    // what was written once the name was set. KAboutData sets the same
    // two values again later, from the about data.
    app.setOrganizationDomain(KLASH_URI);
    app.setApplicationName("klash");
    const QIcon logo(":/assets/logo.png");
#ifndef Q_OS_MACOS
    // On macOS the app bundle's icon is the app's (docs/UX.md §2.6): set,
    // this one would take its place in the Dock
    app.setWindowIcon(logo);
#endif

    // Creates MauiKit's app object. Among other things that selects
    // MauiKit's controls style, which Qt only accepts before any QML has
    // been loaded: this has to stay ahead of the engine below
    MauiApp::instance()->setIconName("qrc:/assets/logo.png");

    // The core is owned by the first process; further instances wake the
    // running one instead of exiting silently (docs/UX.md §2.6)
    QLockFile lockFile(QDir::temp().absoluteFilePath("klash.lock"));
    lockFile.setStaleLockTime(0);
    if (!lockFile.tryLock(100)) {
        qDebug() << "[Klash] Another instance is already running, waking it up";
        QLocalSocket socket;
        socket.connectToServer(QStringLiteral("klash.show"));
        if (socket.waitForConnected(200)) {
            socket.write("show\n");
            socket.waitForBytesWritten(200);
        }
        return 0;
    }

    KLocalizedString::setApplicationDomain("klash");

    // The core must be initialised before anything reads its state
    KlashApp::initializeCore();
    const QString qClashVersionString = QStringLiteral("mihomo ") + KlashCore::instance()->coreVersion();

    KAboutData about(QStringLiteral("klash"), i18n("Klash"), KLASH_VERSION_STRING, i18n("A Clash frontend."), KAboutLicense::LGPL_V3, i18n("© 2021-%1 Maui Development Team", QString::number(QDate::currentDate().year())), QString(GIT_BRANCH) + "/" + QString(GIT_COMMIT_HASH));
    about.addAuthor(i18n("GFWK"), i18n("Developer"), QStringLiteral("gofuwako@gmail.com"));
    about.setHomepage("https://mauikit.org");
    about.setProductName("maui/klash");
    about.setBugAddress("https://github.com/GFWKlash/klash/issues");
    about.setOrganizationDomain(KLASH_URI);
    about.setProgramLogo(logo);
    about.setOtherText(qClashVersionString);

    KAboutData::setApplicationData(about);

    QCommandLineParser parser;

    about.setupCommandLine(&parser);
    parser.process(app);

    about.processCommandLine(&parser);
    const QStringList args = parser.positionalArguments();

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
#ifdef KLASH_QML_IMPORT_DIR
    engine.addImportPath(QStringLiteral(KLASH_QML_IMPORT_DIR));
#endif
    KlashApp::registerQmlTypes();

    // Daemonize the backend and notifier
#if defined(Q_OS_ANDROID) || defined(Q_OS_IOS)
    // TODO(M8): On Android we may need a service
#else
    // The main window once the QML has loaded, null before that
    const auto mainWindow = [&engine]() -> QQuickWindow * {
        const auto roots = engine.rootObjects();
        return roots.isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(roots.first());
    };

    // Systray menu
    QMenu *menu = new QMenu;
    auto *core = KlashCore::instance();

    // The window comes and goes from here too (docs/UX.md §2.6): with it
    // closed the app may be out of the macOS Dock, the tray being the one
    // place left to reach it
    auto toggleWindow = menu->addAction(i18n("Show window"));
    QObject::connect(toggleWindow, &QAction::triggered, menu, [mainWindow]() {
        QQuickWindow *window = mainWindow();
        if (!window) {
            return;
        }
        if (window->isVisible()) {
            window->hide();
        } else {
            KlashApp::showWindow(window);
        }
    });
    const auto updateToggleWindow = [toggleWindow, mainWindow]() {
        const QQuickWindow *window = mainWindow();
        toggleWindow->setText(window && window->isVisible() ? i18n("Hide window") : i18n("Show window"));
    };
    // Read afresh each time the menu opens: the window changes on its own
    QObject::connect(menu, &QMenu::aboutToShow, menu, updateToggleWindow);
    updateToggleWindow();
    menu->addSeparator();

    // The same question as the window's Stop button, asked by the window
    // (KlashApp::askStopCore brings it back for that if it is out of the
    // way)
    auto toggleClashCore = menu->addAction(QIcon(":/assets/logo.png"), i18n("Start core"));
    QObject::connect(toggleClashCore, &QAction::triggered, core, [core, mainWindow]() {
        if (!core->coreRunning()) {
            core->startCore();
        } else if (!KlashApp::askStopCore(mainWindow())) {
            // No window to ask in
            core->stopCore();
        }
    });
    auto updateToggleText = [toggleClashCore, core]() {
        toggleClashCore->setText(core->coreRunning() ? i18n("Stop core") : i18n("Start core"));
    };
    QObject::connect(core, &KlashCore::coreRunningChanged, toggleClashCore, updateToggleText);
    updateToggleText();

    // Profile submenu with quick switching
    auto *profiles = ProfileController::instance();
    // Icon names as the sidebar has them (see Nav.cpp for how they were
    // picked)
    QMenu *profileMenu = menu->addMenu(QIcon::fromTheme("document-import"), i18n("Profile"));
    auto rebuildProfileMenu = [profileMenu, profiles]() {
        profileMenu->clear();
        const QVariantList entries = profiles->profiles();
        if (entries.isEmpty()) {
            profileMenu->addAction(i18n("(no profiles)"))->setEnabled(false);
        }
        for (const QVariant &v : entries) {
            const QVariantMap p = v.toMap();
            const QString id = p.value(QStringLiteral("id")).toString();
            QAction *action = profileMenu->addAction(
                p.value(QStringLiteral("name")).toString());
            action->setCheckable(true);
            action->setChecked(id == profiles->activeProfile());
            QObject::connect(action, &QAction::triggered, profiles, [profiles, id]() {
                profiles->activate(id);
            });
        }
    };
    rebuildProfileMenu();
    QObject::connect(profiles, &ProfileController::profilesChanged,
                     profileMenu, rebuildProfileMenu);

    menu->addSeparator();

    // Mode submenu (docs/UX.md §2.6): mirrors mihomo's Global/Rule/Direct
    QMenu *modeMenu = menu->addMenu(QIcon::fromTheme("preferences-system"), i18n("Mode"));
    const QList<QPair<QAction *, int>> modeActions = {
        { modeMenu->addAction(i18n("Global")), 0 },
        { modeMenu->addAction(i18n("Rule")), 1 },
        { modeMenu->addAction(i18n("Direct")), 2 },
    };
    for (const auto &entry : modeActions) {
        entry.first->setCheckable(true);
        QObject::connect(entry.first, &QAction::triggered, core, [core, value = entry.second]() {
            core->setMode(value);
        });
    }
    auto updateModeActions = [core, modeActions]() {
        for (const auto &entry : modeActions) {
            entry.first->setChecked(core->mode() == entry.second);
        }
    };
    QObject::connect(core, &KlashCore::modeChanged, modeMenu, updateModeActions);
    updateModeActions();

    // System proxy toggle (ClashX semantics). Only where there is one to
    // set: elsewhere the item would do nothing when ticked
    if (core->systemProxySupported()) {
        auto systemProxyAction = menu->addAction(QIcon::fromTheme("preferences-system-network"), i18n("System proxy"));
        systemProxyAction->setCheckable(true);
        systemProxyAction->setChecked(core->systemProxyActive());
        QObject::connect(systemProxyAction, &QAction::triggered, core, [core]() {
            if (core->systemProxyActive()) {
                core->clearSystemProxy();
            } else {
                core->applySystemProxy();
            }
        });
        QObject::connect(core, &KlashCore::systemProxyActiveChanged, systemProxyAction, [core, systemProxyAction]() {
            systemProxyAction->setChecked(core->systemProxyActive());
        });
    }

    menu->addSeparator();
    menu->addAction(QIcon::fromTheme("application-exit"), i18n("Quit"), []() { qApp->quit(); });

    // Set systray
    QSystemTrayIcon systray;
    systray.setIcon(QIcon(":/assets/logo.png"));
    systray.setVisible(true);
    systray.setContextMenu(menu);

    // The tooltip follows the core state (color-coded icons are handled by
    // the status chip inside the app)
    auto updateTooltip = [core, &systray]() {
        systray.setToolTip(core->coreRunning() ? QStringLiteral("Klash - running")
                                               : QStringLiteral("Klash - stopped"));
    };
    QObject::connect(core, &KlashCore::coreRunningChanged, &systray, updateTooltip);
    updateTooltip();

    // A left click is left to Qt: it opens the menu, as with any other
    // status item of the system, and reports a Trigger on top, which is
    // not taken up here. The window comes and goes through the menu's
    // Show window, never unasked (docs/UX.md §2.6).

    // Keep running when the window is closed
    app.setQuitOnLastWindowClosed(false);

#ifdef Q_OS_MACOS
    // While the window is closed or hidden the app lives in the tray alone,
    // leaving the Dock and the app switcher as well and coming back with
    // the window. Only where there is a tray icon to be reached through.
    const bool trayShown = systray.isVisible() && QSystemTrayIcon::isSystemTrayAvailable();
    // The window exists once the QML has loaded below
    QTimer::singleShot(0, &app, [mainWindow, trayShown]() {
        QQuickWindow *window = mainWindow();
        if (!window) {
            return;
        }
        // Opening the app again (Finder, Spotlight) brings the window back.
        // A bundled app gets that as a request to this process, which
        // would otherwise only be put back in the Dock
        MacOSReopen::showWindowOnReopen(window);
        if (trayShown) {
            MacOSDock::hideWhileClosed(window);
        }
    });
#endif
#endif

    // Before the window is created
    KlashApp::disableClientSideDecorations(engine);

    const QUrl url("qrc:/main.qml");
    engine.load(url);

    // Single-instance wake channel: later launches send "show" and this
    // process raises its window (docs/UX.md §2.6)
    QLocalServer::removeServer(QStringLiteral("klash.show"));
    auto *wakeServer = new QLocalServer(&app);
    wakeServer->listen(QStringLiteral("klash.show"));
    QObject::connect(wakeServer, &QLocalServer::newConnection, wakeServer, [mainWindow, wakeServer]() {
        while (wakeServer->hasPendingConnections()) {
            QLocalSocket *conn = wakeServer->nextPendingConnection();
            conn->readAll();
            conn->deleteLater();
        }
        KlashApp::showWindow(mainWindow());
    });

    // Bring up the embedded core right away (unless disabled in settings);
    // KlashApp::initializeCore already pointed it at the active profile
    if (KlashCore::instance()->startCoreAtLaunch()) {
        KlashCore::instance()->startCore();
    }

    return app.exec();
}

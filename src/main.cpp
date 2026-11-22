#include <QCommandLineParser>
#include <QDate>
#include <QDir>
#include <QIcon>
#include <QLockFile>
#include <QStandardPaths>

#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QtQml/QQmlEngine>
#include <QDebug>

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

#include <clash.h>
#include <iostream>

#include <KlashCore.h>
#include <ProfileController.h>
#include <KlashTheme.h>
#include <Nav.h>
#include <ProxiesModel.h>
#include <ProxyGroupModel.h>
#include <ConnectionsModel.h>
#include <LogModel.h>
#include <RulesModel.h>
#include <StringSortFilterProxyModel.h>
#include <KlashRedirectLog.h>

#define KLASH_URI "org.maui.klash"

int main(int argc, char *argv[])
{
#ifdef Q_OS_ANDROID
    QGuiApplication app(argc, argv);
    // TODO(M8): runtime permissions handling with the Qt6 Android APIs
#else
    QApplication app(argc, argv);
#endif

    app.setOrganizationName("Maui");
    app.setWindowIcon(QIcon(":/assets/logo.png"));

    MauiApp::instance()->setIconName("qrc:/assets/logo.png");

    // The core is owned by the first process; further instances exit.
    QLockFile lockFile(QDir::temp().absoluteFilePath("klash.lock"));
    lockFile.setStaleLockTime(0);
    if (!lockFile.tryLock(100)) {
        qDebug() << "[Klash] Another instance is already running";
        return 0;
    }

    KLocalizedString::setApplicationDomain("klash");

    // Prepare core version for the About data
    char *clashVersionString = getClashVersion();
    QString qClashVersionString("clash ");
    qClashVersionString += clashVersionString;
    qDebug() << "[Clash] Core version" << clashVersionString;
    free(clashVersionString);

    KAboutData about(QStringLiteral("klash"), i18n("Klash"), KLASH_VERSION_STRING, i18n("A Clash frontend."), KAboutLicense::LGPL_V3, i18n("© 2021-%1 Maui Development Team", QString::number(QDate::currentDate().year())), QString(GIT_BRANCH) + "/" + QString(GIT_COMMIT_HASH));
    about.addAuthor(i18n("GFWK"), i18n("Developer"), QStringLiteral("gofuwako@gmail.com"));
    about.setHomepage("https://mauikit.org");
    about.setProductName("maui/klash");
    about.setBugAddress("https://github.com/GFWKlash/klash/issues");
    about.setOrganizationDomain(KLASH_URI);
    about.setProgramLogo(app.windowIcon());
    about.setOtherText(qClashVersionString);

    KAboutData::setApplicationData(about);

    QCommandLineParser parser;

    about.setupCommandLine(&parser);
    parser.process(app);

    about.processCommandLine(&parser);
    const QStringList args = parser.positionalArguments();

    // Redirect core logs into the Qt logging categories
    KlashRedirectLog logRedirector;
    logRedirector.enableRedirect();

    // Isolate the core home dir inside the app data location, then set the
    // config file path (must happen before KlashCore reads it)
    const QString coreHome = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/core";
    QDir().mkpath(coreHome);
    setClashHomeDir(coreHome.toUtf8().data());
    initClashCore();

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
#ifdef KLASH_QML_IMPORT_DIR
    engine.addImportPath(QStringLiteral(KLASH_QML_IMPORT_DIR));
#endif
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashCore", KlashCore::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Profiles", ProfileController::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Logs", LogModel::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "Nav", Nav::instance());
    qmlRegisterSingletonInstance(KLASH_URI, 1, 0, "KlashTheme", KlashTheme::instance());
    qmlRegisterType<ProxiesModel>(KLASH_URI, 1, 0, "ProxiesModel");
    qmlRegisterType<ProxyGroupModel>(KLASH_URI, 1, 0, "ProxyGroupModel");
    qmlRegisterType<ConnectionsModel>(KLASH_URI, 1, 0, "ConnectionsModel");
    qmlRegisterType<RulesModel>(KLASH_URI, 1, 0, "RulesModel");
    qmlRegisterType<StringSortFilterProxyModel>(KLASH_URI, 1, 0, "SortFilterProxyModel");

    // Daemonize the backend and notifier
#if defined(Q_OS_ANDROID) || defined(Q_OS_IOS)
    // TODO(M8): On Android we may need a service
#else
    // Systray menu
    QMenu *menu = new QMenu;
    auto *core = KlashCore::instance();

    auto toggleClashCore = menu->addAction(QIcon(":/assets/logo.png"), i18n("Run Clash core"));
    QObject::connect(toggleClashCore, &QAction::triggered, core, [core]() {
        if (core->coreRunning()) {
            core->stopCore();
        } else {
            core->startCore();
        }
    });
    auto updateToggleText = [toggleClashCore, core]() {
        toggleClashCore->setText(core->coreRunning() ? i18n("Stop Clash core") : i18n("Run Clash core"));
    };
    QObject::connect(core, &KlashCore::coreRunningChanged, toggleClashCore, updateToggleText);
    updateToggleText();

    // Profile submenu with quick switching
    auto *profiles = ProfileController::instance();
    QMenu *profileMenu = menu->addMenu(QIcon::fromTheme("document-preview"), i18n("Profile"));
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
    menu->addAction(QIcon::fromTheme("application-exit"), i18n("Quit"), []() { qApp->quit(); });

    // Set systray
    QSystemTrayIcon systray;
    systray.setToolTip("Klash");
    systray.setIcon(QIcon(":/assets/logo.png"));
    systray.setVisible(true);
    systray.setContextMenu(menu);

    // Keep running when the window is closed
    app.setQuitOnLastWindowClosed(false);
#endif

    const QUrl url("qrc:/main.qml");
    engine.load(url);

    // Bring up the embedded core right away (unless disabled in settings),
    // loading the active profile when one exists
    KlashCore::instance()->setConfigOverride(ProfileController::instance()->activeProfilePath());
    if (KlashCore::instance()->startCoreAtLaunch()) {
        KlashCore::instance()->startCore();
    }

    return app.exec();
}

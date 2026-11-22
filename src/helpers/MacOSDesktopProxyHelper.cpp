/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "MacOSDesktopProxyHelper.h"

#include <QProcess>

namespace
{
bool runNetworkSetup(const QStringList &arguments)
{
    return QProcess::execute(QStringLiteral("networksetup"), arguments) == 0;
}
} // namespace

QStringList MacOSDesktopProxyHelper::networkServices() const
{
    QProcess process;
    process.start(QStringLiteral("networksetup"), {QStringLiteral("-listallnetworkservices")});
    process.waitForFinished(5000);
    QStringList services;
    const QString output = QString::fromUtf8(process.readAllStandardOutput());
    // The first line is a legend ("An asterisk (*) denotes ..."); skip it
    const QStringList lines = output.split(QLatin1Char('\n'));
    for (int i = 1; i < lines.size(); ++i) {
        QString service = lines.at(i).trimmed();
        if (service.isEmpty()) {
            continue;
        }
        if (service.startsWith(QLatin1Char('*'))) {
            continue; // disabled service
        }
        services.append(service);
    }
    return services;
}

bool MacOSDesktopProxyHelper::runForAllServices(const QStringList &arguments) const
{
    const QStringList services = networkServices();
    bool allOk = !services.isEmpty();
    for (const QString &service : services) {
        // arguments start with the networksetup verb; the service name is
        // its first operand (e.g. -setwebproxy <service> <host> <port>)
        QStringList args = arguments;
        args.insert(1, service);
        allOk = runNetworkSetup(args) && allOk;
    }
    return allOk;
}

bool MacOSDesktopProxyHelper::startSystemProxy(int port)
{
    const QString host = QStringLiteral("127.0.0.1");
    const QString portString = QString::number(port);

    bool ok = true;
    ok = runForAllServices({QStringLiteral("-setwebproxy"), host, portString}) && ok;
    ok = runForAllServices({QStringLiteral("-setsecurewebproxy"), host, portString}) && ok;
    ok = runForAllServices({QStringLiteral("-setsocksfirewallproxy"), host, portString}) && ok;
    return ok;
}

bool MacOSDesktopProxyHelper::stopSystemProxy()
{
    bool ok = true;
    ok = runForAllServices({QStringLiteral("-setwebproxystate"), QStringLiteral("off")}) && ok;
    ok = runForAllServices({QStringLiteral("-setsecurewebproxystate"), QStringLiteral("off")}) && ok;
    ok = runForAllServices({QStringLiteral("-setsocksfirewallproxystate"), QStringLiteral("off")}) && ok;
    return ok;
}

bool MacOSDesktopProxyHelper::resetSystemProxy()
{
    return stopSystemProxy();
}

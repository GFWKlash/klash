/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "UnixDesktopProxyHelper.h"

#include <QProcess>

namespace
{
bool runCommand(const QString &program, const QStringList &arguments)
{
    return QProcess::execute(program, arguments) == 0;
}

bool commandExists(const QString &program)
{
    return QProcess::execute(QStringLiteral("which"), {program}) == 0;
}
} // namespace

QStringList UnixDesktopProxyHelper::desktopEnvironments() const
{
    QStringList environments;
    if (commandExists(QStringLiteral("gsettings"))) {
        environments.append(QStringLiteral("gnome"));
    }
    if (commandExists(QStringLiteral("kwriteconfig6")) || commandExists(QStringLiteral("kwriteconfig5"))) {
        environments.append(QStringLiteral("kde"));
    }
    return environments;
}

bool UnixDesktopProxyHelper::startSystemProxy(int port)
{
    const QString host = QStringLiteral("127.0.0.1");
    const QString portString = QString::number(port);
    bool ok = true;

    if (commandExists(QStringLiteral("gsettings"))) {
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy"),
                         QStringLiteral("mode"), QStringLiteral("manual")}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.http"),
                         QStringLiteral("host"), host}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.http"),
                         QStringLiteral("port"), portString}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.https"),
                         QStringLiteral("host"), host}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.https"),
                         QStringLiteral("port"), portString}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.socks"),
                         QStringLiteral("host"), host}) && ok;
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy.socks"),
                         QStringLiteral("port"), portString}) && ok;
    }

    const QString kwrite = commandExists(QStringLiteral("kwriteconfig6"))
        ? QStringLiteral("kwriteconfig6")
        : (commandExists(QStringLiteral("kwriteconfig5")) ? QStringLiteral("kwriteconfig5") : QString());
    if (!kwrite.isEmpty()) {
        ok = runCommand(kwrite, {QStringLiteral("--file"), QStringLiteral("kioslaverc"),
                                 QStringLiteral("--group"), QStringLiteral("Proxy Settings"),
                                 QStringLiteral("--key"), QStringLiteral("ProxyType"), QStringLiteral("1")}) && ok;
        ok = runCommand(kwrite, {QStringLiteral("--file"), QStringLiteral("kioslaverc"),
                                 QStringLiteral("--group"), QStringLiteral("Proxy Settings"),
                                 QStringLiteral("--key"), QStringLiteral("httpProxy"),
                                 QStringLiteral("http://") + host + QStringLiteral(" ") + portString}) && ok;
    }

    return ok;
}

bool UnixDesktopProxyHelper::stopSystemProxy()
{
    bool ok = true;

    if (commandExists(QStringLiteral("gsettings"))) {
        ok = runCommand(QStringLiteral("gsettings"),
                        {QStringLiteral("set"), QStringLiteral("org.gnome.system.proxy"),
                         QStringLiteral("mode"), QStringLiteral("none")}) && ok;
    }

    const QString kwrite = commandExists(QStringLiteral("kwriteconfig6"))
        ? QStringLiteral("kwriteconfig6")
        : (commandExists(QStringLiteral("kwriteconfig5")) ? QStringLiteral("kwriteconfig5") : QString());
    if (!kwrite.isEmpty()) {
        ok = runCommand(kwrite, {QStringLiteral("--file"), QStringLiteral("kioslaverc"),
                                 QStringLiteral("--group"), QStringLiteral("Proxy Settings"),
                                 QStringLiteral("--key"), QStringLiteral("ProxyType"), QStringLiteral("0")}) && ok;
    }

    return ok;
}

bool UnixDesktopProxyHelper::resetSystemProxy()
{
    return stopSystemProxy();
}

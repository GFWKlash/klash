/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "WindowsDesktopProxyHelper.h"

#include <QDebug>
#include <QSettings>

#include <qt_windows.h>
#include <wininet.h>

namespace
{
// What is left out of the proxy: this machine, and the private networks,
// which are reached directly whatever the rules would do with them.
// <local> is Windows' own token for the names that have no dot in them;
// ::1 is the loopback of the other family, and 169.254.* is what a
// machine gives itself when no network answers.
const wchar_t *const BYPASS =
        L"localhost;127.*;::1;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;"
        L"172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;"
        L"192.168.*;169.254.*;<local>";

// What was there before Klash's proxy went on, kept in Klash's own
// settings so that a run after a crash, which finds nothing of Klash's
// in its process, can put it back as it was. The flags are the one to
// look for; with them go the server and the bypass.
const QLatin1String SAVED_FLAGS("systemproxy/leftoverFlags");
const QLatin1String SAVED_SERVER("systemproxy/leftoverServer");
const QLatin1String SAVED_BYPASS("systemproxy/leftoverBypass");
const QLatin1String SAVED_GROUP("systemproxy");

// The settings of the LAN connection, as WinINet keeps them
struct LanProxy
{
    DWORD flags = 0;
    QString server;
    QString bypass;
};

// The characters of a string, for as long as it lives. An empty string is
// a string too, and clears the setting; a null one has no characters to
// point at, and is given those of an empty one.
const wchar_t *wideChars(const QString &string)
{
    // utf16() gives the characters as unsigned shorts, terminated by a
    // null, which is what wchar_t is on Windows
    const ushort *characters = string.utf16();
    return characters ? reinterpret_cast<const wchar_t *>(characters) : L"";
}

// A string WinINet handed out, in memory of its own allocating: taken
// over, and the memory given back
QString takeString(LPWSTR &value)
{
    const QString string = value ? QString::fromWCharArray(value) : QString();
    if (value) {
        GlobalFree(value);
        value = nullptr;
    }
    return string;
}

bool readLan(LanProxy *proxy)
{
    // The flags as the Internet Options show them, which is what is to be
    // put back. Systems older than Internet Explorer 8 have no such flags
    // and refuse the first of these; they get asked again for the others.
    DWORD error = 0;
    for (DWORD flagOption : {DWORD(INTERNET_PER_CONN_FLAGS_UI), DWORD(INTERNET_PER_CONN_FLAGS)}) {
        INTERNET_PER_CONN_OPTIONW options[3] = {};
        options[0].dwOption = flagOption;
        options[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
        options[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;

        INTERNET_PER_CONN_OPTION_LISTW list = {};
        list.dwSize = sizeof(list);
        list.pszConnection = nullptr; // NULL names the LAN connection
        list.dwOptionCount = 3;
        list.pOptions = options;

        DWORD size = sizeof(list);
        const BOOL read = InternetQueryOptionW(nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION, &list, &size);
        // Taken before anything else is called, which would replace it
        error = GetLastError();
        if (read) {
            proxy->flags = options[0].Value.dwValue;
            proxy->server = takeString(options[1].Value.pszValue);
            proxy->bypass = takeString(options[2].Value.pszValue);
            return true;
        }
        // What was handed out before the refusal is not to be kept
        takeString(options[1].Value.pszValue);
        takeString(options[2].Value.pszValue);
    }
    qWarning() << "[Klash] Could not read the system proxy settings: error" << error;
    return false;
}
} // namespace

bool WinDesktopProxyHelper::setLan(quint32 flags, const wchar_t *server, const wchar_t *bypass)
{
    INTERNET_PER_CONN_OPTIONW options[3] = {};
    DWORD count = 0;
    options[count].dwOption = INTERNET_PER_CONN_FLAGS;
    options[count].Value.dwValue = flags;
    ++count;
    if (server) {
        options[count].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
        options[count].Value.pszValue = const_cast<LPWSTR>(server);
        ++count;
    }
    if (bypass) {
        options[count].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
        options[count].Value.pszValue = const_cast<LPWSTR>(bypass);
        ++count;
    }

    INTERNET_PER_CONN_OPTION_LISTW list = {};
    list.dwSize = sizeof(list);
    list.pszConnection = nullptr; // The LAN connection
    list.dwOptionCount = count;
    list.pOptions = options;

    if (!InternetSetOptionW(nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION, &list, sizeof(list))) {
        qWarning() << "[Klash] Could not set the system proxy: error" << GetLastError()
                   << "at option" << list.dwOptionError;
        return false;
    }
    // What is running is to take notice, as it is when the Options are
    // changed by hand; without this a browser keeps the proxy it started
    // with until it is started again
    InternetSetOptionW(nullptr, INTERNET_OPTION_SETTINGS_CHANGED, nullptr, 0);
    InternetSetOptionW(nullptr, INTERNET_OPTION_REFRESH, nullptr, 0);
    return true;
}

bool WinDesktopProxyHelper::startSystemProxy(int port)
{
    // Kept from the first call on: this comes again when the port changes,
    // with the proxy Klash's already
    if (!m_saved) {
        LanProxy previous;
        // What could not be put back is not changed
        if (!readLan(&previous)) {
            return false;
        }
        m_savedFlags = previous.flags;
        m_savedServer = previous.server;
        m_savedBypass = previous.bypass;
        m_saved = true;
        // Beyond this run as well: the next one is to put them back even
        // if this one dies with the proxy on. At once, a crash right
        // after this not being to lose the record.
        QSettings settings;
        settings.setValue(SAVED_FLAGS, m_savedFlags);
        settings.setValue(SAVED_SERVER, m_savedServer);
        settings.setValue(SAVED_BYPASS, m_savedBypass);
        settings.sync();
    }

    // A proxy server for every protocol, and no automatic detection nor
    // configuration script: those take precedence, and would leave the
    // settings pointing elsewhere than at the core
    const QString server = QStringLiteral("127.0.0.1:%1").arg(port);
    const QString bypass = QString::fromWCharArray(BYPASS);
    return setLan(PROXY_TYPE_DIRECT | PROXY_TYPE_PROXY, wideChars(server), wideChars(bypass));
}

bool WinDesktopProxyHelper::stopSystemProxy()
{
    if (m_saved) {
        const bool ok = setLan(m_savedFlags, wideChars(m_savedServer), wideChars(m_savedBypass));
        if (ok) {
            m_saved = false;
            // The record is of use no longer: nothing of Klash's is on
            QSettings settings;
            settings.remove(SAVED_GROUP);
        }
        return ok;
    }
    // Nothing of Klash's is pending in this process, so this is a proxy a
    // session that died left on. What was there before it went on is in
    // Klash's settings, and is put back as it was; the record goes, a
    // failure of the putting back keeping it for the next attempt.
    QSettings settings;
    const QVariant flags = settings.value(SAVED_FLAGS);
    if (flags.isValid()) {
        const QString server = settings.value(SAVED_SERVER).toString();
        const QString bypass = settings.value(SAVED_BYPASS).toString();
        const bool ok = setLan(flags.toUInt(), wideChars(server), wideChars(bypass));
        if (ok) {
            settings.remove(SAVED_GROUP);
        }
        return ok;
    }
    // Nothing of Klash's is pending, and there is no record either: a
    // proxy left by a session older than the record is, or none of
    // Klash's at all. What stands now is read first: only a proxy of this
    // machine is Klash's to switch off, and that is the form Klash writes
    // when it puts its own on; anything else may be the user's own, and
    // is left as it is, with success, there being nothing of Klash's left
    // to undo. What cannot be read cannot be judged either, and is
    // reported so, the flag keeping for a better day
    LanProxy current;
    if (!readLan(&current)) {
        return false;
    }
    if (!current.server.startsWith(QLatin1String("127.0.0.1:"))) {
        return true;
    }
    return setLan(PROXY_TYPE_DIRECT, nullptr, nullptr);
}

bool WinDesktopProxyHelper::resetSystemProxy()
{
    return stopSystemProxy();
}

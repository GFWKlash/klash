/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

// Application-menu button for the page head bars (docs/UX.md §2.2): the
// entries come from the Nav page registry instead of a per-page copy, so
// every view shows the same pages with the same mapping. Emits navigate()
// so the host can route it through its own navigation handler.
ToolButton
{
    id: control

    signal navigate(int index)

    hoverEnabled: true

    // The icon is drawn through Kirigami.Icon: QQC2 icon.name misses the
    // Maui-bundled Luv theme in some setups, Kirigami's loader does not
    contentItem: Kirigami.Icon
    {
        implicitWidth: Maui.Style.iconSizes.medium
        implicitHeight: Maui.Style.iconSizes.medium
        source: "application-menu"
        isMask: true
        color: control.hovered ? control.Maui.Theme.hoverColor : control.Maui.Theme.textColor
    }

    background: Rectangle
    {
        radius: Maui.Style.radiusV
        color: control.hovered ? control.Maui.Theme.hoverColor : "transparent"
    }

    Menu
    {
        id: _menu

        y: control.height

        Instantiator
        {
            model: Klash.Nav.pages

            delegate: MenuItem
            {
                required property var model
                required property int index

                checkable: true
                checked: index === Klash.Nav.currentPageIndex
                text: i18n(model.name)
                icon.name: model.icon
                onTriggered: control.navigate(index)
            }

            onObjectAdded: (index, object) => _menu.addItem(object)
            onObjectRemoved: (index, object) => _menu.removeItem(object)
        }
    }

    onClicked: _menu.open()
}

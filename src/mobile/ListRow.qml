/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl
import QtQuick.Layouts

// One row of an inset grouped list (the iOS Settings look, also fine on
// Material): consecutive rows form a single rounded card, separated by a
// hairline that starts at the text. Set first/last from the row's index.
//
// Every list on mobile uses this, so rows look the same on every page.
// Extra trailing content (a delay, a button) goes in as children.
ItemDelegate
{
    id: control

    property string title: ""
    property string subtitle: ""
    property bool first: true
    property bool last: true
    property bool titleBold: false
    property color titleColor: palette.windowText
    // Optional third line, e.g. a subscription's quota
    property string detail: ""
    property color detailColor: palette.windowText
    property bool showChevron: false
    // Trailing check in the accent color: the selected entry of a list
    property bool checkmark: false
    // Keep the check's space when unchecked, so trailing items line up
    // across rows
    property bool reserveCheckmark: false
    // Wrap the subtitle and the detail instead of eliding them, for rows
    // whose text must stay whole (a subscription's expiry date)
    property bool wrapText: false

    default property alias trailing: _trailing.data

    readonly property real _radius: 10

    // Card fill. iOS gives a white base on a gray page; Material's page
    // is almost white too, so there derive a fill a step off the page
    // (darker in light mode, lighter in dark) or the cards disappear
    readonly property color cardColor:
        Math.abs(palette.base.hslLightness - palette.window.hslLightness) > 0.04
            ? palette.base
            : palette.window.hslLightness < 0.5 ? Qt.lighter(palette.window, 1.5)
                                                : Qt.darker(palette.window, 1.05)

    implicitHeight: Math.max(56, _text.implicitHeight + 20)
    leftPadding: 16
    rightPadding: 14
    topPadding: 0
    bottomPadding: 0

    Accessible.name: title + (subtitle.length > 0 ? ", " + subtitle : "")

    background: Item
    {
        readonly property color fill: control.down ? Qt.darker(control.cardColor, 1.08)
                                                   : control.cardColor

        Rectangle
        {
            anchors.fill: parent
            radius: control._radius
            color: parent.fill
        }
        // Square off the corners that join the neighbouring rows
        Rectangle
        {
            visible: !control.first
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: control._radius
            color: parent.fill
        }
        Rectangle
        {
            visible: !control.last
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: control._radius
            color: parent.fill
        }
        Rectangle
        {
            visible: !control.last
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            anchors.leftMargin: control.leftPadding
            height: 0.5
            color: Qt.rgba(0.5, 0.5, 0.55, 0.35)
        }
    }

    contentItem: Item
    {
        implicitHeight: _text.implicitHeight

        ColumnLayout
        {
            id: _text

            anchors.left: parent.left
            anchors.right: _end.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label
            {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.weight: control.titleBold ? Font.DemiBold : Font.Normal
                color: control.titleColor
                text: control.title
            }

            Label
            {
                Layout.fillWidth: true
                visible: text.length > 0
                wrapMode: control.wrapText ? Text.Wrap : Text.NoWrap
                elide: control.wrapText ? Text.ElideNone : Text.ElideRight
                font.pointSize: 11
                // Secondary, but not below 4.5:1 with the ink the mobile
                // styles use on the card
                opacity: 0.68
                text: control.subtitle
            }

            Label
            {
                Layout.fillWidth: true
                visible: text.length > 0
                wrapMode: control.wrapText ? Text.Wrap : Text.NoWrap
                elide: control.wrapText ? Text.ElideNone : Text.ElideRight
                font.pointSize: 11
                color: control.detailColor
                opacity: control.detailColor === control.palette.windowText ? 0.68 : 1
                text: control.detail
            }
        }

        Row
        {
            id: _end

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Row
            {
                id: _trailing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
            }

            IconImage
            {
                visible: control.checkmark || control.reserveCheckmark
                opacity: control.checkmark ? 1 : 0
                anchors.verticalCenter: parent.verticalCenter
                source: "qrc:/org/maui/klash/mobile/icons/check.svg"
                sourceSize: Qt.size(18, 18)
                color: control.palette.accent
            }

            IconImage
            {
                visible: control.showChevron
                anchors.verticalCenter: parent.verticalCenter
                source: "qrc:/org/maui/klash/mobile/icons/chevron.svg"
                sourceSize: Qt.size(16, 16)
                color: control.palette.windowText
                // Faint, as a hint only, but still at least 3:1 as a
                // navigational sign
                opacity: 0.55
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui

import "views"

Maui.ApplicationWindow
{
    id: root
    title: "Klash"

    Maui.SideBarView
    {
        id: _sideBarView
        anchors.fill: parent

        sideBar.preferredWidth: Kirigami.Units.gridUnit
            * (Maui.Handy.isWindows ? 15 : 13)

        sideBarContent: DesktopSidebar
        {
            id: desktopSidebar
        }

        StackView
        {
            id: _stackView
            anchors.fill: parent
            initialItem: HomePage
            {
                id: mainView
                anchors.fill: parent
                Maui.Controls.showCSD: true

                headBar.leftContent: Maui.ToolButtonMenu
                {
                    icon.name: "application-menu"

                    MenuItem
                    {
                        text: i18n("Home")
                        icon.name: "home"
                        onTriggered:
                        {
                            _stackViewTitle.text = i18n("Home")
                        }
                    }

                    MenuItem
                    {
                        text: i18n("Data")
                        icon.name: "dashboard-show"
                        onTriggered:
                        {
                            _stackViewTitle.text = i18n("Data")
                        }
                    }

                    MenuItem
                    {
                        text: i18n("Settings")
                        icon.name: "settings-configure"
                        onTriggered:
                        {
                            _stackViewTitle.text = i18n("Settings")
                        }
                    }
                }

                headBar.rightContent: [
                    // TODO(M3): Run clash core button
                    // TODO(M5): Add profile button
                    // TODO(M5): Import profile button
                ]

                headBar.middleContent: RowLayout
                {
                    spacing: 2
                    Layout.fillWidth: true
                    Layout.maximumWidth: 500
                    Layout.minimumWidth: 0

                    RowLayout
                    {
                        Image {
                            sourceSize.height: Maui.Style.iconSizes.big
                            sourceSize.width: Maui.Style.iconSizes.big
                            source: "qrc:/assets/logo.png"
                        }

                        Text {
                            id: _stackViewTitle
                            text: i18n("Home")
                        }
                    }
                }
            }
        }
    }
}

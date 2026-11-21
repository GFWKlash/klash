import QtQuick
import QtQuick.Controls

import org.mauikit.controls as Maui

Maui.Page
{
    id: control

    // Show headbar when the sidebar is collapsed
    headBar.visible: !root.isWide

    Text {
        text: "Hello Klash"
    }

}

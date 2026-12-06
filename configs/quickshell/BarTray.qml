import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "Theme.js" as Theme

// System tray: StatusNotifierItems from SystemTray.items. Left click activates
// the item (nm-applet, blueman, Steam, ...), right click or an item with only a
// menu opens its DBusMenu through QsMenuAnchor.
Row {
    id: tray

    property var barWindow
    property var items: SystemTray.items.values

    spacing: 4

    Repeater {
        model: tray.items

        delegate: Item {
            id: slot
            required property var modelData
            property var item: modelData

            width: 22
            height: 22

            IconImage {
                anchors.fill: parent
                anchors.margins: 3
                source: Quickshell.iconPath(slot.item.icon, true)
            }

            QsMenuAnchor {
                id: menu
                anchor.window: tray.barWindow
                anchor.item: slot
                menu: slot.item.menu
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton || slot.item.onlyMenu || slot.item.hasMenu)
                        menu.open()
                    else
                        slot.item.display()
                }
            }
        }
    }
}

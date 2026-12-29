// Toggle: on/off switch look. Display-only unless the page handles toggled() (actions go through the tap channel).
import QtQuick 2.3

Rectangle {
    id: tg
    property bool on: false
    property bool busy: false
    signal toggled()
    width: 84; height: 44; radius: 22
    color: on ? "#2B5EA7" : "#232A36"
    border.color: on ? "#64B5F6" : "#38FFFFFF"; border.width: on ? 2 : 1
    opacity: busy ? 0.6 : 1
    Behavior on color { ColorAnimation { duration: 130 } }
    Rectangle {
        width: tg.on ? 36 : 32; height: width; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: tg.on ? tg.width - width - 4 : 6
        color: tg.on ? "#FFFFFF" : "#9AA8BC"
        Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; onClicked: tg.toggled() }
}

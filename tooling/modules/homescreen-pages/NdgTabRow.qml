// TabRow: pill tabs. tabs = ["A","B",...]; current = index; picked(i) on tap.
import QtQuick 2.3

Row {
    id: tr
    property var tabs: []
    property int current: 0
    property int pillW: 150
    signal picked(int i)
    spacing: 10
    Repeater {
        model: tr.tabs
        Rectangle {
            width: Math.max(tr.pillW, tl.width + 40); height: 44; radius: 22
            color: tr.current === index ? "#23426E" : (tma.pressed ? "#222B3A" : "#151A24")
            border.color: tr.current === index ? "#64B5F6" : "#29FFFFFF"; border.width: tr.current === index ? 2 : 1
            Behavior on color { ColorAnimation { duration: 110 } }
            Text { id: tl; anchors.centerIn: parent; text: modelData; color: tr.current === index ? "#FFFFFF" : "#A8B5C8"
                   font.family: tr.current === index ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 20 }
            MouseArea { id: tma; anchors.fill: parent; onClicked: tr.picked(index) }
        }
    }
}

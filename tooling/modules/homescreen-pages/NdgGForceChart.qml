import QtQuick 2.0
import AppHome_Enum 1.0

Canvas {
    id: canvas

    property var colorCode : [Qt.rgba(0.0078, 0.3098, 1, 1),Qt.rgba(0.2823, 0.4784, 1, 1),
        Qt.rgba(0.4235, 0.4784, 1, 1),Qt.rgba(0.7137, 0.4588, 0.9059, 1),
        Qt.rgba(1, 0.2863, 0.2470, 1),Qt.rgba(1, 0.1255, 0.1255, 1)]

    property int modeView: AppNModeModel.gForceViewMode
    property double gFactor: modeView === AppHome_Enum.E_MODE_2_0_G ? 1.0
                           : modeView === AppHome_Enum.E_MODE_1_5_G ? 1.33
                           : modeView === AppHome_Enum.E_MODE_1_25_G ? 1.6 : 2.0
    property int xCenterPos: canvas.width / 2
    property int yCenterPos: canvas.height / 2
    property var ctx : canvas.getContext("2d")
    property var data: []
    property var ndgHist: []
    property real scale: 1

    property int sizePoint: 3
    property int sizeHighLightPoint: 33
    property int deltaX: sizePoint / 2
    property int deltaY: sizePoint / 2

    property point hightLightPoint: (typeof ndgLive !== "undefined" && ndgLive && ndgLive.active) ? ndgLive.gPt : AppNModeModel.curGForceValue

    onPaint: {
        painChart(ctx)
    }

    onDataChanged: {
        if (!(typeof ndgLive !== "undefined" && ndgLive && ndgLive.active)) {
            if (!data || data.length === 0) canvas.ndgHist = []
        }
        canvas.requestPaint()
    }

    onModeViewChanged: {
        canvas.requestPaint()
    }

    function pushPoint(p) {
        if (p && (Math.abs(p.x) >= 3 || Math.abs(p.y) >= 3)) {
            var a = canvas.ndgHist
            a.push({x: p.x, y: p.y})
            if (a.length > 160) a.shift()
            canvas.ndgHist = a
        }
        canvas.requestPaint()
    }

    Connections {
        target: (typeof ndgLive !== "undefined" && ndgLive) ? ndgLive : null
        ignoreUnknownSignals: true
        onGTickChanged: {
            if (ndgLive && ndgLive.active) canvas.pushPoint(ndgLive.gPt)
        }
    }

    Connections {
        target: AppNModeModel
        onCurrentIndexGForceChanged: {
            if (AppNModeModel.currentIndexGForce === 0) {
                canvas.ndgHist = []
                canvas.requestPaint()
            } else if (!(typeof ndgLive !== "undefined" && ndgLive && ndgLive.active)) {
                canvas.pushPoint(AppNModeModel.curGForceValue)
            }
        }
    }

    function painChart(ctx) {
        ctx = canvas.getContext("2d")
        ctx.reset()
        ctx.lineWidth = 1
        var useStock = (data && data.length > 0)
        var pts = useStock ? data : canvas.ndgHist
        var mult = useStock ? 1.0 : canvas.gFactor
        for (var i = 0; i < pts.length; (scale < 1 ? i += 2 : i++)) {
            var px = pts[i].x * mult
            var py = pts[i].y * mult
            var radius = Math.sqrt(px * px + py * py)
            ctx.beginPath()
            if (radius >= 0 && radius < 37) {
                ctx.strokeStyle = colorCode[0]; ctx.fillStyle = colorCode[0]
            } else if (radius >= 37 && radius < 74) {
                ctx.strokeStyle = colorCode[1]; ctx.fillStyle = colorCode[1]
            } else if (radius >= 74 && radius < 111) {
                ctx.strokeStyle = colorCode[2]; ctx.fillStyle = colorCode[2]
            } else if (radius >= 111 && radius < 148) {
                ctx.strokeStyle = colorCode[3]; ctx.fillStyle = colorCode[3]
            } else if (radius >= 148 && radius < 185) {
                ctx.strokeStyle = colorCode[4]; ctx.fillStyle = colorCode[4]
            } else {
                ctx.strokeStyle = colorCode[5]; ctx.fillStyle = colorCode[5]
            }
            ctx.rect(xCenterPos + px * scale - deltaX, yCenterPos - py * scale - deltaY, sizePoint, sizePoint)
            ctx.fill()
            ctx.stroke()
        }
    }
}

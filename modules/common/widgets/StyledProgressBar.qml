pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls


/**
 * Material 3 progress bar. See https://m3.material.io/components/progress-indicators/overview
 */
ProgressBar {
    id: root
    property real valueBarWidth: 120
    property real valueBarHeight: 6
    property real valueBarGap: 6
    property color highlightColor: Appearance?.colors.colPrimary ?? "#685496"
    property color trackColor: Appearance?.m3colors.m3secondaryContainer ?? "#F1D3F9"
    property bool wavy: false
    property bool animateWave: false
    implicitHeight: root.wavy ? 22 : root.valueBarHeight
    
    Behavior on value {
        animation: Appearance?.animation.elementMoveEnter.numberAnimation.createObject(this)
    }
    
    background: Item {
        implicitHeight: root.wavy ? 22 : valueBarHeight
        implicitWidth: valueBarWidth
    }

    contentItem: Item {
        id: contentItem
        anchors.fill: parent

        Loader {
            anchors.left: parent.left
            width: contentItem.width * root.visualPosition
            height: parent.height
            active: !root.wavy
            sourceComponent: Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: root.highlightColor
            }
        }

        Loader {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: contentItem.width * root.visualPosition
            height: root.wavy ? 22 : parent.height
            active: root.wavy
            sourceComponent: Canvas {
                id: pbCanvas
                property real currentPhase: 0

                onPaint: {
                    var ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    if (width <= 2) return;

                    var centerY = height / 2;
                    var amplitude = 4.2;
                    var wavelength = 24.0;

                    ctx.strokeStyle = root.highlightColor;
                    ctx.lineWidth = 5.0;
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    ctx.beginPath();

                    ctx.moveTo(0, centerY);
                    for (var px = 0; px <= width; px += 1.5) {
                        var taperStart = px < 12 ? (px / 12.0) : 1.0;
                        var distFromEnd = width - px;
                        var taperEnd = distFromEnd < 14 ? Math.max(0, distFromEnd / 14.0) : 1.0;
                        var taper = taperStart * taperEnd;
                        var py = centerY + amplitude * taper * Math.sin((px / wavelength) * 2 * Math.PI + currentPhase);
                        ctx.lineTo(px, py);
                    }
                    ctx.stroke();
                }

                Connections {
                    target: root
                    function onVisualPositionChanged() { pbCanvas.requestPaint() }
                }

                Timer {
                    interval: 40
                    repeat: true
                    running: root.animateWave && pbCanvas.visible && width > 4
                    onTriggered: {
                        pbCanvas.currentPhase += 0.045;
                        if (pbCanvas.currentPhase > 6.28) pbCanvas.currentPhase -= 6.28;
                        pbCanvas.requestPaint();
                    }
                }
            }
        }
        
        Rectangle { // Right remaining part fill
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, (1 - root.visualPosition) * parent.width)
            height: root.wavy ? 5.0 : parent.height
            radius: height / 2
            color: root.trackColor
        }
        
        // Circular head
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, contentItem.width * root.visualPosition - (width / 2))
            width: 15
            height: 15
            radius: height / 2
            color: root.highlightColor
            border.width: root.wavy ? 1.5 : 0
            border.color: Appearance.colors.colLayer0 || "#ffffff"
            visible: root.visualPosition > 0.001 && root.visualPosition < 0.999
        }
    }
}
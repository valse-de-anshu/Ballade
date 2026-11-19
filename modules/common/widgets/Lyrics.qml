pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property color textColor: Qt.rgba(1, 1, 1, 0.60)
    property color activeColor: "#ffffff"
    property color dimColor: Qt.rgba(1, 1, 1, 0.35)
    property color indicatorColor: Appearance.colors.colPrimaryContainer
    property color indicatorShapeColor: Appearance.colors.colOnPrimaryContainer
    property int textAlignment: isWide ? Text.AlignLeft : Text.AlignHCenter
    readonly property bool isWide: width >= 520

    implicitWidth: 260
    implicitHeight: 320

    function restartLyrics() {
        LyricsService.restartLyrics();
    }

    // ── 1. ACTIVE LYRICS LIST VIEW (Pure Alpha Mask Dissolve) ────────────────
    Item {
        anchors.fill: parent
        visible: LyricsService.status === "ok" && LyricsService.lyricsLines.length > 0
        clip: true

        ListView {
            id: lyricsList
            anchors.fill: parent
            anchors.leftMargin: root.isWide ? 24 : 16
            anchors.rightMargin: root.isWide ? 24 : 16
            clip: true
            interactive: false
            model: LyricsService.lyricsLines
            currentIndex: LyricsService.activeIndex
            highlightMoveDuration: 400
            preferredHighlightBegin: height * 0.38
            preferredHighlightEnd: height * 0.46
            highlightRangeMode: ListView.ApplyRange
            boundsBehavior: Flickable.StopAtBounds

            // Pure Alpha OpacityMask: lyrics fade to absolute transparency at top & bottom edges
            layer.enabled: Boolean(lyricsList.count > 0)
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: lyricsList.width
                    height: lyricsList.height
                    gradient: Gradient {
                        GradientStop { position: 0.00; color: "transparent" }
                        GradientStop { position: 0.10; color: "#ffffffff" }
                        GradientStop { position: 0.90; color: "#ffffffff" }
                        GradientStop { position: 1.00; color: "transparent" }
                    }
                }
            }

            Connections {
                target: LyricsService
                function onActiveIndexChanged() {
                    if (lyricsList.count > 0 && LyricsService.activeIndex >= 0 && LyricsService.activeIndex < lyricsList.count) {
                        lyricsList.positionViewAtIndex(LyricsService.activeIndex, ListView.Center)
                    }
                }
            }

            // Balanced Top spacer: allows the first line to center comfortably without huge dead space
            header: Item {
                width: lyricsList.width
                height: Math.max(36, lyricsList.height * 0.22)
            }

            // Balanced Bottom spacer: allows the last line to reach comfortable reading height
            footer: Item {
                width: lyricsList.width
                height: Math.max(48, lyricsList.height * 0.30)
            }

            delegate: Item {
                id: delegateItem
                required property int index
                required property var modelData

                readonly property bool isCurrent: index === LyricsService.activeIndex
                readonly property int dist: Math.abs(index - LyricsService.activeIndex)
                readonly property bool isPast: index < LyricsService.activeIndex

                width: lyricsList.width
                implicitHeight: Math.max(34, lyricText.implicitHeight + (root.isWide ? 22 : 16))

                StyledText {
                    id: lyricText
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 24, root.isWide ? 520 : 310)
                    horizontalAlignment: root.textAlignment
                    wrapMode: Text.WordWrap
                    text: delegateItem.modelData.text || "♪"

                    font.pixelSize: {
                        if (delegateItem.isCurrent) return root.isWide ? 21 : 18
                        if (delegateItem.dist === 1) return root.isWide ? 17 : 15
                        if (delegateItem.dist === 2) return root.isWide ? 15 : 14
                        return root.isWide ? 14 : 13
                    }
                    font.weight: delegateItem.isCurrent ? Font.DemiBold : (delegateItem.dist <= 1 ? Font.Medium : Font.Normal)

                    color: delegateItem.isCurrent ? root.activeColor : root.textColor

                    opacity: {
                        if (delegateItem.isCurrent) return 1.0
                        if (delegateItem.dist === 1) return delegateItem.isPast ? 0.45 : 0.65
                        if (delegateItem.dist === 2) return delegateItem.isPast ? 0.28 : 0.42
                        if (delegateItem.dist === 3) return delegateItem.isPast ? 0.16 : 0.26
                        return delegateItem.isPast ? 0.10 : 0.16
                    }

                    scale: delegateItem.isCurrent ? 1.02 : 1.0

                    Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 250 } }
                }
            }
        }
    }

    // ── 2. BALANCED STATUS / FALLBACK STAGE ─────────────────────────────────
    Item {
        anchors.fill: parent
        visible: LyricsService.status !== "ok" || LyricsService.lyricsLines.length === 0

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 280)
            implicitHeight: fallbackCol.implicitHeight + 36
            radius: 18
            color: Qt.rgba(255, 255, 255, 0.03)
            border.width: 1
            border.color: Qt.rgba(255, 255, 255, 0.06)

            ColumnLayout {
                id: fallbackCol
                anchors.centerIn: parent
                spacing: 12

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 42
                    implicitHeight: 42

                    MaterialLoadingIndicator {
                        anchors.fill: parent
                        loading: LyricsService.status === "loading"
                        colBg: root.indicatorColor
                        colShape: root.indicatorShapeColor
                        implicitSize: 42
                        visible: LyricsService.status === "loading"
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "music_note"
                        iconSize: 28
                        color: root.dimColor
                        visible: LyricsService.status !== "loading"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LyricsService.restartLyrics()
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        if (LyricsService.status === "loading") {
                            return LyricsService.ccMode ? Translation.tr("Syncing captions...") : Translation.tr("Finding lyrics...")
                        } else if (LyricsService.status === "no_info") {
                            return Translation.tr("No media playing")
                        } else {
                            return LyricsService.ccMode ? Translation.tr("No captions found") : Translation.tr("Lyrics unavailable")
                        }
                    }
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Qt.rgba(1, 1, 1, 0.60)
                }

                // Try Captions / CC Capsule Pill
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    visible: LyricsService.status === "not_found" && !LyricsService.ccMode
                    implicitWidth: 124
                    implicitHeight: 28
                    radius: 14
                    color: tryCcMa.containsMouse ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(255, 255, 255, 0.07)
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.12)

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            text: "closed_caption"
                            iconSize: 14
                            color: "#ffffff"
                        }
                        StyledText {
                            text: "Try Captions"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: "#ffffff"
                        }
                    }

                    MouseArea {
                        id: tryCcMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LyricsService.toggleCC()
                    }
                }
            }
        }
    }
}

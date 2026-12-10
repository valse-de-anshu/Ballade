pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: root

    property string currentEntry: ""
    property bool isEditorFocused: false
    property string rawDecodedText: ""
    property string editorText: ""
    property bool _settingText: false
    property bool isLoading: false

    signal requestFocusList()
    signal requestClose()
    signal showNotification(string text)

    readonly property string entryId: Cliphist.getEntryId(currentEntry)
    readonly property bool isCliphistImage: Cliphist.entryIsBinaryImage(currentEntry)
    readonly property string localImagePath: Cliphist.getLocalImagePath(currentEntry)
    readonly property bool isImage: isCliphistImage || localImagePath !== ""
    readonly property string detectedColor: !isImage ? ColorUtils.detectColor(editorText || StringUtils.cleanCliphistEntry(currentEntry)) : ""
    readonly property bool hasDetectedColor: detectedColor !== ""
    readonly property string detectedUrl: {
        if (root.isImage || !root.currentEntry) return "";
        const text = (root.editorText || StringUtils.cleanCliphistEntry(root.currentEntry)).trim();
        // 1. Direct match for http(s) or www
        const urlRegex = /(?:https?:\/\/|www\.)[^\s<>"{}|\\^`[\]]+/i;
        const match = text.match(urlRegex);
        if (match) {
            let u = match[0];
            return u.toLowerCase().startsWith("http") ? u : ("https://" + u);
        }
        // 2. Standalone domain or domain with path: e.g. github.com, reddit.com/r/all
        const domainRegex = /^[a-zA-Z0-9][-a-zA-Z0-9]*\.[a-zA-Z]{2,6}(?::\d+)?(?:\/[^\s<>"{}|\\^`[\]]*)?$/i;
        if (domainRegex.test(text)) {
            const lower = text.toLowerCase();
            const excludedExts = [".txt", ".json", ".py", ".cpp", ".c", ".h", ".hpp", ".js", ".ts", ".md", ".sh", ".conf", ".css", ".html", ".log"];
            for (let i = 0; i < excludedExts.length; i++) {
                if (lower.endsWith(excludedExts[i])) return "";
            }
            return "https://" + text;
        }
        return "";
    }
    readonly property bool isUrl: detectedUrl !== "" && !hasDetectedColor
    readonly property string detectedDomain: isUrl ? StringUtils.getDomain(detectedUrl) : ""
    readonly property string imageFilePath: `${Directories.cliphistDecode}/${entryId}.png`

    readonly property int charCount: editorText.length
    readonly property int lineCount: editorText === "" ? 0 : editorText.split(/\r\n|\r|\n/).length

    function focusEditor() {
        if (!isImage && !hasDetectedColor) {
            textArea.forceActiveFocus();
        } else {
            editorBox.forceActiveFocus();
        }
    }

    Timer {
        id: textDecodeTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (!root.currentEntry || root.isImage) return;
            textDecodeProc.running = false;
            textDecodeProc.command = [
                "bash", "-c",
                `printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(root.currentEntry)}' | ${Cliphist.cliphistBinary} decode`
            ];
            textDecodeProc.running = true;
        }
    }

    function decodeCurrentEntry() {
        const entry = root.currentEntry;
        if (!entry) {
            root._settingText = true;
            root.rawDecodedText = "";
            root.editorText = "";
            textArea.text = "";
            root._settingText = false;
            root.isLoading = false;
            if (imageViewer) imageViewer.source = "";
            return;
        }

        const id = Cliphist.getEntryId(entry);
        const isBinaryImg = Cliphist.entryIsBinaryImage(entry);
        const localImg = Cliphist.getLocalImagePath(entry);

        // 1. Direct local image file
        if (localImg !== "") {
            root.isLoading = false;
            textDecodeTimer.stop();
            textDecodeProc.running = false;
            imageDecodeProc.running = false;
            if (imageViewer) {
                imageViewer.source = "file://" + localImg;
            }
            return;
        }

        // 2. Cliphist binary image
        if (isBinaryImg) {
            root.isLoading = true;
            textDecodeTimer.stop();
            textDecodeProc.running = false;
            const targetPath = `${Directories.cliphistDecode}/${id}.png`;
            imageDecodeProc.running = false;
            imageDecodeProc.command = [
                "bash", "-c",
                `[ -s '${targetPath}' ] || (mkdir -p '${Directories.cliphistDecode}' && printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${Cliphist.cliphistBinary} decode > '${targetPath}')`
            ];
            imageDecodeProc.running = true;
            return;
        }

        // 3. Text or Color
        if (imageViewer) imageViewer.source = "";
        imageDecodeProc.running = false;

        const clean = StringUtils.cleanCliphistEntry(entry).trim();
        // Immediate snippet preview so navigation feels instant
        root._settingText = true;
        root.editorText = clean;
        textArea.text = clean;
        root._settingText = false;

        root.isLoading = true;
        textDecodeTimer.restart();
    }

    Component.onCompleted: {
        decodeCurrentEntry();
    }

    onCurrentEntryChanged: {
        decodeCurrentEntry();
    }

    // Process for text decoding
    Process {
        id: textDecodeProc
        command: [
            "bash", "-c",
            `printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(root.currentEntry)}' | ${Cliphist.cliphistBinary} decode`
        ]
        stdout: StdioCollector {
            id: textCollector
            onStreamFinished: {
                let fullText = textCollector.text;
                // Strip ANSI escape codes and null bytes
                fullText = fullText.replace(/\x1b\[[0-9;]*[a-zA-Z]/g, "").replace(/\0/g, "");

                root._settingText = true;
                root.rawDecodedText = fullText;

                if (fullText.length > 50000) {
                    root.editorText = fullText.substring(0, 50000);
                } else {
                    root.editorText = fullText;
                }
                if (textArea.text !== root.editorText) {
                    textArea.text = root.editorText;
                }
                root._settingText = false;
                root.isLoading = false;
            }
        }
    }

    // Process for image decoding
    Process {
        id: imageDecodeProc
        command: [
            "bash", "-c",
            `[ -s '${root.imageFilePath}' ] || (mkdir -p '${Directories.cliphistDecode}' && printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(root.currentEntry)}' | ${Cliphist.cliphistBinary} decode > '${root.imageFilePath}')`
        ]
        onExited: (exitCode, exitStatus) => {
            root.isLoading = false;
            if (exitCode === 0) {
                const id = Cliphist.getEntryId(root.currentEntry);
                if (id && imageViewer) {
                    imageViewer.source = "file://" + Directories.cliphistDecode + "/" + id + ".png";
                }
            }
        }
    }

    // Main Layout aligned with left pane
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Header Bar (aligned vertically with Search Bar on the left)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignVCenter
            spacing: 8
            visible: !!root.currentEntry

            // Title / Type indicator
            RowLayout {
                spacing: 6
                Layout.alignment: Qt.AlignVCenter

                Loader {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    active: root.isUrl
                    visible: root.isUrl
                    sourceComponent: Favicon {
                        url: root.detectedUrl
                        size: 20
                    }
                }

                MaterialSymbol {
                    visible: !root.isUrl
                    iconSize: 20
                    text: root.isImage ? "image" : (root.hasDetectedColor ? "palette" : "edit_note")
                    color: Appearance.colors.colOnSecondaryContainer
                }

                StyledText {
                    text: {
                        if (!root.currentEntry) return Translation.tr("Editor");
                        if (root.isImage) return Translation.tr("Image");
                        if (root.hasDetectedColor) return root.detectedColor;
                        if (root.isUrl && root.detectedDomain) return `${root.detectedDomain} • ${root.charCount} chars`;
                        return `${root.charCount} chars • ${root.lineCount} lines`;
                    }
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
            }

            Item { Layout.fillWidth: true }

            // Action: Open Link only
            RippleButton {
                visible: !root.isImage && !root.hasDetectedColor && root.isUrl
                implicitHeight: 32
                implicitWidth: openUrlRow.implicitWidth + 18
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colSecondaryContainer
                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                colRipple: Appearance.colors.colSecondaryContainerActive
                onClicked: {
                    Qt.openUrlExternally(root.detectedUrl);
                    root.requestClose();
                }

                contentItem: RowLayout {
                    id: openUrlRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol { font.pixelSize: 15; text: "open_in_new"; color: Appearance.colors.colOnSecondaryContainer }
                    StyledText { text: Translation.tr("Open"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnSecondaryContainer }
                }
            }
        }

        // Horizontal Separator (matches left pane separator)
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Appearance.colors.colOutlineVariant
        }

        // Content Area Container
        Rectangle {
            id: editorBox
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            color: Qt.rgba(
                Appearance.colors.colLayer1Base.r,
                Appearance.colors.colLayer1Base.g,
                Appearance.colors.colLayer1Base.b,
                0.35
            )
            radius: Appearance.rounding.normal
            border.width: root.isEditorFocused ? 1.5 : 1
            border.color: root.isEditorFocused ? Appearance.colors.colOutline : Appearance.colors.colLayer0Border
            focus: root.isEditorFocused

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_Escape || event.key === Qt.Key_Backtab) {
                    root.requestFocusList();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.isImage) {
                        Cliphist.copy(root.currentEntry);
                        root.requestClose();
                        event.accepted = true;
                    } else if (root.hasDetectedColor) {
                        Cliphist.copyText(root.detectedColor);
                        root.requestClose();
                        event.accepted = true;
                    }
                }
            }

            // Empty state
            Item {
                anchors.fill: parent
                visible: !root.currentEntry

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        font.pixelSize: 36
                        text: "preview"
                        color: Appearance.colors.colSubtext
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Translation.tr("Select an item to preview or edit")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            // VIEW 1: TEXT EDITING
            Item {
                anchors.fill: parent
                anchors.margins: 10
                visible: !!root.currentEntry && !root.isImage && !root.hasDetectedColor

                Flickable {
                    id: flickable
                    anchors.fill: parent
                    clip: true
                    contentWidth: width
                    contentHeight: Math.max(height, textArea.contentHeight + 20)
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: StyledScrollBar {}

                    StyledTextArea {
                        id: textArea
                        width: flickable.width
                        wrapMode: TextEdit.Wrap
                        font.pixelSize: Appearance.font.pixelSize.small
                        selectByMouse: true
                        renderType: Text.NativeRendering
                        color: Appearance.colors.colOnLayer1

                        Connections {
                            target: root
                            function onEditorTextChanged() {
                                if (!root._settingText && textArea.text !== root.editorText) {
                                    root._settingText = true;
                                    textArea.text = root.editorText;
                                    root._settingText = false;
                                }
                            }
                        }

                        onTextChanged: {
                            if (!root._settingText && root.editorText !== text) {
                                root._settingText = true;
                                root.editorText = text;
                                root._settingText = false;
                            }
                        }

                        onCursorPositionChanged: {
                            const cr = textArea.cursorRectangle;
                            if (cr.y < flickable.contentY) {
                                flickable.contentY = Math.max(0, cr.y - 14);
                            } else if (cr.y + cr.height > flickable.contentY + flickable.height) {
                                flickable.contentY = Math.min(
                                    Math.max(0, flickable.contentHeight - flickable.height),
                                    cr.y + cr.height - flickable.height + 14
                                );
                            }
                        }

                        Keys.onPressed: event => {
                            if (event.modifiers === Qt.ControlModifier && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                Cliphist.copyText(root.editorText);
                                root.requestClose();
                                event.accepted = true;
                            } else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_S) {
                                Cliphist.copyText(root.editorText);
                                root.showNotification(Translation.tr("Saved to clipboard"));
                                event.accepted = true;
                            } else if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) && event.key === Qt.Key_Left) {
                                root.requestFocusList();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Left && (textArea.cursorPosition === 0 || (textArea.selectionStart === textArea.selectionEnd && textArea.cursorPosition === 0))) {
                                root.requestFocusList();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                root.requestFocusList();
                                event.accepted = true;
                            }
                        }
                    }
                }
            }

            // VIEW 2: IMAGE PREVIEW WITH PATH BAR
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                visible: !!root.currentEntry && root.isImage

                // Image Location Path Bar
                Rectangle {
                    visible: root.localImagePath !== ""
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    border.width: 1
                    border.color: Appearance.colors.colLayer0Border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        MaterialSymbol {
                            text: "folder_open"
                            font.pixelSize: 15
                            color: Appearance.colors.colOnSecondaryContainer
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.localImagePath
                            font.pixelSize: 11
                            font.family: Appearance.font.family.monospace
                            color: Appearance.colors.colOnLayer1
                            elide: Text.ElideMiddle
                        }
                    }
                }

                // Strictly bounded Image Viewer
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Image {
                        id: imageViewer
                        anchors.fill: parent
                        anchors.margins: 4
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        cache: false
                        clip: true
                        source: ""
                    }
                }
            }

            // VIEW 3: COLOR PREVIEW
            Item {
                anchors.fill: parent
                visible: !!root.currentEntry && !root.isImage && root.hasDetectedColor

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 14

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 140
                        height: 80
                        radius: Appearance.rounding.normal
                        color: root.hasDetectedColor ? root.detectedColor : "transparent"
                        border.width: 1
                        border.color: Appearance.colors.colLayer0Border
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.detectedColor
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                }
            }
        }
    }
}

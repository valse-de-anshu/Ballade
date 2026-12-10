import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property bool barOpen: true
    property bool clipboardOpen: false
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property bool mediaControlsOpen: false
    property bool osdBrightnessOpen: false
    property bool settingsOpen: false
    property bool osdVolumeOpen: false
    property bool suppressVolumeOsd: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool unlocking: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool workspaceShowNumbers: false
    property string settingsPage: ""
    property Item currentPageInstance: null
    property list<real> visualizerPoints: []
    property bool lowPowerMode: false

    Process {
        id: _powerProfileProc
        command: ["cat", "/sys/firmware/acpi/platform_profile"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.lowPowerMode = text.trim() === "low-power";
            }
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: _powerProfileProc.running = true
    }
    property bool desktopWidgetKeyboardFocus: false
    property bool desktopWidgetsVisible: Config.options?.background?.widgetsVisible ?? true

    function toggleDesktopWidgets() {
        let newVal = !desktopWidgetsVisible;
        desktopWidgetsVisible = newVal;
        if (Config.options && Config.options.background) {
            Config.options.background.widgetsVisible = newVal;
        }
        Config.setNestedValue("background.widgetsVisible", newVal);
    }

    Connections {
        target: Config.options?.background ?? null
        function onWidgetsVisibleChanged() {
            if (Config.options?.background?.widgetsVisible !== undefined) {
                root.desktopWidgetsVisible = Config.options.background.widgetsVisible;
            }
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && Config.options?.background?.widgetsVisible !== undefined) {
                root.desktopWidgetsVisible = Config.options.background.widgetsVisible;
            }
        }
    }
    property bool desktopMenuOpen: false
    property var desktopMenuScreen: null
    property real desktopMenuX: 0
    property real desktopMenuY: 0
    property string wallpaperSelectorTarget: "wallpaper"
    property bool dropShelfOpen: false
    property real dropShelfX: 0
    property real dropShelfY: 0

    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    onClipboardOpenChanged: {
        if (root.clipboardOpen) {
            root.overviewOpen = false;
            root.settingsOpen = false;
            root.sidebarLeftOpen = false;
            root.sidebarRightOpen = false;
        }
    }

    onOverviewOpenChanged: {
        if (root.overviewOpen) {
            root.clipboardOpen = false;
        }
    }

    GlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"

        onPressed: {
            root.superDown = true
        }
        onReleased: {
            root.superDown = false
        }
    }
}
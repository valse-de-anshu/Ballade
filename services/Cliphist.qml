pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    // property string cliphistBinary: FileUtils.trimFileProtocol(`${Directories.home}/.cargo/bin/stash`)
    property string cliphistBinary: "cliphist"
    property real pasteDelay: 0.15
    property string pressPasteCommand: "ydotool key -d 1 29:1 47:1 47:0 29:0"
    readonly property string copyHelperScript: FileUtils.trimFileProtocol(`${Directories.scriptPath}/clipboard/cliphist-copy.sh`)
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property list<string> entries: []
    readonly property var preparedEntries: entries.map(a => ({
        name: Fuzzy.prepare(`${a.replace(/^\s*\S+\s+/, "")}`),
        entry: a
    }))
    function getEntryId(entry) {
        if (!entry) return "";
        const m = String(entry).match(/^(\d+)\t/);
        return m ? m[1] : "";
    }

    property int pinRevision: 0
    property int _syncPinsAfterWipe: 0
    property var pinnedList: []
    property var pinnedMap: ({})
    property string pinnedFilePath: FileUtils.trimFileProtocol(`${Directories.state}/user/pinned_clipboard.json`)

    function rebuildPinnedMap() {
        const exact = {};
        const ids = {};
        for (let i = 0; i < root.pinnedList.length; i++) {
            const item = String(root.pinnedList[i]);
            exact[item] = true;
            const id = getEntryId(item);
            if (id) ids[id] = true;
            const clean = item.replace(/^\d+\t/, "").trim();
            // Never key by truncated preview strings ending with "…" (prevents similar-prefix collisions)
            if (clean && !clean.endsWith("…")) {
                exact[clean] = true;
            }
        }
        root.pinnedMap = { exact: exact, ids: ids };
        root.pinRevision++;
    }

    function isPinned(entry) {
        if (!entry) return false;
        const eStr = String(entry);
        const exact = root.pinnedMap?.exact;
        const ids = root.pinnedMap?.ids;
        if (!exact || !ids) return false;
        if (exact[eStr]) return true;
        const id = getEntryId(eStr);
        if (id && ids[id]) return true;
        const clean = eStr.replace(/^\d+\t/, "").trim();
        if (clean && !clean.endsWith("…") && exact[clean]) return true;
        return false;
    }

    function togglePin(entry) {
        if (!entry) return;
        const eStr = String(entry);
        const id = getEntryId(eStr);
        const clean = eStr.replace(/^\d+\t/, "").trim();
        const isTruncated = clean.endsWith("…");
        let foundIdx = -1;
        for (let i = 0; i < root.pinnedList.length; i++) {
            const item = String(root.pinnedList[i]);
            const storedId = getEntryId(item);
            const storedClean = item.replace(/^\d+\t/, "").trim();
            const storedTruncated = storedClean.endsWith("…");
            if (item === eStr || (storedId !== "" && id !== "" && storedId === id) || (!isTruncated && !storedTruncated && storedClean !== "" && clean !== "" && storedClean === clean)) {
                foundIdx = i;
                break;
            }
        }
        const updated = [...root.pinnedList];
        if (foundIdx >= 0) {
            updated.splice(foundIdx, 1);
        } else {
            updated.push(eStr);
        }
        root.pinnedList = updated;
        root.rebuildPinnedMap();

        if (Persistent.ready && Persistent.states) {
            Persistent.states.pinnedClipboard = updated;
        }
        pinnedFileView.setText(JSON.stringify(updated));
    }

    function sortEntries(rawList) {
        if (!rawList || rawList.length === 0) return [];
        const pinned = [];
        const unpinned = [];
        for (let i = 0; i < rawList.length; i++) {
            const e = rawList[i];
            if (root.isPinned(e)) {
                pinned.push(e);
            } else {
                unpinned.push(e);
            }
        }
        return pinned.concat(unpinned);
    }

    function fuzzyQuery(search: string): var {
        let rawResults = [];
        if (search.trim() === "") {
            rawResults = entries;
        } else if (root.sloppySearch) {
            const results = entries.slice(0, 100).map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score);
            rawResults = results.map(item => item.entry);
        } else {
            rawResults = Fuzzy.go(search, preparedEntries, {
                all: true,
                key: "name"
            }).map(r => r.obj.entry);
        }
        return rawResults;
    }

    function getLocalUriPath(entry) {
        if (!entry) return "";
        let clean = StringUtils.cleanCliphistEntry(String(entry)).trim();
        if (clean.includes("\n")) {
            const firstLine = clean.split("\n")[0].trim();
            if (firstLine.startsWith("file://")) {
                clean = firstLine;
            }
        }
        if (!clean.startsWith("file://")) {
            return "";
        }
        clean = clean.substring(7);
        try {
            clean = decodeURIComponent(clean);
        } catch (e) {}
        if (clean.startsWith("/") && !clean.includes("\n") && clean.length > 1) {
            return clean;
        }
        return "";
    }

    function getLocalFilePath(entry) {
        if (!entry) return "";
        let clean = StringUtils.cleanCliphistEntry(String(entry)).trim();
        if (clean.includes("\n")) {
            const firstLine = clean.split("\n")[0].trim();
            if (firstLine.startsWith("file://") || firstLine.startsWith("/")) {
                clean = firstLine;
            }
        }
        if (clean.startsWith("file://")) {
            clean = clean.substring(7);
        }
        try {
            clean = decodeURIComponent(clean);
        } catch (e) {}
        if (clean.startsWith("~/")) {
            clean = Directories.home + clean.substring(1);
        }
        if (clean.startsWith("/") && !clean.includes("\n") && clean.length > 1) {
            return clean;
        }
        return "";
    }

    function getLocalImagePath(entry) {
        const path = getLocalFilePath(entry);
        if (path !== "" && /\.(png|jpe?g|webp|gif|svg|bmp|ico|avif|tiff?)$/i.test(path)) {
            return path;
        }
        return "";
    }

    function entryIsBinaryImage(entry) {
        if (!entry) return false;
        return /^\d+\t\[\[\s*binary data/i.test(String(entry));
    }

    function entryIsImage(entry) {
        if (!entry) return false;
        return entryIsBinaryImage(entry) || getLocalImagePath(entry) !== "";
    }

    function refresh() {
        readProc.buffer = []
        readProc.running = true
    }

    function copy(entry) {
        if (!entry) return;
        const localUriPath = getLocalUriPath(entry);
        Quickshell.execDetached([
            "bash",
            root.copyHelperScript,
            "copy",
            String(entry),
            localUriPath,
            root.cliphistBinary
        ]);
    }

    function paste(entry) {
        if (!entry) return;
        const localUriPath = getLocalUriPath(entry);
        Quickshell.execDetached([
            "bash",
            root.copyHelperScript,
            "paste",
            String(entry),
            localUriPath,
            root.cliphistBinary,
            String(root.pasteDelay)
        ]);
    }

    function copyText(text) {
        if (text === undefined || text === null) return;
        Quickshell.clipboardText = text;
        Quickshell.execDetached(["bash", "-c", `printf '%s' '${StringUtils.shellSingleQuoteEscape(text)}' | wl-copy`]);
        delayedUpdateTimer.restart();
    }

    function pasteText(text) {
        if (text === undefined || text === null) return;
        Quickshell.clipboardText = text;
        Quickshell.execDetached([
            "bash", "-c",
            `printf '%s' '${StringUtils.shellSingleQuoteEscape(text)}' | wl-copy && sleep ${root.pasteDelay} && active_class=$(hyprctl activewindow -j 2>/dev/null | sed -n 's/.*"class":[[:space:]]*"\\([^"]*\\)".*/\\1/p' | head -n 1); case "\${active_class,,}" in *kitty*|*alacritty*|*foot*|*wezterm*|*konsole*|*gnome-terminal*|*ghostty*|*xterm*|*urxvt*|*tilix*|*terminator*) ydotool key -d 1 29:1 42:1 47:1 47:0 42:0 29:0 ;; *) ${root.pressPasteCommand} ;; esac`
        ]);
    }

    function superpaste(count, isImage = false) {
        // Find entries
        const targetEntries = entries.filter(entry => {
            if (!isImage) return true;
            return entryIsImage(entry);
        }).slice(0, count);
        const pasteCommands = [...targetEntries].reverse().map(entry => {
            const localUriPath = getLocalUriPath(entry);
            const copyCmd = (localUriPath !== "")
                ? `if [ -f '${StringUtils.shellSingleQuoteEscape(localUriPath)}' ]; then wl-copy < '${StringUtils.shellSingleQuoteEscape(localUriPath)}'; else printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy; fi`
                : (root.cliphistBinary.includes("cliphist")
                    ? `printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy`
                    : `${root.cliphistBinary} decode ${entry.split("\t")[0]} | wl-copy`);
            return `${copyCmd} && sleep ${root.pasteDelay} && ${root.pressPasteCommand}`;
        });
        // Act
        Quickshell.execDetached(["bash", "-c", pasteCommands.join(` && sleep ${root.pasteDelay} && `)]);
    }

    function deleteEntry(entry) {
        if (!entry) return;
        // Pinned items are fully protected — cannot be deleted
        if (isPinned(entry)) return;

        // 1. Immediately update in-memory entries so UI updates with 0ms latency and no index mismatch
        const updated = [];
        for (let i = 0; i < root.entries.length; i++) {
            if (root.entries[i] !== entry) {
                updated.push(root.entries[i]);
            }
        }
        root.entries = updated;

        // 2. Persistently delete in cliphist DB in background
        Quickshell.execDetached([
            "bash", "-c",
            `printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} delete`
        ]);
    }

    function wipe() {
        const pinned = entries.filter(e => isPinned(e));
        // Immediately update in-memory entries to only pinned items
        root.entries = pinned;

        if (pinned.length === 0) {
            root._syncPinsAfterWipe = 0;
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} wipe`]);
            delayedUpdateTimer.restart();
        } else {
            // Decode pinned entries to temp files FIRST (before wipe destroys the DB),
            // then wipe, then restore directly via `cliphist store` (no wl-copy race).
            const tmpBase = `/tmp/qs-cliphist-pin-${Date.now()}`;
            const saveCmds = pinned.map((e, i) =>
                `printf '%s\\n' '${StringUtils.shellSingleQuoteEscape(e)}' | ${root.cliphistBinary} decode > '${tmpBase}-${i}'`
            );
            // Re-store in reverse so the first pinned item ends up newest (top of list)
            const restoreCmds = pinned.map((e, i) =>
                `${root.cliphistBinary} store < '${tmpBase}-${i}'`
            ).reverse();
            const fullCmd = [
                ...saveCmds,
                `${root.cliphistBinary} wipe`,
                ...restoreCmds,
                `rm -f '${tmpBase}-'*`
            ].join(" && ");
            root._syncPinsAfterWipe = pinned.length;
            wipeProc.command = ["bash", "-c", fullCmd];
            wipeProc.running = true;
        }
    }

    Process {
        id: wipeProc
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                console.error("[Cliphist] Wipe/restore exited with code", exitCode);
                root._syncPinsAfterWipe = 0;
            }
            root.refresh();
        }
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            delayedUpdateTimer.restart()
        }
    }

    Timer {
        id: delayedUpdateTimer
        interval: Config.options.hacks.arbitraryRaceConditionDelay
        repeat: false
        onTriggered: {
            root.refresh()
        }
    }

    Process {
        id: readProc
        property list<string> buffer: []

        command: [root.cliphistBinary, "list"]

        stdout: SplitParser {
            onRead: (line) => {
                readProc.buffer.push(line)
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.entries = readProc.buffer.filter(line => {
                    if (!line) return false;
                    if (entryIsBinaryImage(line)) return true;
                    const clean = line.replace(/^\d+\t/, "");
                    // Filter out stray binary control chars or browser <meta><img...> HTML blobs
                    if (/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/.test(clean)) return false;
                    if (clean.startsWith('<meta http-equiv="content-type"') && clean.includes('<img ')) return false;
                    if (/^data:image\/[a-zA-Z0-9+.-]+;base64,/i.test(clean)) return false;
                    return true;
                });
                if (root._syncPinsAfterWipe > 0) {
                    const count = root._syncPinsAfterWipe;
                    root._syncPinsAfterWipe = 0;
                    const restored = root.entries.slice(0, count);
                    root.pinnedList = restored;
                    root.rebuildPinnedMap();
                    if (Persistent.ready && Persistent.states) {
                        Persistent.states.pinnedClipboard = restored;
                    }
                    pinnedFileView.setText(JSON.stringify(restored));
                }
            } else {
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus)
            }
        }
    }

    FileView {
        id: pinnedFileView
        path: Qt.resolvedUrl(root.pinnedFilePath)
        onLoaded: {
            try {
                const data = JSON.parse(pinnedFileView.text());
                if (Array.isArray(data) && data.length > 0) {
                    root.pinnedList = data;
                    root.rebuildPinnedMap();
                } else if (Persistent.ready && Persistent.states && Persistent.states.pinnedClipboard && Persistent.states.pinnedClipboard.length > 0) {
                    root.pinnedList = [...Persistent.states.pinnedClipboard];
                    root.rebuildPinnedMap();
                    pinnedFileView.setText(JSON.stringify(root.pinnedList));
                }
            } catch (e) {
                console.error("[Cliphist] Error loading pinned clipboard:", e);
            }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                if (Persistent.ready && Persistent.states && Persistent.states.pinnedClipboard && Persistent.states.pinnedClipboard.length > 0) {
                    root.pinnedList = [...Persistent.states.pinnedClipboard];
                } else {
                    root.pinnedList = [];
                }
                root.rebuildPinnedMap();
                pinnedFileView.setText(JSON.stringify(root.pinnedList));
            }
        }
    }

    Connections {
        target: Persistent
        function onReadyChanged() {
            if (Persistent.ready && root.pinnedList.length === 0 && Persistent.states && Persistent.states.pinnedClipboard && Persistent.states.pinnedClipboard.length > 0) {
                root.pinnedList = [...Persistent.states.pinnedClipboard];
                root.rebuildPinnedMap();
            }
        }
    }

    IpcHandler {
        target: "cliphistService"

        function update(): void {
            root.refresh()
        }
    }
}

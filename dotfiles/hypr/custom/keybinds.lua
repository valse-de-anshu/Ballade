hl.unbind("CTRL + SUPER + T")
hl.bind("CTRL + SUPER + T", hl.dsp.exec_cmd("qs -c ballade ipc call wallpaperSelector toggle"), {description = "Shell: Toggle wallpaper selector"} )
hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )
hl.bind("SUPER+ALT+Space", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/compact_window.sh"), {description = "Toggle compact centered window"} )

-- Disable panel family cycling (prevents UI corruption on CTRL+SUPER+P)
hl.unbind("CTRL + SUPER + P")

-- Disable single Super key overview/search toggle (keep SUPER + Tab for overview)
hl.unbind("SUPER + SUPER_L")
hl.unbind("SUPER + SUPER_R")

-- Bind SUPER+I to Ballade's Settings widget
hl.unbind("SUPER + I")
hl.bind("SUPER + I", hl.dsp.exec_cmd("qs -c ballade ipc call settings toggle"), {description = "Shell: Toggle Settings"} )

-- Bind ALT+S to Snip and Annotate with Gwenview
local qsConfig = os.getenv("qsConfig") or "ballade"
local qsIsAlive = "qs -c " .. qsConfig .. " ipc call TEST_ALIVE"
hl.bind("ALT + S", hl.dsp.global("quickshell:regionAnnotate"), { description = "Utilities: Snip and annotate with Gwenview >> clipboard" })
hl.bind("ALT + S", hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || snip-annotate.py"))

-- Fast OCR with English + Hindi and immediate clipboard notification
hl.unbind("SUPER + SHIFT + X")
hl.bind("SUPER + SHIFT + X", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Character recognition >> clipboard" })
hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd(
    qsIsAlive ..
    " || pidof slurp || (grim -g \"$(slurp $SLURP_ARGS)\" \"/tmp/ocr_image.png\" && text=$(tesseract \"/tmp/ocr_image.png\" stdout -l eng+hin 2>/dev/null) && if [ -n \"$text\" ]; then printf '%s' \"$text\" | wl-copy && notify-send -a 'OCR' -i 'edit-paste' 'Text Copied to Clipboard' \"$text\"; else notify-send -a 'OCR' -i 'dialog-warning' 'OCR' 'No text recognized'; fi; rm -f \"/tmp/ocr_image.png\")"
))

-- Refresh rate toggle: Fn+R on Lenovo laptops emits XF86RefreshRateToggle (or XF86Display), plus Super+F10 / Super+Alt+R shortcuts
hl.bind("XF86RefreshRateToggle", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/toggle_refresh_rate.sh"), { description = "Display: Toggle refresh rate (144Hz / 60Hz)" })
hl.bind("XF86Display", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/toggle_refresh_rate.sh"), { description = "Display: Toggle refresh rate (Fn Display key)" })
hl.bind("SUPER + F10", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/toggle_refresh_rate.sh"), { description = "Display: Toggle refresh rate (Super+F10)" })
hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/toggle_refresh_rate.sh"), { description = "Display: Toggle refresh rate (Super+Alt+R)" })

-- Safety System / Boss Key (Windows Win+D Equivalent)
-- Overrides the default window maximize on Super+D and shifts immediately to safe workspace 10,
-- pauses active media/YouTube, mutes audio, and hides all windows. Press Super+D again to return.
hl.unbind("SUPER + D")
hl.bind("SUPER + D", hl.dsp.exec_cmd("bash ~/.config/hypr/custom/scripts/safety_mode.sh"), { description = "Safety: Boss key / Show safe desktop (Win+D)" })



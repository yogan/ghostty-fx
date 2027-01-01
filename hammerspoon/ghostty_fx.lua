-- Ghostty FX for Hammerspoon: hotkeys, the alert, power and display events and
-- the FX page's hammerspoon://ghostty-fx links, all through bin/ghostty-fx
-- of the checkout this file is in. Load it from ~/.hammerspoon/init.lua:
--
--   package.path = os.getenv("HOME") .. "/src/ghostty-fx/hammerspoon/?.lua;" .. package.path
--   require("ghostty_fx")
--
-- (or link this file into ~/.hammerspoon and require it there: the link is
-- followed to find the checkout). Measuring drives Hammerspoon through the hs
-- CLI, hence hs.ipc.

require("hs.ipc")

-- the watchers live in the module's table, so they are not garbage collected
local M = {}
local here = hs.fs.pathToAbsolute(debug.getinfo(1, "S").source:sub(2))
M.bin = here:gsub("/hammerspoon/[^/]+$", "") .. "/bin/ghostty-fx"

-- Ghostty full-screen effects (CRT, VHS, ...), see bin/ghostty-fx, in
-- every Ghostty window at once, all on Ctrl+Shift+Cmd and the arrows:
-- Right/Left switch to the next/previous effect (or back on, while off; new
-- and edited presets first while there are any, as the FX page lists them), Up
-- turns the effect off and back on, keeping the selection, and Down steps to
-- the effect's next variant, where it offers any (the full effect, one without
-- marked text, one stage of several): remembered for that effect. E switches
-- an edited effect between the edited file and the one pushed, for the effect
-- at hand. C and X step through its parts, for working on it, each switched
-- off on its own, forward and back, and V switches between that and the whole
-- effect (the alert's fourth line). An alert shows the result, replacing the
-- previous one.
local fxAlert, fxTask
local fxQueue = {}
-- The alert's width, in points: the widest it gets (a warning on a dense display), so
-- it keeps its size while switching through the effects.
local FX_ALERT_WIDTH = 320
-- Its colors, after the FX page's: the name in full white and bold, all
-- else quieter; the variant in the page's blue; what a lighter one saves
-- fainter still; a warning in gold.
local FX_ALERT_COLORS = {
    name = { white = 1 },
    cost = { white = 1, alpha = 0.72 },
    variant = { red = 0.62, green = 0.75, blue = 1 },
    saved = { white = 1, alpha = 0.5 },
    warn = { red = 0.98, green = 0.89, blue = 0.69 },
    edited = { red = 0.98, green = 0.89, blue = 0.69, alpha = 0.9 },
}
local function showFxAlert(msg)
    if fxAlert then hs.alert.closeSpecific(fxAlert) end
    -- centered: the name large, its variant beside it (after " · "), and under
    -- it, smaller, what it costs as it runs and what a lighter variant saves
    -- (after " · "), smaller still
    msg = msg:gsub("%s+$", "")
    local lines = {}
    for line in (msg .. "\n"):gmatch("([^\n]*)\n") do table.insert(lines, line) end
    -- a third line, for an edited effect: which version runs; a fourth for
    -- the parts chosen: what is left out; a fifth: a preset's own font that is missing
    local head, note, version, parts, font = lines[1], lines[2], lines[3], lines[4], lines[5]
    local style = function(size, color, bold)
        local font = { size = size, name = bold and hs.styledtext.defaultFonts.boldSystem.name or nil }
        return { font = font, color = color, paragraphStyle = { alignment = "center" } }
    end
    local name, variant = head:match("^(.-) · (.*)$")
    local c = FX_ALERT_COLORS
    local text = hs.styledtext.new(name or head, style(27, c.name, true))
    if variant then text = text .. hs.styledtext.new("  " .. variant, style(20, c.variant)) end
    if note and note ~= "" then
        local total, part = note:match("^(.-) · (.*)$")
        text = text .. hs.styledtext.new("\n" .. (total or note), style(17, note:find("^⚠") and c.warn or c.cost))
        if part then text = text .. hs.styledtext.new("   " .. part, style(15, c.saved)) end
    end
    if version and version ~= "" then
        text = text .. hs.styledtext.new("\n" .. version, style(15, version:find("^✎") and c.edited or c.cost))
    end
    if parts and parts ~= "" then
        text = text .. hs.styledtext.new("\n" .. parts, style(15, c.edited))
    end
    if font and font ~= "" then
        text = text .. hs.styledtext.new("\n" .. font, style(15, c.warn))
    end
    -- hs.alert sizes to its text: an invisible line a point high, two
    -- characters spaced apart, sets the width
    text = text .. hs.styledtext.new("\n__", { font = { size = 1 }, kerning = FX_ALERT_WIDTH / 2,
        color = { white = 1, alpha = 0 },
        paragraphStyle = { alignment = "center", minimumLineHeight = 1, maximumLineHeight = 1 } })
    -- on the screen Ghostty is on, not the one in front (the FX page's, on Apply)
    local app = hs.application.get("com.mitchellh.ghostty")
    local win = app and (app:focusedWindow() or app:mainWindow())
    -- longer with the parts' or a font's line, which takes a while to read
    local seconds = ((parts and parts ~= "") or (font and font ~= "")) and 6 or 3
    fxAlert = hs.alert.show(text, {}, win and win:screen() or hs.screen.mainScreen(), seconds)
end

-- Preserve keypress order, including alerts, without blocking Hammerspoon.
local function runNextFx()
    if fxTask or #fxQueue == 0 then return end
    local job = table.remove(fxQueue, 1)
    fxTask = hs.task.new(M.bin, function(code, out, err)
        fxTask = nil
        -- no output: nothing happened (Down on an effect without variants)
        if code ~= 0 then showFxAlert(err)
        elseif not job.quiet and out:match("%S") then showFxAlert(out) end
        runNextFx()
    end, job.args)
    if not fxTask or not fxTask:start() then
        fxTask = nil
        showFxAlert("could not start " .. M.bin)
        runNextFx()
    end
end
local function ghosttyFx(arg)
    table.insert(fxQueue, { args = { arg } })
    runNextFx()
end

-- The FX page applies what it previews: it opens
-- hammerspoon://ghostty-fx?preset=<id or off>&variant=<name>&version=pushed|edited (Hammerspoon
-- looks the name up in lower case, so it is one). Only names and those values
-- pass; ghostty-fx itself refuses an unknown preset or variant. The preset
-- first, then what is given for it, whose alert replaces the preset's.
hs.urlevent.bind("ghostty-fx", function(_, params)
    local preset, variant, version = params.preset, params.variant, params.version
    if preset and preset:match("^[%w-]+$") then
        table.insert(fxQueue, { args = { preset } })
    end
    if version == "pushed" or version == "edited" then
        table.insert(fxQueue, { args = { "version", version } })
    end
    if variant and variant:match("^[%w-]+$") then
        table.insert(fxQueue, { args = { "variant", variant } })
    end
    runNextFx()
end)

-- An effect's lighter variant starts by itself on battery, and on a dense
-- display, where it saves enough there (see ghostty-fx). Dense: more
-- than 400 million pixels per second, such as the built-in display (3024 x
-- 1964 at 120 Hz, 713 million) or a 4K monitor at 60 Hz (498 million), not a
-- 1440p one at 60 Hz (221 million). There some effects' marked text adds 15 W
-- and more, on AC as on battery. What counts is the screens Ghostty's windows
-- are on: each renders at its own screen's size and refresh (a run with the
-- lid open but Ghostty on the monitor costs what the monitor alone does).
-- Ghostty runs one shader for all its windows, so one window on a dense
-- screen makes it dense; without a window, any dense screen counts.
local function fxPowerSource()
    return hs.battery.powerSource() == "Battery Power" and "battery" or "ac"
end
local function fxDense(screen)
    local m = screen and screen:currentMode()
    return m ~= nil and m.w * m.h * m.scale * m.scale * (m.freq or 60) > 400e6
end
local function fxDisplay()
    local app = hs.application.get("com.mitchellh.ghostty")
    local screens = {}
    for _, w in ipairs(app and app:allWindows() or {}) do
        if w:isStandard() and not w:isMinimized() then table.insert(screens, w:screen()) end
    end
    if #screens == 0 then screens = hs.screen.allScreens() end
    for _, screen in ipairs(screens) do
        if fxDense(screen) then return "dense" end
    end
    return "normal"
end
local fxPower, fxScreens = fxPowerSource(), fxDisplay()
-- in step at start, no alert
table.insert(fxQueue, { args = { "power", fxPower }, quiet = true })
table.insert(fxQueue, { args = { "display", fxScreens }, quiet = true })
runNextFx()
-- Power and display changes switch the variant without an alert: it is
-- for what you switch (an effect, a variant, a version), not for a window moved.
-- It also runs for every change of charge, so act only on a change of power source.
M.fxPowerWatcher = hs.battery.watcher.new(function()
    local now = fxPowerSource()
    if now == fxPower then return end
    fxPower = now
    table.insert(fxQueue, { args = { "power", now }, quiet = true })
    runNextFx()
end):start()
-- It also runs for changes of arrangement, so act only on a change of density.
local function fxDisplayCheck()
    local now = fxDisplay()
    if now == fxScreens then return end
    fxScreens = now
    table.insert(fxQueue, { args = { "display", now }, quiet = true })
    runNextFx()
end
M.fxScreenWatcher = hs.screen.watcher.new(fxDisplayCheck):start()
-- and as Ghostty's windows move between screens, open, close or minimize: a
-- moment after the last such event, as a drag sends many
M.fxDisplayDelay = hs.timer.delayed.new(0.5, fxDisplayCheck)
M.fxWindowFilter = hs.window.filter.new(false):setAppFilter("Ghostty", { visible = true })
M.fxWindowFilter:subscribe({
    hs.window.filter.windowMoved, hs.window.filter.windowCreated, hs.window.filter.windowDestroyed,
    hs.window.filter.windowMinimized, hs.window.filter.windowUnminimized,
}, function() M.fxDisplayDelay:start() end)
local GHOSTTY = "com.mitchellh.ghostty"

-- Font size by screen: a size that reads well on a 1x monitor looks large on
-- a Retina screen, and Ghostty keeps one size per window. The Ghostty config
-- binds F17 to the size for Retina (2x) screens, F18 to the one for 1x
-- screens and F19 to the one for mirroring to Full HD (set_font_size; see
-- the comment there); a preset with a font of its own binds them to that
-- font's sizes while it runs. A window gets its
-- screen's size when it opens, when it lands on another screen (dragged
-- there, or a screen comes or goes) and on Cmd+0 (below), which in Ghostty
-- alone resets to font-size; Cmd +/- in between stay. When this loads, it
-- only notes where the windows are, so a reload keeps their sizes. Measuring
-- (tools/compare-power.py) uses fitFont too.
-- Mirroring to a Full HD screen (a projector, a TV) is read from across the
-- room, so it gets F19, a size up from a 1x monitor's. A mirrored built-in
-- screen is not listed, so mirroring shows as one external screen, as a
-- closed lid does; only the lid tells them apart.
local function fxMirroring()
    local all = hs.screen.allScreens()
    if #all ~= 1 or (all[1]:name() or ""):find("^Built%-in") then return false end
    local out = hs.execute("/usr/sbin/ioreg -r -k AppleClamshellState -d 1")
    return out:find('"AppleClamshellState" = No', 1, true) ~= nil
end
local function fxFontKey(screen)
    local m = screen and screen:currentMode()
    if m and m.scale >= 2 then return "f17" end
    if m and m.w == 1920 and m.h == 1080 and fxMirroring() then return "f19" end
    return "f18"
end
local fxFontLog = hs.logger.new("ghostty-fx", "info")
-- The size for w's screen, in w, which must be the window in front.
function M.fitFont(w)
    local app = hs.application.get(GHOSTTY)
    if not (app and w) then return end
    local screen = w:screen()
    local key = fxFontKey(screen)
    local m = screen and screen:currentMode()
    fxFontLog.i(string.format("font %s for %s (%s)", key, screen and screen:name() or "no screen",
        m and (m.w .. "x" .. m.h .. "@" .. m.scale .. "x") or "no mode"))
    hs.eventtap.keyStroke({}, key, 0, app)
end
-- The screen each window last got its size for, by window id.
local fxFontScreens = {}
-- While the screen is locked a key goes to the lock screen, not to Ghostty:
-- a check then would note windows as done that never got their size (a
-- monitor unplugged during sleep, the Mac woken to the lock screen).
local function fxScreenLocked()
    local p = hs.caffeinate.sessionProperties()
    return p and p.CGSSessionScreenIsLocked == true
end
-- The windows on another screen than they got their size for (or new), in
-- turn: each brought to front for its key, then the window in front before.
-- Not while the screen is locked: the check on unlock (below) catches up.
local function fxFontCheck(noteOnly)
    if not noteOnly and fxScreenLocked() then return end
    local app = hs.application.get(GHOSTTY)
    local todo = {}
    for _, w in ipairs(app and app:allWindows() or {}) do
        local s = w:isStandard() and not w:isMinimized() and w:screen()
        if s and fxFontScreens[w:id()] ~= s:id() then
            fxFontScreens[w:id()] = s:id()
            if not noteOnly then table.insert(todo, w) end
        end
    end
    if #todo == 0 then return end
    local before, i = hs.window.focusedWindow(), 0
    local function step()
        i = i + 1
        local w = todo[i]
        if not w then
            if before and before ~= hs.window.focusedWindow() then before:focus() end
            return
        end
        w:focus()
        M.fxFontTimer = hs.timer.doAfter(0.15, function()
            M.fitFont(w)
            M.fxFontTimer = hs.timer.doAfter(0.1, step)
        end)
    end
    step()
end
fxFontCheck(true)
-- Screens change in bursts: a receiver renegotiating HDMI drops its display
-- and brings it back, with a stand-in display between, for several seconds.
-- A size for each would make the window jump, so a check waits until the
-- screens have been still for a while, also one that the window moves such
-- a change causes ask for. start always passes its delay: delayed keeps it.
local FONT_SETTLE = 3 -- seconds
local fxScreensSettle = 0 -- time the screens count as settled
local function fxFontCheckSettled()
    local wait = fxScreensSettle - hs.timer.secondsSinceEpoch()
    if wait > 0 then return M.fxFontDelay:start(wait) end
    fxFontCheck(false)
end
local FONT_SOON = 0.6 -- seconds, after a window move or wake
M.fxFontDelay = hs.timer.delayed.new(FONT_SOON, fxFontCheckSettled)
M.fxFontScreenWatcher = hs.screen.watcher.new(function()
    fxScreensSettle = hs.timer.secondsSinceEpoch() + FONT_SETTLE
    M.fxFontDelay:start(FONT_SETTLE)
end):start()
-- On unlock and wake, for the screen changes made while asleep or locked. A
-- monitor that shows up later is the screen watcher's, as any other.
M.fxFontWakeWatcher = hs.caffeinate.watcher.new(function(event)
    local e = hs.caffeinate.watcher
    if event == e.screensDidUnlock or event == e.systemDidWake or event == e.screensDidWake then
        M.fxFontDelay:start(FONT_SOON)
    end
end):start()
M.fxWindowFilter:subscribe({ hs.window.filter.windowMoved, hs.window.filter.windowCreated },
    function() M.fxFontDelay:start(FONT_SOON) end)
-- And on coming to front: a window in another Space (behind a full-screen
-- game) is not listed when the screens change, so it gets its size when it
-- comes back, quickly, as it shows the old size till then. The app's
-- activation comes first; the window's focus is for after the Space switch,
-- should the window not be listed yet then.
local FONT_FRONT = 0.1 -- seconds
M.fxWindowFilter:subscribe(hs.window.filter.windowFocused,
    function() M.fxFontDelay:start(FONT_FRONT) end)

-- The hotkeys are live only while Ghostty is frontmost; elsewhere the keys go
-- to the focused app as usual. (Ghostty itself cannot bind a key to a script.)
local fxKeys = {
    hs.hotkey.new({ "cmd" }, "0", function() M.fitFont(hs.window.focusedWindow()) end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "right", function() ghosttyFx("next") end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "left", function() ghosttyFx("prev") end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "up", function() ghosttyFx("toggle") end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "down", function() ghosttyFx("variant") end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "e", function() ghosttyFx("version") end),
    -- an effect's parts (one left out, another option of a choice): the next,
    -- the one before, and back and forth between that and the whole effect
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "c", function() ghosttyFx("parts") end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "x", function()
        table.insert(fxQueue, { args = { "parts", "prev" } })
        runNextFx()
    end),
    hs.hotkey.new({ "ctrl", "shift", "cmd" }, "v", function()
        table.insert(fxQueue, { args = { "parts", "toggle" } })
        runNextFx()
    end),
}
local function setFxKeys(on)
    for _, key in ipairs(fxKeys) do
        if on then key:enable() else key:disable() end
    end
end
M.ghosttyFxWatcher = hs.application.watcher.new(function(_, event, app)
    if event == hs.application.watcher.activated then
        local ghostty = app and app:bundleID() == GHOSTTY
        setFxKeys(ghostty)
        if ghostty then M.fxFontDelay:start(FONT_FRONT) end
    end
end):start()
local front = hs.application.frontmostApplication()
setFxKeys(front and front:bundleID() == GHOSTTY)

-- A soft dark strip behind the menu bar, over wallpapers whose bright lines or
-- patches make its text hard to read; the picture still shows through. A layer of
-- its own between the two: no picture is changed. How dark: 0 (none) to 1 (black).
local MENU_SHADE = 0.6
-- The pictures that need it, as <preset>/<file>. None so bright that macOS writes
-- in black there (vhs/Dynamicron.png, unknown-pleasures/Black Beach.png): it goes
-- by the picture alone, and black on the strip is worse.
local MENU_SHADED = {
    "acid/Exploding Gradient.jpg", "acid/takashi-miyazaki-q2bHGRyJH64-unsplash.jpg",
    "demo/Amiga.jpg", "demo/Rainbow Squares.jpg", "rain/wp3102513.jpg", "thermal/City.png",
    "unknown-pleasures/Ripples.png", "watcher/Lower City.jpg",
}
local MENU_FADE = 4 -- points above and below the bar's edge in which it fades out
local fxDesktop = os.getenv("HOME") .. "/.config/ghostty/fx-desktop"
local fxShaded = {}
for _, picture in ipairs(MENU_SHADED) do fxShaded[picture] = true end

M.menuShades = {}
local fxShadeKey
local function fxShade(on)
    local key = tostring(on)
    for _, screen in ipairs(hs.screen.allScreens()) do key = key .. tostring(screen:fullFrame()) .. screen:frame().y end
    if key == fxShadeKey then return end
    fxShadeKey = key
    for _, shade in ipairs(M.menuShades) do shade:delete() end
    M.menuShades = {}
    if not on or MENU_SHADE <= 0 then return end
    local dark, clear = { white = 0, alpha = MENU_SHADE }, { white = 0, alpha = 0 }
    for _, screen in ipairs(hs.screen.allScreens()) do
        local full = screen:fullFrame()
        local bar = screen:frame().y - full.y
        if bar > MENU_FADE then -- 0: it hides by itself, or is on another screen
            local shade = hs.canvas.new({ x = full.x, y = full.y, w = full.w, h = bar + MENU_FADE })
            shade[1] = { type = "rectangle", action = "fill", fillColor = dark,
                frame = { x = 0, y = 0, w = full.w, h = bar - MENU_FADE } }
            shade[2] = { type = "rectangle", action = "fill", fillGradient = "linear", fillGradientAngle = 90,
                fillGradientColors = { dark, clear },
                frame = { x = 0, y = bar - MENU_FADE, w = full.w, h = 2 * MENU_FADE } }
            shade:level(hs.canvas.windowLevels.desktopIcon - 1)
            shade:behavior({ "canJoinAllSpaces", "stationary", "ignoresCycle" })
            table.insert(M.menuShades, shade:show())
        end
    end
end

-- By the picture that ghostty-fx has put on every Space and screen (see
-- lib/ghostty_fx_desktop.py).
function M.shadeMenuBar()
    local file = io.open(fxDesktop .. "/state.json")
    local ok, state = pcall(hs.json.decode, file and file:read("a") or "{}")
    if file then file:close() end
    fxShade(ok and state and fxShaded[state.shown or ""] or false)
end
M.menuShadeDelay = hs.timer.delayed.new(0.3, M.shadeMenuBar) -- both come several at once
M.menuShadeWatcher = hs.pathwatcher.new(fxDesktop, function() M.menuShadeDelay:start() end):start()
M.menuShadeScreenWatcher = hs.screen.watcher.new(function() M.menuShadeDelay:start() end):start()
M.shadeMenuBar()

return M

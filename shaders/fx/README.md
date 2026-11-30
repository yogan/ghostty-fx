Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`~/env/bin/ghostty-fx`, bound to Ctrl+Shift+Cmd+Right/Left (next/previous) and Ctrl+Shift+Cmd+E
(on/off) in
`.hammerspoon/init.lua`).

From https://github.com/hackr-sh/ghostty-shaders (commit 6b3e4d1), with a
`// ghostty-fx: <display name>` first line added. `bettercrt.glsl` and
`retro-terminal.glsl` draw their scanlines from the curved position, so the
lines bend with the screen. CRT, TFT and Bloom keep the window's alpha, so Ghostty's
`background-opacity` still applies; VHS adds a muting layer under it. Amber CRT
and Game CRT are opaque on purpose and fill the background with the terminal's
background color (`iBackgroundColor`). `retro-terminal.glsl` is rewritten as a
milder, green variant of `amber-crt.glsl`. `amber-crt.glsl` is our own variant of
`bettercrt.glsl`. Licenses and credits are in each file's
header, where the authors gave them.

Own shaders, not based on that repo: `acid.glsl` (psychedelic rainbow plasma
with neon glow) and `thermal.glsl` (infrared camera with viewfinder).

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically.

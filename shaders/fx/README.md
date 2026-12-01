Full-screen effect shaders, switched on demand with `ghostty-fx` (see
`~/env/bin/ghostty-fx`, bound to Ctrl+Shift+Cmd+Right/Left (next/previous) and Ctrl+Shift+Cmd+E
(on/off) in
`.hammerspoon/init.lua`).

From https://github.com/hackr-sh/ghostty-shaders (commit 6b3e4d1), with a
`// ghostty-fx: <display name>` first line added. `bettercrt.glsl` and
`matrix.glsl` draw their scanlines from the curved position, so the
lines bend with the screen. CRT, TFT and Bloom keep the window's alpha, so Ghostty's
`background-opacity` still applies; VHS adds a muting layer under it. Amber CRT
and Game CRT are opaque on purpose and fill the background with the terminal's
background color (`iBackgroundColor`). `matrix.glsl` (formerly `retro-terminal.glsl`) is rewritten as a
milder, green variant of `amber-crt.glsl`. `amber-crt.glsl` is our own variant of
`bettercrt.glsl`. Licenses and credits are in each file's
header, where the authors gave them.

Own shaders, not based on that repo: `acid.glsl` (psychedelic rainbow plasma
with neon glow) and `thermal.glsl` (infrared camera with viewfinder).

Each effect brings its own cursor instead of the default cursor shader
(`../manga_frozen.glsl`): `// ghostty-fx-cursor:` lines name shaders from
`cursor/` that run before the effect, `// ghostty-fx-config:` lines add Ghostty
settings:

| Effect | Cursor |
|---|---|
| Bloom | `teleport`: dissolves and beams in on jumps, shimmers when typing |
| Color CRT | block with a soft glow that follows the cursor's blinking, in any app (`pulse`), and a faint ghost on moves |
| Game CRT | block, sprays a cloud of flickering signal `grain` along the path |
| Matrix | block, glyph rain: a faint rain falls in the background all the time; typed characters form and start a new, brighter stream; after jumps the new cell forms and new streams appear around it, closest first (`glyphs`) |
| Amber Monochrome | block that switches off and on like an old tube (`power`) |
| TFT | `ghosting`: the old cell switches off in steps, like a slow LCD, plus a thin fading streak on longer moves |
| VHS | `glitch`: torn lines, static, inverted and color-shifted blocks scattered along the path; bigger jumps break more, longer, and the breaks hop around |
| Acid | `echoes`: rainbow outlines trailing the cursor |
| Thermal Camera | thin bar, spot-meter crosshair, residual heat (in `thermal.glsl`) |

`order` sets the rotation order (one id per line); shaders not listed there
come after, alphabetically.

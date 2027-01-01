-- Gives the nvim it runs in the colors of a Ghostty FX look: Catppuccin with
-- another palette, and over it a color scheme's own highlights, where the look
-- brings some. ghostty-fx sends it to every running nvim (step "prepare",
-- then "go", or "follow" for both once a prompt is left), and a new one runs it
-- from its config ("start"). colors: JSON, "swap" (the normal look's colors ->
-- the new ones) and "scheme" (highlights by name); empty to go back. What was
-- there lives in the nvim itself (functions among it), so it is gone when the
-- nvim is.
local step, colors = ...
local on = _G.ghostty_fx_look

local function fixer(swap)
  local function fix(value)
    if type(value) == "table" then return vim.tbl_map(fix, value) end
    return type(value) == "string" and swap[value:lower()] or value
  end
  return fix
end

-- the options table is changed in place, as the plugin's modules hold on to it
local function use(from)
  local o = require("catppuccin").options
  for key, value in pairs(from) do
    if value == vim.NIL then o[key] = nil else o[key] = value end
  end
end

local function prepare()
  _G.ghostty_fx_next = nil
  if colors == "" then return on and "ready" or "nothing to undo" end
  if on and on.colors == colors then return "on already" end
  local ok, ctp = pcall(require, "catppuccin")
  local name = vim.g.colors_name or ""
  if not ok or not name:find("^catppuccin") then return "left alone, its colorscheme is " .. name end
  local wanted = vim.json.decode(colors)
  -- written by a ghostty-fx from before the schemes: the swap alone
  if not wanted.swap then wanted = { swap = wanted, scheme = {} } end
  local o, fix = ctp.options, fixer(wanted.swap)
  if on then use(on.old) end
  local flavour = name:match("^catppuccin%-(%a+)$") or ctp.flavour
  if not ctp.flavours[flavour] then flavour = ctp.flavour end
  -- the palette as this nvim has it, with its own colors
  local palette = require("catppuccin.palettes").get_palette(flavour)
  local highlights = o.highlight_overrides.all
  local new = {
    color_overrides = { [flavour] = fix(palette) },
    highlight_overrides = vim.tbl_extend("force", o.highlight_overrides, {
      all = function() return fix(type(highlights) == "function" and highlights(palette) or highlights or {}) end,
    }),
    compile_path = vim.fn.tempname(), -- gone when nvim is
  }
  new.custom_highlights = new.highlight_overrides.all
  local old = {}
  for key in pairs(new) do old[key] = o[key] == nil and vim.NIL or o[key] end
  use(new)
  local fine, err = pcall(require("catppuccin.lib.compiler").compile, flavour)
  use(on and on.new or old)
  if not fine then return "failed: " .. tostring(err) end
  -- and back, for colors plugins derive from the look's: first to this nvim's own
  local back = {}
  for was, now in pairs(wanted.swap) do back[now] = was end
  for _, was in pairs(palette) do back[fix(was)] = was end
  _G.ghostty_fx_next = { new = new, old = old, name = name, fix = fix, colors = colors, fixed = {}, back = back, scheme = wanted.scheme }
  return "ready"
end

local function switch(name)
  -- the dashboard hides the cursor by its highlight, which the colorscheme sets anew
  local blend = vim.api.nvim_get_hl(0, { name = "Cursor" }).blend
  vim.cmd.colorscheme(name)
  if blend then
    vim.api.nvim_set_hl(0, "Cursor", vim.tbl_extend("force", vim.api.nvim_get_hl(0, { name = "Cursor" }), { blend = blend }))
  end
end

local function put(name, hl)
  hl = vim.deepcopy(hl)
  hl.default = nil
  hl.cterm = hl.cterm or {} -- else copied from the rest
  vim.api.nvim_set_hl(0, name, hl)
end

local function empty(hl) return not hl or not next(hl) end

-- a highlight with its colors replaced; nil where none is
local function recolored(hl, fix)
  local new
  for _, key in ipairs({ "fg", "bg", "sp" }) do
    local was = type(hl[key]) == "number" and ("#%06x"):format(hl[key])
    local now = was and fix(was)
    if now and now ~= was then
      new = new or vim.deepcopy(hl)
      new[key] = now
    end
  end
  return new
end

-- the colors plugins set on their own, whatever the palette
local function sweep(look)
  for name, hl in pairs(vim.api.nvim_get_hl(0, {})) do
    local new = recolored(hl, look.fix)
    if new then
      look.fixed[name] = hl
      vim.api.nvim_set_hl(0, name, new)
    end
  end
end

-- the scheme's own highlights; what Catppuccin colors beyond them in code is
-- cleared, so that it falls back to them (an empty highlight would not)
local function paint(scheme)
  if not next(scheme) then return end
  for name in pairs(vim.api.nvim_get_hl(0, {})) do
    if name:sub(1, 1) == "@" and not scheme[name] then vim.cmd.highlight({ "clear", name }) end
  end
  -- hidden, on the dashboard
  local blend = vim.api.nvim_get_hl(0, { name = "Cursor" }).blend
  for name, hl in pairs(scheme) do
    put(name, name == "Cursor" and blend and vim.tbl_extend("force", hl, { blend = blend }) or hl)
  end
end

local function off()
  local now = vim.api.nvim_get_hl(0, {})
  use(on.old)
  _G.ghostty_fx_look = nil
  pcall(vim.api.nvim_del_augroup_by_name, "ghostty_fx_look")
  -- a colorscheme chosen since stays
  if not (vim.g.colors_name or ""):find("^catppuccin") then return end
  switch(on.name)
  local after = vim.api.nvim_get_hl(0, {})
  for name, hl in pairs(on.groups) do
    if not empty(hl) or empty(now[name]) then put(name, hl) end
  end
  -- set by plugins since the look came on
  local back, scheme = fixer(on.back), on.scheme or {} -- none in a look put on before there were any
  for name, hl in pairs(now) do
    if empty(on.groups[name]) and not empty(hl) and not scheme[name] then
      -- some plugins set theirs again, as they were in the look
      local new = empty(after[name]) and (on.fixed[name] or recolored(hl, back) or hl) or recolored(after[name], back)
      if new then put(name, new) end
    end
  end
end

local function go()
  local look = _G.ghostty_fx_next
  _G.ghostty_fx_next = nil
  if on then off() end
  if not look then return end
  look.groups = vim.api.nvim_get_hl(0, {})
  _G.ghostty_fx_look = look
  use(look.new)
  switch(look.name)
  -- the colorscheme clears what plugins and syntax files set on their own
  local after = vim.api.nvim_get_hl(0, {})
  for name, hl in pairs(look.groups) do
    if hl.link or empty(after[name]) then put(name, hl) end
  end
  sweep(look)
  paint(look.scheme)
  -- plugins loaded from now on bring theirs in the normal colors
  local group = vim.api.nvim_create_augroup("ghostty_fx_look", {})
  local later = vim.schedule_wrap(function()
    if _G.ghostty_fx_look == look then sweep(look) end
  end)
  vim.api.nvim_create_autocmd("User", { group = group, pattern = { "LazyLoad", "VeryLazy" }, callback = later })
  vim.api.nvim_create_autocmd("VimEnter", { group = group, callback = later })
end

if step == "prepare" then return prepare() end
if step == "go" then
  go()
elseif prepare() == "ready" then -- start, follow
  go()
end
if step ~= "start" then vim.cmd("redraw!") end
return "done"

--!nonstrict
-- Rakia Themes: presets completos de Noctalia (paleta, wallpaper y greeter).

local THEMES_DIR = "/usr/share/rakia/themes"

local themes = {}
local themesBase = THEMES_DIR
local current = ""
local status = ""
local busy = false

local function tr(key, args)
  local value = noctalia.tr(key, args)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return key
end

local function run(args, done)
  local started = noctalia.runAsync(args, function(result)
    local ok = result ~= nil and not result.timedOut and result.exitCode == 0
    local out = ""
    if result ~= nil then
      out = ok and (result.stdout or "") or ((result.stderr or "") ~= "" and result.stderr or result.stdout or "")
    end
    done(ok, out)
  end)
  if not started then
    done(false, "noct")
  end
end

local function decode(text)
  local ok, value = pcall(noctalia.json.decode, text)
  if ok then
    return value
  end
  return nil
end

local function swatches(theme)
  local out = {}
  for _, color in ipairs(theme.swatches or {}) do
    out[#out + 1] = ui.label({ text = "●", color = color, fontSize = 18 })
  end
  return out
end

local function render()
  local rows = {}

  rows[#rows + 1] = ui.row({ align = "center", justify = "space_between" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "palette", size = 18, color = "primary" }),
      ui.label({ text = tr("panel.title"), fontSize = 16, fontWeight = "bold" }),
    }),
    ui.button({ glyph = "close", variant = "ghost", onClick = "closePanel" }),
  })

  rows[#rows + 1] = ui.label({
    text = busy and tr("panel.applying") or tr("panel.subtitle"),
    fontSize = 12,
    color = "on_surface/0.65",
  })
  rows[#rows + 1] = ui.separator({})

  if #themes == 0 then
    rows[#rows + 1] = ui.label({
      text = tr("panel.empty", { dir = themesBase }),
      fontSize = 12,
      color = "error",
      maxWidth = 390,
    })
  end

  for _, theme in ipairs(themes) do
    local active = theme.id == current
    rows[#rows + 1] = ui.column({ gap = 3 }, {
      ui.button({
        text = (active and "●  " or "○  ") .. theme.name,
        variant = active and "primary" or "ghost",
        contentAlign = "start",
        controlSize = "sm",
        enabled = not busy,
        tooltip = theme.description or "",
        onClick = function()
          apply(theme)
        end,
      }),
      ui.row({ gap = 6, align = "center" }, {
        ui.row({ gap = 2, align = "center" }, swatches(theme)),
        ui.label({
          text = theme.description or "",
          fontSize = 11,
          color = "on_surface/0.65",
          maxWidth = 330,
        }),
      }),
    })
  end

  if status ~= "" then
    rows[#rows + 1] = ui.separator({})
    rows[#rows + 1] = ui.label({
      text = status,
      fontSize = 12,
      color = "on_surface/0.8",
      maxWidth = 390,
    })
  end

  panel.render(ui.column({ padding = 14, gap = 8 }, rows))
end

local function loadCurrent()
  run({ "noct", "theme", "show", "--json" }, function(ok, out)
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        current = decoded.id or ""
      end
    end
    render()
  end)
end

local function loadIndex()
  -- ISO/installed: /usr/share; --user installs: ~/.local/share.
  run({ "sh", "-c", 'for d in /usr/share/rakia/themes "$HOME/.local/share/rakia/themes"; do [ -f "$d/index.json" ] && { printf "%s" "$d"; exit 0; }; done; exit 1' }, function(baseOk, base)
    themes = {}
    themesBase = baseOk and base or THEMES_DIR
    run({ "cat", themesBase .. "/index.json" }, function(ok, out)
      if ok then
        local decoded = decode(out)
        if type(decoded) == "table" and type(decoded.themes) == "table" then
          themes = decoded.themes
        end
      end
      loadCurrent()
    end)
  end)
end

function apply(theme)
  if busy then
    return
  end
  busy = true
  status = tr("panel.applying_theme", { name = theme.name })
  render()
  run({ "noct", "theme", "apply", themesBase .. "/" .. theme.dir .. "/theme.json" }, function(ok, out)
    busy = false
    if ok then
      current = theme.id
      status = tr("panel.applied", { name = theme.name })
    else
      status = tr("panel.error", { message = out })
    end
    render()
  end)
end

function refresh()
  if busy then
    return
  end
  status = ""
  loadIndex()
end

render()
loadIndex()

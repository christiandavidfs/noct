--!nonstrict
-- Rakia Display: disposición, resolución, refresco y rotación de monitores.
-- Adaptado del plugin MIT "Umbriel Monitor Control" de muhammadessam.
--
-- Cada cambio llama a `noga-system`, que lo aplica en vivo con wlr-randr, lo
-- persiste en ~/.config/umbriel/config.toml y deja que Umbriel recargue.

local SYS = noctalia.fileExists("/usr/local/bin/noga-system") and "/usr/local/bin/noga-system" or "noga-system"

local snapshot = { available = false, outputs = {}, focused = nil }
local busy = false
local status = ""

local drafts = {}
local positionDrafts = {}
local render

local layout = require("./display-layout.luau")

local TRANSFORMS = { "normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270" }

local function rotationIndex(value)
  local live = value or "normal"
  for index, transform in ipairs(TRANSFORMS) do
    if transform == live then
      return index - 1
    end
  end
  return 0
end

local function rotationLabel(value, flippedWord)
  local mirrored = string.match(value, "^flipped%-?(%d*)$")
  if mirrored ~= nil then
    local degrees = mirrored == "" and "0" or mirrored
    return degrees .. "° " .. (flippedWord or "flipped")
  end
  local degrees = string.match(value, "^(%d+)$")
  if degrees ~= nil then
    return degrees .. "°"
  end
  if value == "normal" then
    return "0°"
  end
  return value
end

local MAP_WIDTH, MAP_HEIGHT = 400, 150
local MONITOR_COLORS = { "#7aa2f7", "#bb9af7", "#9ece6a", "#f7768e", "#e0af68", "#7dcfff" }

local function monitorColor(index)
  return MONITOR_COLORS[((index - 1) % #MONITOR_COLORS) + 1]
end

local function tr(key, subst)
  local value = noctalia.tr(key, subst)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return key
end

local function decode(text)
  local ok, value = pcall(noctalia.json.decode, text)
  if ok then
    return value
  end
  return nil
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
    done(false, "no se pudo ejecutar noga-system")
  end
end

local function rotationOptions()
  local labels = {}
  for _, value in ipairs(TRANSFORMS) do
    table.insert(labels, rotationLabel(value, tr("monitor.flipped")))
  end
  return labels
end

local function hzText(refreshMhz)
  local hz = refreshMhz / 1000
  local rounded = math.floor(hz + 0.5)
  if math.abs(hz - rounded) < 0.02 then
    return tostring(rounded)
  end
  return string.format("%.2f", hz)
end

local function modeId(mode)
  return `{mode.width}x{mode.height}@{hzText(mode.refresh_mhz)}`
end

-- The modes a draft selects, deduplicated: widths for the resolution list, and
-- refreshes for the selected resolution.
local function resolutions(modes)
  local seen, list = {}, {}
  for _, mode in ipairs(modes) do
    local key = `{mode.width}x{mode.height}`
    if not seen[key] then
      seen[key] = true
      table.insert(list, key)
    end
  end
  return list
end

local function refreshesFor(modes, resolution)
  local seen, list = {}, {}
  for _, mode in ipairs(modes) do
    if `{mode.width}x{mode.height}` == resolution then
      local key = hzText(mode.refresh_mhz)
      if not seen[key] then
        seen[key] = true
        table.insert(list, { label = key, mode = mode })
      end
    end
  end
  return list
end

local function draftFor(output)
  local draft = drafts[output.name]
  if draft ~= nil then
    return draft
  end
  local modes = output.modes or {}
  local current = nil
  for _, mode in ipairs(modes) do
    if mode.current == true then
      current = mode
      break
    end
  end
  current = current or modes[1]
  draft = {}
  if current ~= nil then
    draft.resolution = `{current.width}x{current.height}`
    draft.mode = modeId(current)
  end
  drafts[output.name] = draft
  return draft
end

local function request(value)
  if busy then
    return
  end
  if value.action == "refresh" then
    reload()
    return
  end
  busy = true
  status = ""
  render()
  local args = { SYS, "--json" }
  if value.action == "arrange" then
    args[#args + 1] = "output-place"
    args[#args + 1] = value.name
    args[#args + 1] = value.side
  elseif value.action == "place" then
    args[#args + 1] = "output-position"
    args[#args + 1] = value.name
    args[#args + 1] = tostring(value.x)
    args[#args + 1] = tostring(value.y)
  elseif value.action == "rotate" then
    args[#args + 1] = "output-transform"
    args[#args + 1] = value.name
    args[#args + 1] = value.transform
  elseif value.action == "set-mode" then
    args[#args + 1] = "output-mode"
    args[#args + 1] = value.name
    args[#args + 1] = value.mode
  else
    busy = false
    return
  end
  run(args, function(ok, out)
    busy = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        snapshot = decoded
        snapshot.available = true
        snapshot.focused = nil
        for _, output in ipairs(snapshot.outputs or {}) do
          if output.focused then
            snapshot.focused = output.name
          end
        end
        drafts = {}
        positionDrafts = {}
      else
        status = tr("monitor.parse_failed")
      end
    else
      status = tr("monitor.error", { message = out })
    end
    render()
  end)
end

-- Live position of an output as the two texts a field is seeded with.
local function positionFields(output)
  local position = output.position or {}
  return layout.coordinateText(position.x or 0), layout.coordinateText(position.y or 0)
end

local function positionDraft(output)
  local liveX, liveY = positionFields(output)
  local draft = positionDrafts[output.name]
  if draft == nil then
    draft = { x = liveX, y = liveY, seedX = liveX, seedY = liveY, gen = 0 }
    positionDrafts[output.name] = draft
  elseif draft.x == draft.seedX and draft.y == draft.seedY
    and (draft.seedX ~= liveX or draft.seedY ~= liveY) then
    -- untouched field, moved geometry: re-seed and force the input to take it
    draft.x, draft.y, draft.seedX, draft.seedY = liveX, liveY, liveX, liveY
    draft.gen = draft.gen + 1
  end
  return draft
end

-- Send the typed position, or mark the field invalid and re-render to say so.
local function submitPosition(output)
  local draft = positionDraft(output)
  local x = layout.coordinate(draft.x)
  local y = layout.coordinate(draft.y)
  if x == nil or y == nil then
    draft.invalid = true
    render()
    return
  end
  draft.invalid = false
  draft.x, draft.y = tostring(x), tostring(y)
  draft.seedX, draft.seedY = draft.x, draft.y
  request({ action = "place", name = output.name, x = x, y = y })
end

local function sectionTitle(text)
  return ui.label({ text = text, fontWeight = "bold", fontSize = 13 })
end

local PLACE_BUTTONS = {
  { side = "left", glyph = "arrow-bar-to-left", key = "monitor.place_left" },
  { side = "right", glyph = "arrow-bar-to-right", key = "monitor.place_right" },
  { side = "up", glyph = "arrow-bar-to-up", key = "monitor.place_up" },
  { side = "down", glyph = "arrow-bar-to-down", key = "monitor.place_down" },
}

local function outputCard(output)
  local modes = output.modes or {}
  local draft = draftFor(output)
  local liveTransform = output.transform or "normal"
  local resolutionsList = resolutions(modes)

  local resolutionIndex = 0
  for index, label in ipairs(resolutionsList) do
    if label == draft.resolution then
      resolutionIndex = index - 1
    end
  end

  local refreshList = refreshesFor(modes, draft.resolution or resolutionsList[1] or "")
  local refreshIndex = 0
  for index, entry in ipairs(refreshList) do
    if modeId(entry.mode) == draft.mode then
      refreshIndex = index - 1
    end
  end

  local currentText = nil
  for _, mode in ipairs(modes) do
    if mode.current == true then
      currentText = `{mode.width}x{mode.height} @ {hzText(mode.refresh_mhz)}Hz`
    end
  end

  local placeRow = {}
  for _, button in ipairs(PLACE_BUTTONS) do
    table.insert(placeRow, ui.button({
      glyph = button.glyph,
      tooltip = tr(button.key),
      variant = "outline",
      flexGrow = 1,
      enabled = busy ~= true,
      onClick = function()
        request({ action = "arrange", name = output.name, side = button.side })
      end,
    }))
  end

  -- Rotation: one pick, applied at once (see the header note). The key carries
  -- the live transform, so a select left showing a value whose request the
  -- service dropped re-seeds from the compositor's own answer.
  local rotateRow = ui.row({ gap = 6, align = "center" }, {
    ui.label({ text = tr("monitor.rotation"), color = "on_surface_variant", fontSize = 11, width = 54 }),
    ui.select({
      key = `rot-{output.name}-{liveTransform}`,
      options = rotationOptions(),
      selectedIndex = rotationIndex(liveTransform),
      flexGrow = 1,
      enabled = busy ~= true,
      onChange = function(index, _text)
        local value = TRANSFORMS[tonumber(index) + 1]
        if value ~= nil and value ~= liveTransform then
          request({ action = "rotate", name = output.name, transform = value })
        end
      end,
    }),
  })

  -- Exact position: the two logical-pixel coordinates Umbriel stores in the
  -- config, editable by hand next to the placement buttons. Enter or the
  -- crosshair sends them; the buttons stay the coarse move.
  local position = positionDraft(output)
  local positionRow = ui.row({ gap = 6, align = "center" }, {
    ui.label({ text = tr("monitor.position"), color = "on_surface_variant", fontSize = 11, width = 54 }),
    ui.input({
      key = `posx-{output.name}-{position.gen}`,
      value = position.x,
      placeholder = tr("monitor.position_x"),
      width = 80,
      controlSize = "sm",
      enabled = busy ~= true,
      submitOnEnter = true,
      onChange = function(value)
        position.x = tostring(value)
        position.invalid = false
      end,
      onSubmit = function()
        submitPosition(output)
      end,
    }),
    ui.input({
      key = `posy-{output.name}-{position.gen}`,
      value = position.y,
      placeholder = tr("monitor.position_y"),
      width = 80,
      controlSize = "sm",
      enabled = busy ~= true,
      submitOnEnter = true,
      onChange = function(value)
        position.y = tostring(value)
        position.invalid = false
      end,
      onSubmit = function()
        submitPosition(output)
      end,
    }),
    ui.button({
      glyph = "crosshair",
      tooltip = tr("monitor.apply_position"),
      variant = "outline",
      enabled = busy ~= true,
      onClick = function()
        submitPosition(output)
      end,
    }),
    ui.label({ text = tr("monitor.position_unit"), color = "on_surface_variant", fontSize = 10 }),
  })

  local children = {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "device-desktop", size = 18, color = output.enabled == true and "primary" or "on_surface_variant" }),
      ui.column({ gap = 0, flexGrow = 1 }, {
        ui.label({ text = output.name, fontWeight = "bold", fontSize = 13 }),
        ui.label({
          text = (output.description ~= nil and output.description ~= "") and output.description
            or (output.make or "") .. " " .. (output.model or ""),
          color = "on_surface_variant", fontSize = 11, maxWidth = 300, maxLines = 1,
        }),
      }),
      ui.label({ text = currentText or tr("monitor.off"), color = "on_surface_variant", fontSize = 11 }),
    }),

    ui.row({ gap = 6, align = "center" }, {
      ui.select({
        key = `res-{output.name}`,
        options = resolutionsList,
        selectedIndex = resolutionIndex,
        placeholder = tr("monitor.resolution"),
        flexGrow = 1,
        enabled = busy ~= true and #resolutionsList > 0,
        onChange = function(index, text)
          local fresh = draftFor(output)
          fresh.resolution = tostring(text)
          local options = refreshesFor(modes, tostring(text))
          fresh.mode = #options > 0 and modeId(options[1].mode) or nil
          drafts[output.name] = fresh
          render()
        end,
      }),
      ui.select({
        key = `hz-{output.name}`,
        options = (function()
          local labels = {}
          for _, entry in ipairs(refreshList) do
            table.insert(labels, entry.label .. " Hz")
          end
          return labels
        end)(),
        selectedIndex = refreshIndex,
        placeholder = tr("monitor.refresh"),
        width = 120,
        enabled = busy ~= true and #refreshList > 0,
        onChange = function(index, text)
          local entry = refreshList[tonumber(index) + 1]
          if entry ~= nil then
            local fresh = draftFor(output)
            fresh.mode = modeId(entry.mode)
            drafts[output.name] = fresh
            render()
          end
        end,
      }),
      ui.button({
        glyph = "check",
        tooltip = tr("monitor.apply"),
        variant = "primary",
        enabled = busy ~= true and draft.mode ~= nil,
        onClick = function()
          if draft.mode ~= nil then
            request({ action = "set-mode", name = output.name, mode = draft.mode })
          end
        end,
      }),
    }),

    ui.row({ gap = 6 }, placeRow),

    rotateRow,

    positionRow,
  }

  if position.invalid == true then
    table.insert(children, ui.label({
      text = tr("monitor.position_invalid"), color = "error", fontSize = 10,
    }))
  end

  return ui.column({ gap = 8, padding = 10, radius = 8, border = "outline_variant/0.4", borderWidth = 1 }, children)
end

-- The arrangement itself: every enabled output as a rectangle at its real
-- position, scaled to fit MAP_WIDTH x MAP_HEIGHT. Umbriel's y grows downward,
-- so an output placed above another draws above it, and a side-by-side pair
-- draws in one row. Boxes cannot hold text, so the legend underneath repeats
-- each monitor's name, mode and coordinates.
local function layoutMap(outputs)
  local rects = layout.rects(outputs)
  if #rects == 0 then
    return {}
  end
  local map = layout.map(rects, MAP_WIDTH, MAP_HEIGHT)
  local focused = snapshot.focused

  local colorOf = {}
  for index, rect in ipairs(rects) do
    colorOf[rect.name] = monitorColor(index)
  end

  local cells = {}
  local plan = layout.plan(map)
  for _, row in ipairs(plan.rows) do
    if row.offsetY > 0 then
      table.insert(cells, ui.spacer({ height = row.offsetY, flexGrow = 0 }))
    end
    local rowChildren = {}
    for _, item in ipairs(row.items) do
      if item.offsetX > 0 then
        table.insert(rowChildren, ui.spacer({ width = item.offsetX, flexGrow = 0 }))
      end
      local color = colorOf[item.name] or "primary"
      local stack = {}
      if item.offsetY > 0 then
        table.insert(stack, ui.spacer({ height = item.offsetY, flexGrow = 0 }))
      end
      table.insert(stack, ui.box({
        key = "map:" .. item.name,
        width = item.w,
        height = item.h,
        radius = 4,
        fill = color .. "AA",
        border = color,
        borderWidth = (item.name == focused) and 2 or 1,
      }))
      table.insert(rowChildren, ui.column({ gap = 0, padding = 0, width = item.w, height = row.height }, stack))
    end
    table.insert(cells, ui.row({ gap = 0, padding = 0, height = row.height, align = "start" }, rowChildren))
  end

  local legend = {}
  for index, rect in ipairs(rects) do
    local color = monitorColor(index)
    local mode = ""
    if rect.mode_width ~= nil then
      mode = `{rect.mode_width}x{rect.mode_height}`
      if rect.refresh_mhz ~= nil then
        mode = mode .. ` @ {hzText(rect.refresh_mhz)}Hz`
      end
    end
    table.insert(legend, ui.row({ gap = 8, align = "center" }, {
      ui.box({ width = 12, height = 12, radius = 3, fill = color .. "AA", border = color, borderWidth = 1 }),
      ui.label({ text = rect.name, fontSize = 11, fontWeight = "bold" }),
      ui.label({ text = mode, color = "on_surface_variant", fontSize = 11, flexGrow = 1 }),
      ui.label({ text = `{rect.x}, {rect.y}`, color = "on_surface_variant", fontSize = 11 }),
    }))
  end

  return {
    ui.column({
      width = MAP_WIDTH, height = MAP_HEIGHT, gap = 0, padding = 0, radius = 8,
      fill = "surface_container/0.3", border = "outline_variant/0.4", borderWidth = 1,
    }, cells),
    ui.column({ gap = 4 }, legend),
  }
end

function render()
  local header = ui.row({ align = "center", gap = 8 }, {
    ui.glyph({ name = "device-desktop", size = 20, color = "primary" }),
    ui.label({ text = tr("monitor.title"), fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
    ui.button({ glyph = "refresh", variant = "ghost", tooltip = tr("monitor.refresh_state"), onClick = "onRefresh" }),
    ui.button({ glyph = "close", variant = "ghost", onClick = "onCloseClicked" }),
  })

  if snapshot.available ~= true then
    panel.render(ui.column({ flexGrow = 1, gap = 8, padding = 10 }, {
      header,
      ui.row({ gap = 10, align = "center", padding = 10, radius = 8, fill = "surface_container/0.35" }, {
        ui.glyph({ name = "alert-triangle", size = 20, color = "error" }),
        ui.label({
          text = busy and tr("monitor.loading") or tr("monitor.unavailable"),
          color = "on_surface_variant",
          fontSize = 12,
          flexGrow = 1,
        }),
      }),
    }))
    return
  end

  local children = { header }
  if busy == true then
    table.insert(children, ui.label({ text = tr("monitor.busy"), color = "primary", fontSize = 12 }))
  end
  if status ~= "" then
    table.insert(children, ui.label({ text = status, color = "error", fontSize = 11 }))
  end

  table.insert(children, sectionTitle(tr("monitor.layout")))
  for _, node in ipairs(layoutMap(snapshot.outputs or {})) do
    table.insert(children, node)
  end

  table.insert(children, sectionTitle(tr("monitor.monitors")))
  local shown = 0
  for _, output in ipairs(snapshot.outputs or {}) do
    table.insert(children, outputCard(output))
    shown += 1
  end
  if shown == 0 then
    table.insert(children, ui.label({ text = tr("monitor.no_outputs"), color = "on_surface_variant", fontSize = 12 }))
  end

  table.insert(children, ui.label({
    text = tr("monitor.persist_note"), color = "on_surface_variant", fontSize = 10, opacity = 0.8,
  }))

  panel.render(ui.scroll({ flexGrow = 1, gap = 10, padding = 10 }, children))
end

function reload()
  if busy then
    return
  end
  busy = true
  status = ""
  render()
  run({ SYS, "--json", "outputs" }, function(ok, out)
    busy = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        snapshot = decoded
        snapshot.available = true
        snapshot.focused = nil
        for _, output in ipairs(snapshot.outputs or {}) do
          if output.focused then
            snapshot.focused = output.name
          end
        end
        drafts = {}
        positionDrafts = {}
        status = ""
      else
        snapshot = { available = false, outputs = {}, focused = nil }
        status = tr("monitor.parse_failed")
      end
    else
      snapshot = { available = false, outputs = {}, focused = nil }
      status = tr("monitor.unavailable")
    end
    render()
  end)
end

function onRefresh()
  reload()
end

function onCloseClicked()
  panel.close()
end

function onOpen(_context)
  drafts = {}
  positionDrafts = {}
  status = ""
  reload()
end

--!nonstrict
-- Rakia Snapshots: crea, revisa y restaura snapshots de snapper/btrfs.

local SYS = noctalia.fileExists("/usr/local/bin/noga-system") and "/usr/local/bin/noga-system" or "noga-system"
local CACHE = "/run/noga-system/snapshots.json"
local data = nil
local status = ""
local busy = false
local pending = nil
local showAll = false
local inputKey = 0
local newDescription = ""
local keepCount = 10
local keepOptions = { 5, 10, 20, 30 }
local selected = {}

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
    done(false, "no se pudo ejecutar " .. SYS)
  end
end

local function decode(text)
  local ok, value = pcall(noctalia.json.decode, text)
  if ok then
    return value
  end
  return nil
end

local function fmtDuration(seconds)
  if type(seconds) ~= "number" then
    return "?"
  end
  local days = math.floor(seconds / 86400)
  local hours = math.floor((seconds % 86400) / 3600)
  local minutes = math.floor((seconds % 3600) / 60)
  if days > 0 then
    return string.format("%dd %dh", days, hours)
  end
  if hours > 0 then
    return string.format("%dh %dm", hours, minutes)
  end
  return string.format("%dm", minutes)
end

local function muted(text, size)
  return ui.label({ text = text, fontSize = size or 11, color = "on_surface/0.6", maxLines = 1 })
end

local function section(title, icon, children, color)
  local rows = {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = icon, size = 15, color = color or "primary" }),
      ui.label({ text = title, fontSize = 11, fontWeight = "bold", color = "on_surface/0.78" }),
    }),
  }
  for _, child in ipairs(children) do
    rows[#rows + 1] = child
  end
  return ui.column({
    gap = 8,
    padding = 12,
    radius = 14,
    fill = "surface_container/0.55",
    border = true,
    borderWidth = 1,
  }, rows)
end

local function cleanupSelection(items, keep)
  local ordered = {}
  for _, item in ipairs(items or {}) do
    ordered[#ordered + 1] = item
  end
  table.sort(ordered, function(a, b)
    return (a.number or 0) < (b.number or 0)
  end)
  if #ordered == 0 then
    return {}
  end

  keep = math.max(1, keep or 10)
  local protected = {
    [ordered[1].number] = true,
    [ordered[#ordered].number] = true,
  }
  local start = math.max(1, #ordered - keep + 1)
  for index = start, #ordered do
    protected[ordered[index].number] = true
  end
  for _, item in ipairs(ordered) do
    if item.important or item.active or item.default then
      protected[item.number] = true
    end
  end

  local changed = true
  while changed do
    changed = false
    for _, item in ipairs(ordered) do
      local partners = { item.pre_number, item.post_number }
      if protected[item.number] then
        for _, partner in ipairs(partners) do
          if partner ~= nil and not protected[partner] then
            protected[partner] = true
            changed = true
          end
        end
      else
        for _, partner in ipairs(partners) do
          if partner ~= nil and protected[partner] then
            protected[item.number] = true
            changed = true
            break
          end
        end
      end
    end
  end

  local candidates = {}
  for _, item in ipairs(ordered) do
    if not protected[item.number] then
      candidates[#candidates + 1] = item
    end
  end
  return candidates
end

local function selectedNumbers()
  local numbers = {}
  for number in pairs(selected) do
    numbers[#numbers + 1] = number
  end
  table.sort(numbers)
  return numbers
end

local function partnersOf(number)
  for _, snap in ipairs((data and data.snapshots) or {}) do
    if snap.number == number then
      return snap.pre_number, snap.post_number
    end
  end
  return nil, nil
end

local function pruneSelected()
  local alive = {}
  for _, snap in ipairs((data and data.snapshots) or {}) do
    alive[snap.number] = true
  end
  for number in pairs(selected) do
    if not alive[number] then
      selected[number] = nil
    end
  end
end

local function protectedSet()
  local ordered = {}
  for _, item in ipairs((data and data.snapshots) or {}) do
    ordered[#ordered + 1] = item
  end
  table.sort(ordered, function(a, b)
    return (a.number or 0) < (b.number or 0)
  end)
  local protected = {}
  if #ordered > 0 then
    protected[ordered[1].number] = true
    protected[ordered[#ordered].number] = true
  end
  for _, item in ipairs(ordered) do
    if item.important or item.active or item.default then
      protected[item.number] = true
    end
  end
  local changed = true
  while changed do
    changed = false
    for _, item in ipairs(ordered) do
      local partners = { item.pre_number, item.post_number }
      if protected[item.number] then
        for _, partner in ipairs(partners) do
          if partner ~= nil and not protected[partner] then
            protected[partner] = true
            changed = true
          end
        end
      else
        for _, partner in ipairs(partners) do
          if partner ~= nil and protected[partner] then
            protected[item.number] = true
            changed = true
            break
          end
        end
      end
    end
  end
  return protected
end

local function pendingCard()
  local title, detail, accept
  if pending.action == "restore" then
    title = tr("confirm.restore_title", { number = pending.number })
    detail = tr("confirm.restore")
    accept = tr("confirm.restore_yes")
  elseif pending.action == "cleanup" then
    local count = pending.numbers and #pending.numbers or 0
    title = tr("confirm.cleanup_title", { count = count })
    detail = tr("confirm.cleanup", { count = count, keep = pending.keep or keepCount })
    accept = tr("confirm.cleanup_yes", { count = count })
  elseif pending.action == "delete-many" then
    local numbers = pending.numbers or {}
    local labels = {}
    for index = 1, math.min(#numbers, 8) do
      labels[#labels + 1] = "#" .. tostring(numbers[index])
    end
    local list = table.concat(labels, ", ")
    if #numbers > 8 then
      list = list .. "…"
    end
    title = tr("confirm.selected_title", { count = #numbers })
    detail = tr("confirm.selected", { numbers = list })
    accept = tr("confirm.selected_yes", { count = #numbers })
  else
    title = tr("confirm.delete_title", { number = pending.number })
    detail = tr("confirm.delete")
    accept = tr("confirm.delete_yes")
  end
  return section(title, "alert-triangle", {
    ui.label({ text = detail, fontSize = 12, color = "on_surface/0.85", maxLines = 4 }),
    ui.row({ gap = 6, justify = "end" }, {
      ui.button({ text = tr("action.cancel"), variant = "ghost", controlSize = "sm", enabled = not busy, onClick = "cancelPending" }),
      ui.button({ text = accept, variant = "destructive", controlSize = "sm", enabled = not busy, onClick = "confirmPending" }),
    }),
  }, "error")
end

local function createCard()
  return section(tr("create.title"), "plus", {
    ui.row({ gap = 6, align = "center" }, {
      ui.input({
        key = "desc-" .. inputKey,
        placeholder = tr("create.placeholder"),
        controlSize = "sm",
        flexGrow = 1,
        enabled = not busy,
        onChange = function(value)
          newDescription = value
        end,
        onSubmit = "createSnapshot",
      }),
      ui.button({
        text = tr("create.button"),
        variant = "primary",
        controlSize = "sm",
        enabled = not busy,
        onClick = "createSnapshot",
      }),
    }),
    muted(tr("create.hint"), 10),
  })
end

local function snapshotRow(snap, protected)
  local isSelected = selected[snap.number] == true
  local header = {}
  if protected[snap.number] then
    header[#header + 1] = ui.button({
      glyph = "lock",
      variant = "ghost",
      enabled = false,
      tooltip = tr("select.protected"),
    })
  else
    header[#header + 1] = ui.button({
      glyph = isSelected and "square-check" or "square",
      variant = isSelected and "primary" or "ghost",
      tooltip = tr("select.toggle"),
      enabled = not busy,
      onClick = function()
        toggleSelected(snap.number)
      end,
    })
  end
  header[#header + 1] = ui.label({ text = "#" .. tostring(snap.number), fontSize = 12, fontWeight = "bold", color = "primary" })
  if snap.important then
    header[#header + 1] = ui.glyph({ name = "star", size = 12, color = "primary" })
  end
  local description = snap.description
  if description == nil or description == "" then
    description = tr("list.no_description")
  end
  header[#header + 1] = ui.label({ text = description, fontSize = 11, maxLines = 1, flexGrow = 1 })
  header[#header + 1] = ui.button({
    glyph = "history",
    variant = "ghost",
    tooltip = tr("list.restore"),
    enabled = not busy,
    onClick = function()
      askRestore(snap)
    end,
  })
  header[#header + 1] = ui.button({
    glyph = "trash",
    variant = "ghost",
    tooltip = protected[snap.number] and tr("select.protected") or tr("list.delete"),
    enabled = not busy and not protected[snap.number],
    onClick = function()
      askDelete(snap)
    end,
  })

  local meta = snap.date or "?"
  if snap.type and snap.type ~= "" then
    meta = meta .. " · " .. tostring(snap.type)
  end
  return ui.column({
    gap = 4,
    padding = 10,
    radius = 12,
    fill = isSelected and "primary/0.12" or "surface_container_high/0.55",
  }, {
    ui.row({ gap = 6, align = "center" }, header),
    muted(meta, 10),
  })
end

local function listCard()
  local items = data.snapshots or {}
  local protected = protectedSet()
  local children = {}
  if #items == 0 then
    children[#children + 1] = ui.label({ text = tr("panel.empty"), fontSize = 12, color = "on_surface/0.8" })
    children[#children + 1] = muted(tr("panel.empty_hint"), 10)
  else
    local limit = showAll and #items or math.min(#items, 10)
    for index = 1, limit do
      local snap = items[index]
      if snap ~= nil then
        children[#children + 1] = snapshotRow(snap, protected)
      end
    end
    if #items > 10 then
      children[#children + 1] = ui.button({
        text = showAll and tr("list.less") or tr("list.more", { count = #items - 10 }),
        glyph = showAll and "chevron-up" or "chevron-down",
        variant = "ghost",
        controlSize = "sm",
        onClick = "toggleList",
      })
    end
  end
  return section(tr("list.title"), "stack-2", children)
end

local function cleanupCard()
  local keepButtons = {
    ui.label({ text = tr("cleanup.keep"), fontSize = 11, color = "on_surface/0.7" }),
  }
  for _, option in ipairs(keepOptions) do
    keepButtons[#keepButtons + 1] = ui.button({
      text = tostring(option),
      variant = keepCount == option and "primary" or "ghost",
      controlSize = "sm",
      tooltip = tr("cleanup.keep_option", { count = option }),
      enabled = not busy,
      onClick = function()
        setKeep(option)
      end,
    })
  end
  local candidates = cleanupSelection((data and data.snapshots) or {}, keepCount)
  local preview
  if #candidates == 0 then
    preview = tr("cleanup.preview_none")
  else
    preview = tr("cleanup.preview", { count = #candidates })
  end
  return section(tr("cleanup.title"), "trash", {
    ui.label({ text = tr("cleanup.hint"), fontSize = 11, color = "on_surface/0.7", maxLines = 3 }),
    ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.row({ gap = 4, align = "center" }, keepButtons),
      ui.button({
        text = tr("cleanup.review"),
        variant = "outline",
        controlSize = "sm",
        enabled = not busy and #candidates > 0,
        onClick = "askCleanup",
      }),
    }),
    muted(preview, 10),
  })
end

local function selectionCard()
  local numbers = selectedNumbers()
  if #numbers == 0 then
    return nil
  end
  local labels = {}
  for index = 1, math.min(#numbers, 8) do
    labels[#labels + 1] = "#" .. tostring(numbers[index])
  end
  local list = table.concat(labels, ", ")
  if #numbers > 8 then
    list = list .. "…"
  end
  return section(tr("select.title"), "checklist", {
    ui.label({ text = tr("select.count", { count = #numbers }), fontSize = 12 }),
    muted(list, 10),
    ui.row({ gap = 6, justify = "end" }, {
      ui.button({ text = tr("select.clear"), variant = "ghost", controlSize = "sm", enabled = not busy, onClick = "clearSelected" }),
      ui.button({ text = tr("select.delete"), variant = "destructive", controlSize = "sm", enabled = not busy, onClick = "askDeleteSelected" }),
    }),
  })
end

local function infoCard()
  return section(tr("info.title"), "help-circle", {
    ui.label({ text = tr("info.text"), fontSize = 11, color = "on_surface/0.7", maxLines = 5 }),
  })
end

local function cacheCard()
  return section(tr("panel.no_cache"), "database-off", {
    ui.label({ text = tr("panel.no_cache_hint"), fontSize = 12, color = "on_surface/0.8", maxLines = 4 }),
    ui.row({ gap = 6, justify = "end" }, {
      ui.button({
        text = tr("panel.fetch"),
        variant = "outline",
        controlSize = "sm",
        enabled = not busy,
        onClick = "fetchSnapshots",
      }),
    }),
  })
end

local function render()
  local rows = {}

  rows[#rows + 1] = ui.row({ align = "center", justify = "space_between" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "history", size = 18, color = "primary" }),
      ui.label({ text = tr("panel.title"), fontSize = 16, fontWeight = "bold" }),
    }),
    ui.row({ gap = 2, align = "center" }, {
      ui.button({ glyph = "refresh", variant = "ghost", tooltip = tr("panel.refresh"), enabled = not busy, onClick = "refreshCache" }),
      ui.button({ glyph = "close", variant = "ghost", onClick = "closePanel" }),
    }),
  })

  local subtitle
  if data then
    subtitle = tr("panel.subtitle", { config = data.config or "root", count = data.count or 0 })
    if data.generated then
      subtitle = subtitle .. " · " .. tr("panel.updated", { time = fmtDuration(math.max(0, os.time() - data.generated)) })
    end
  else
    subtitle = tr("panel.no_cache")
  end
  rows[#rows + 1] = muted(subtitle, 11)

  local body = {}
  if data == nil then
    body[#body + 1] = cacheCard()
  else
    if pending ~= nil then
      body[#body + 1] = pendingCard()
    end
    body[#body + 1] = createCard()
    body[#body + 1] = cleanupCard()
    local selection = selectionCard()
    if selection ~= nil then
      body[#body + 1] = selection
    end
    body[#body + 1] = listCard()
    body[#body + 1] = infoCard()
  end

  rows[#rows + 1] = ui.scroll({ flexGrow = 1, gap = 10 }, body)
  if data and #(data.snapshots or {}) > 4 then
    rows[#rows + 1] = muted(tr("panel.scroll_hint"), 10)
  end

  if status ~= "" then
    rows[#rows + 1] = ui.label({ text = status, fontSize = 11, color = "on_surface/0.7", maxLines = 3 })
  end

  panel.render(ui.column({ padding = 14, gap = 8, flexGrow = 1 }, rows))
end

local function loadCache()
  local raw = noctalia.readFile(CACHE)
  if raw == nil then
    data = nil
    selected = {}
    render()
    return
  end
  local decoded = decode(raw)
  if type(decoded) ~= "table" then
    data = nil
    selected = {}
    status = tr("panel.bad_json")
    render()
    return
  end
  data = decoded
  pruneSelected()
  render()
end

function closePanel()
  panel.close()
end

function refreshCache()
  if busy then
    return
  end
  loadCache()
  status = tr("panel.refreshed")
  render()
end

function fetchSnapshots()
  if busy then
    return
  end
  busy = true
  status = tr("panel.loading")
  render()
  run({ "pkexec", SYS, "--json", "snapshots", "--cache" }, function(ok, out)
    busy = false
    if not ok then
      status = tr("panel.error", { message = out })
      render()
      return
    end
    local decoded = decode(out)
    if type(decoded) ~= "table" then
      status = tr("panel.bad_json")
      render()
      return
    end
    data = decoded
    pruneSelected()
    status = ""
    render()
  end)
end

function createSnapshot()
  if busy then
    return
  end
  local description = newDescription
  if description == nil or description == "" then
    description = tr("create.default")
  end
  busy = true
  status = tr("create.working")
  render()
  run({ "pkexec", SYS, "--json", "snapshot-create", "--description", description }, function(ok, out)
    busy = false
    if not ok then
      status = tr("panel.error", { message = out })
      render()
      return
    end
    local decoded = decode(out)
    if type(decoded) ~= "table" then
      status = tr("panel.bad_json")
      render()
      return
    end
    newDescription = ""
    inputKey = inputKey + 1
    status = tr("create.done", { number = decoded.number })
    loadCache()
  end)
end

function toggleSelected(number)
  local wanted = selected[number] ~= true
  selected[number] = wanted and true or nil
  local pre, post = partnersOf(number)
  for _, partner in ipairs({ pre, post }) do
    if partner ~= nil then
      selected[partner] = wanted and true or nil
    end
  end
  render()
end

function clearSelected()
  selected = {}
  render()
end

function askDeleteSelected()
  if busy then
    return
  end
  local numbers = selectedNumbers()
  if #numbers == 0 then
    return
  end
  pending = { action = "delete-many", numbers = numbers }
  render()
end

function setKeep(option)
  keepCount = option
  render()
end

function askCleanup()
  if busy then
    return
  end
  local items = (data and data.snapshots) or {}
  local candidates = cleanupSelection(items, keepCount)
  if #candidates == 0 then
    status = tr("cleanup.none", { keep = keepCount })
    render()
    return
  end
  local numbers = {}
  for _, snap in ipairs(candidates) do
    numbers[#numbers + 1] = snap.number
  end
  pending = { action = "cleanup", keep = keepCount, numbers = numbers }
  render()
end

function askRestore(snap)
  if busy then
    return
  end
  pending = { action = "restore", number = snap.number, description = snap.description }
  render()
end

function askDelete(snap)
  if busy then
    return
  end
  local numbers = { snap.number }
  local pre, post = partnersOf(snap.number)
  for _, partner in ipairs({ pre, post }) do
    if partner ~= nil then
      numbers[#numbers + 1] = partner
    end
  end
  if #numbers > 1 then
    pending = { action = "delete-many", numbers = numbers }
  else
    pending = { action = "delete", number = snap.number, description = snap.description }
  end
  render()
end

function cancelPending()
  pending = nil
  render()
end

function confirmPending()
  if busy or pending == nil then
    return
  end
  local action = pending.action
  local number = pending.number
  local keep = pending.keep
  local cleanupCount = pending.numbers and #pending.numbers or 0
  busy = true
  if action == "cleanup" then
    status = tr("cleanup.working", { count = cleanupCount })
  elseif action == "delete-many" then
    status = tr("delete.working_many", { count = cleanupCount })
  elseif action == "restore" then
    status = tr("restore.working", { number = number })
  else
    status = tr("delete.working", { number = number })
  end
  render()

  if action == "delete-many" then
    local args = { "pkexec", SYS, "--json", "snapshot-delete" }
    for _, value in ipairs(pending.numbers or {}) do
      args[#args + 1] = tostring(value)
    end
    pending = nil
    run(args, function(ok, out)
      busy = false
      if not ok then
        status = tr("panel.error", { message = out })
        render()
        return
      end
      local decoded = decode(out)
      if type(decoded) ~= "table" then
        status = tr("panel.bad_json")
        render()
        return
      end
      local deleted = decoded.deleted or {}
      local failed = decoded.failed or {}
      if #failed > 0 then
        status = tr("delete.partial", { deleted = #deleted, failed = #failed })
      else
        status = tr("delete.done_many", { count = #deleted })
      end
      selected = {}
      loadCache()
    end)
    return
  end

  if action == "cleanup" then
    pending = nil
    run({ "pkexec", SYS, "--json", "snapshot-cleanup", "--keep", tostring(keep) }, function(ok, out)
      busy = false
      if not ok then
        status = tr("panel.error", { message = out })
        render()
        return
      end
      local decoded = decode(out)
      if type(decoded) ~= "table" then
        status = tr("panel.bad_json")
        render()
        return
      end
      local deleted = decoded.deleted or {}
      local failed = decoded.failed or {}
      if #failed > 0 then
        status = tr("cleanup.partial", { deleted = #deleted, failed = #failed })
      elseif #deleted == 0 then
        status = tr("cleanup.none", { keep = keep })
      else
        status = tr("cleanup.done", { count = #deleted })
      end
      loadCache()
    end)
    return
  end

  local command = action == "restore" and "snapshot-restore" or "snapshot-delete"
  run({ "pkexec", SYS, "--json", command, tostring(number) }, function(ok, out)
    busy = false
    pending = nil
    if not ok then
      status = tr("panel.error", { message = out })
      render()
      return
    end
    local decoded = decode(out)
    if type(decoded) ~= "table" then
      status = tr("panel.bad_json")
      render()
      return
    end
    if action == "restore" then
      if (decoded.changed or 0) == 0 then
        status = tr("restore.nothing", { number = number })
      else
        status = tr("restore.done", { number = number, changes = decoded.changed or 0 })
      end
    else
      status = tr("delete.done", { number = number })
    end
    selected[number] = nil
    loadCache()
  end)
end

function toggleList()
  showAll = not showAll
  render()
end

render()
loadCache()

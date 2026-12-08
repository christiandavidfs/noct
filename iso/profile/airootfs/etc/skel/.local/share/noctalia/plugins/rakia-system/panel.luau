--!nonstrict
-- Rakia System: estado del sistema, actualizaciones y reinicio pendiente.

local SYS = noctalia.fileExists("/usr/local/bin/noga-system") and "/usr/local/bin/noga-system" or "noga-system"
local data = nil
local display = nil
local updates = nil
local status = ""
local busy = false
local checking = false
local displayLoading = false
local displayBusy = false
local showAllUpdates = false
local showAllFailed = false
local confirmReboot = false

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

local function fmtBytes(n)
  if type(n) ~= "number" then
    return "?"
  end
  local units = { "B", "KB", "MB", "GB", "TB" }
  local index = 1
  local value = n
  while value >= 1024 and index < #units do
    value = value / 1024
    index = index + 1
  end
  if index == 1 then
    return string.format("%d %s", value, units[index])
  end
  return string.format("%.1f %s", value, units[index])
end

local function fmtDuration(seconds)
  if type(seconds) ~= "number" then
    return "?"
  end
  local days = math.floor(seconds / 86400)
  local hours = math.floor((seconds % 86400) / 3600)
  local minutes = math.floor((seconds % 3600) / 60)
  if days > 0 then
    return string.format("%dd %dh %dm", days, hours, minutes)
  end
  if hours > 0 then
    return string.format("%dh %dm", hours, minutes)
  end
  return string.format("%dm", minutes)
end

local function fmtPercent(fraction)
  if type(fraction) ~= "number" then
    return "?"
  end
  return string.format("%d%%", math.floor(fraction * 100 + 0.5))
end

local function fmtDate(epoch)
  if type(epoch) ~= "number" or epoch <= 0 then
    return "?"
  end
  local ok, value = pcall(os.date, "%Y-%m-%d %H:%M", epoch)
  return ok and value or "?"
end

local function muted(text, size)
  return ui.label({ text = text, fontSize = size or 11, color = "on_surface/0.6", maxLines = 1 })
end

local function section(title, icon, children)
  local rows = {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = icon, size = 15, color = "primary" }),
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

local function usageRow(label, info)
  if info == nil then
    return ui.row({ justify = "space_between" }, { ui.label({ text = label, fontSize = 12 }), muted("?") })
  end
  return ui.column({ gap = 4 }, {
    ui.row({ justify = "space_between", align = "center" }, {
      ui.label({ text = label, fontSize = 12 }),
      muted(string.format("%s · %s / %s", fmtPercent(info.fraction), fmtBytes(info.used), fmtBytes(info.total))),
    }),
    ui.progress({ progress = info.fraction or 0, height = 6, radius = 3 }),
  })
end

local function rebootCard()
  local reasons = {}
  for _, reason in ipairs(data.reboot.reasons or {}) do
    reasons[#reasons + 1] = tr("reboot.reason." .. reason)
  end
  local detail = #reasons > 0 and table.concat(reasons, " · ") or tr("reboot.detail")

  local children = {
    ui.label({ text = detail, fontSize = 12, color = "on_surface/0.8", maxLines = 2 }),
  }
  if confirmReboot then
    children[#children + 1] = ui.row({ gap = 6, justify = "end" }, {
      ui.button({ text = tr("action.cancel"), variant = "ghost", controlSize = "sm", onClick = "cancelReboot" }),
      ui.button({ text = tr("reboot.confirm"), variant = "destructive", controlSize = "sm", onClick = "doReboot" }),
    })
  else
    children[#children + 1] = ui.row({ gap = 6, justify = "end" }, {
      ui.button({ text = tr("reboot.now"), variant = "outline", controlSize = "sm", onClick = "askReboot" }),
    })
  end
  return section(tr("reboot.title"), "alert-triangle", children)
end

local function updatesCard()
  local children = {}

  if checking then
    children[#children + 1] = ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "refresh", size = 14, color = "primary" }),
      muted(tr("updates.checking"), 12),
    })
  elseif updates == nil then
    children[#children + 1] = ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      muted(tr("updates.unknown"), 12),
      ui.button({ text = tr("updates.check"), variant = "outline", controlSize = "sm", onClick = "refreshUpdates" }),
    })
  elseif updates.error then
    children[#children + 1] = ui.label({
      text = tr("updates.error", { message = updates.error }),
      fontSize = 12,
      color = "error",
      maxLines = 2,
    })
    children[#children + 1] = ui.row({ gap = 6, justify = "end" }, {
      ui.button({ text = tr("updates.retry"), variant = "outline", controlSize = "sm", onClick = "refreshUpdates" }),
    })
  elseif (updates.count or 0) == 0 then
    children[#children + 1] = ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = "circle-check", size = 15, color = "primary" }),
        ui.label({ text = tr("updates.none"), fontSize = 12 }),
      }),
      ui.button({ text = tr("updates.check_again"), variant = "ghost", controlSize = "sm", onClick = "refreshUpdates" }),
    })
  else
    children[#children + 1] = ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.column({ gap = 1 }, {
        ui.label({
          text = updates.count == 1 and tr("updates.one") or tr("updates.count", { count = updates.count }),
          fontSize = 14,
          fontWeight = "bold",
          color = "primary",
        }),
        muted(tr("updates.hint"), 11),
      }),
      ui.button({ text = tr("updates.apply"), variant = "primary", controlSize = "sm", onClick = "startUpdate" }),
    })

    local packages = updates.packages or {}
    local limit = showAllUpdates and #packages or math.min(#packages, 5)
    for index = 1, limit do
      local pkg = packages[index]
      if pkg ~= nil then
        children[#children + 1] = ui.row({ gap = 8, align = "center", justify = "space_between" }, {
          ui.label({ text = pkg.name or "?", fontSize = 11, maxLines = 1 }),
          muted(pkg.to or "", 10),
        })
      end
    end
    if #packages > 5 then
      children[#children + 1] = ui.button({
        text = showAllUpdates and tr("updates.less") or tr("updates.more", { count = #packages - 5 }),
        glyph = showAllUpdates and "chevron-up" or "chevron-down",
        variant = "ghost",
        controlSize = "sm",
        onClick = "toggleUpdates",
      })
    end
    if not showAllUpdates then
      children[#children + 1] = ui.row({ gap = 6, justify = "end" }, {
        ui.button({ text = tr("updates.check_again"), variant = "ghost", controlSize = "sm", onClick = "refreshUpdates" }),
      })
    end
  end

  local last = data.last_update
  if updates and updates.checked then
    local age = updates.age
    if age == nil then
      age = math.max(0, os.time() - updates.checked)
    end
    children[#children + 1] = muted(tr("updates.checked", { time = fmtDuration(age) }), 10)
  end
  if last and last.when then
    local line = tr("updates.last", { date = fmtDate(last.when), count = last.packages or 0 })
    if last.snapshot then
      line = line .. " · " .. tr("updates.snapshot", { number = last.snapshot })
    end
    children[#children + 1] = muted(line, 10)
  end

  return section(tr("updates.title"), "cloud-download", children)
end

local function kernelCard()
  local kernel = data.kernel
  local children = {}

  children[#children + 1] = ui.row({ gap = 8, justify = "space_between", align = "center" }, {
    muted(tr("kernel.running"), 11),
    ui.label({ text = kernel.running or "?", fontSize = 11, maxLines = 1 }),
  })

  local defaultLabel = kernel.default_version or kernel.default or "?"
  children[#children + 1] = ui.row({ gap = 8, justify = "space_between", align = "center" }, {
    muted(tr("kernel.default"), 11),
    ui.label({
      text = kernel.default or "?",
      fontSize = 11,
      color = kernel.default_is_running and "on_surface" or "primary",
      maxLines = 1,
    }),
  })
  if not kernel.default_is_running and kernel.default ~= nil then
    children[#children + 1] = ui.label({
      text = tr("kernel.mismatch", { version = defaultLabel }),
      fontSize = 11,
      color = "primary",
      maxLines = 2,
    })
  end
  if kernel.pending_update then
    children[#children + 1] = ui.label({
      text = tr("kernel.pending", { version = kernel.pending_update }),
      fontSize = 11,
      color = "on_surface/0.8",
      maxLines = 2,
    })
  end

  children[#children + 1] = ui.row({ gap = 8, justify = "space_between", align = "center" }, {
    muted(tr("kernel.bootloader"), 11),
    ui.label({ text = kernel.bootloader or "?", fontSize = 11, color = "on_surface/0.8" }),
  })
  children[#children + 1] = ui.row({ gap = 6, justify = "end" }, {
    ui.button({ text = tr("kernel.change"), variant = "outline", controlSize = "sm", onClick = "openBoot" }),
  })

  return section(tr("kernel.title"), "cpu", children)
end

local function systemCard()
  local system = data.system or {}
  local children = {
    usageRow(tr("system.memory"), system.memory),
    usageRow(tr("system.disk"), system.disk),
  }
  local load = system.load or {}
  if #load >= 3 then
    children[#children + 1] = muted(tr("system.load", {
      one = string.format("%.2f", load[1]),
      five = string.format("%.2f", load[2]),
      fifteen = string.format("%.2f", load[3]),
    }), 10)
  end
  return section(tr("system.title"), "chart-pie", children)
end

local function hardwareCard()
  local children = {}
  local gpus = data.gpu or {}
  if #gpus == 0 then
    children[#children + 1] = muted(tr("hardware.none"), 11)
  end
  for _, gpu in ipairs(gpus) do
    if not gpu.summary then
      children[#children + 1] = ui.column({ gap = 1 }, {
        ui.label({ text = gpu.name or "?", fontSize = 11, maxLines = 1 }),
        muted(tr("hardware.driver", { driver = gpu.driver or "?" }), 10),
      })
    end
  end
  return section(tr("hardware.title"), "device-desktop", children)
end

local function servicesCard()
  local failed = (data.system and data.system.failed) or {}
  local children = {}
  if #failed == 0 then
    children[#children + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = "circle-check", size = 14, color = "primary" }),
      ui.label({ text = tr("services.none"), fontSize = 12 }),
    })
  else
    children[#children + 1] = ui.label({
      text = #failed == 1 and tr("services.one") or tr("services.count", { count = #failed }),
      fontSize = 12,
      color = "error",
    })
    local limit = showAllFailed and #failed or math.min(#failed, 3)
    for index = 1, limit do
      local unit = failed[index]
      if unit ~= nil then
        local description = unit.description
        if description == nil or description == "" then
          description = unit.unit or ""
        end
        children[#children + 1] = ui.column({ gap = 1 }, {
          ui.label({ text = unit.unit or "?", fontSize = 11, maxLines = 1 }),
          muted(description, 10),
        })
      end
    end
    if #failed > 3 then
      children[#children + 1] = ui.button({
        text = showAllFailed and tr("services.less") or tr("services.more", { count = #failed - 3 }),
        glyph = showAllFailed and "chevron-up" or "chevron-down",
        variant = "ghost",
        controlSize = "sm",
        onClick = "toggleFailed",
      })
    end
  end
  return section(tr("services.title"), "server", children)
end

local function securityCard()
  local security = data.security or {}
  local children = {}

  local firewall = security.firewall or {}
  local firewallOn = firewall.state == "active"
  children[#children + 1] = ui.row({ gap = 8, justify = "space_between", align = "center" }, {
    ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = firewallOn and "shield-check" or "shield-off", size = 14, color = firewallOn and "primary" or "on_surface/0.6" }),
      ui.label({ text = tr("security.firewall"), fontSize = 11 }),
    }),
    ui.label({
      text = firewallOn and tr("security.active") or (firewall.state == "unknown" and tr("security.unknown") or tr("security.inactive")),
      fontSize = 11,
      color = firewallOn and "primary" or "on_surface/0.7",
    }),
  })

  local secure = security.secure_boot or {}
  local state = secure.state or "unknown"
  local stateText = tr("security.sb." .. state)
  local secureOn = state == "enabled"
  children[#children + 1] = ui.row({ gap = 8, justify = "space_between", align = "center" }, {
    ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = secureOn and "lock" or "lock-open", size = 14, color = secureOn and "primary" or "on_surface/0.6" }),
      ui.label({ text = tr("security.secure_boot"), fontSize = 11 }),
    }),
    ui.label({ text = stateText, fontSize = 11, color = secureOn and "primary" or "on_surface/0.7" }),
  })
  if secure.firmware then
    children[#children + 1] = muted(tr("security.firmware." .. secure.firmware), 10)
  end

  local snapshotInfo = data.snapshots
  local snapshot = snapshotInfo and snapshotInfo.latest
  if snapshot == nil then
    snapshot = data.last_update and data.last_update.snapshot
  end
  local snapshotText = snapshot and ("#" .. tostring(snapshot)) or tr("security.snapshot_none")
  if snapshotInfo and snapshotInfo.count then
    snapshotText = snapshotText .. " · " .. tr("security.snapshot_count", { count = snapshotInfo.count })
  end
  children[#children + 1] = ui.row({
    gap = 8,
    justify = "space_between",
    align = "center",
    onClick = "openSnapshots",
    tooltip = tr("security.open_snapshots"),
  }, {
    ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = "history", size = 14, color = "on_surface/0.6" }),
      ui.label({ text = tr("security.snapshot"), fontSize = 11 }),
    }),
    ui.row({ gap = 2, align = "center" }, {
      ui.label({ text = snapshotText, fontSize = 11, color = "on_surface/0.7" }),
      ui.glyph({ name = "chevron-right", size = 13, color = "on_surface/0.45" }),
    }),
  })

  return section(tr("security.title"), "lock", children)
end

local function displayCard()
  local children = {}
  local list = display and display.outputs or nil
  local default = display and display.default

  children[#children + 1] = ui.label({
    text = tr("display.hint"),
    fontSize = 11,
    color = "on_surface/0.6",
    maxLines = 4,
  })

  if list == nil then
    children[#children + 1] = muted(tr("display.loading"), 11)
    return section(tr("display.title"), "monitor", children)
  end

  if #list == 0 then
    children[#children + 1] = muted(tr("display.none"), 11)
  end

  for index, output in ipairs(list) do
    local active = default == output.name
    local marks = {}
    if output.focused then
      marks[#marks + 1] = tr("display.focused")
    end
    if output.width and output.height then
      marks[#marks + 1] = string.format("%dx%d", output.width, output.height)
    end
    local model = (output.model ~= nil and output.model ~= "") and output.model or output.label or ""
    local text = (active and "●  " or "○  ") .. output.name
    if model ~= "" then
      text = text .. " · " .. model
    end
    if #marks > 0 then
      text = text .. "  (" .. table.concat(marks, ", ") .. ")"
    end
    children[#children + 1] = ui.row({ gap = 4, align = "center" }, {
      ui.button({
        text = text,
        variant = active and "primary" or "ghost",
        contentAlign = "start",
        controlSize = "sm",
        enabled = not displayBusy and output.enabled ~= false,
        onClick = function()
          setDefaultOutput(output.name)
        end,
      }),
      ui.button({
        glyph = "chevron-left",
        variant = "ghost",
        controlSize = "sm",
        tooltip = tr("display.move_left"),
        enabled = not displayBusy and index > 1,
        onClick = function()
          moveOutput(output.name, -1)
        end,
      }),
      ui.button({
        glyph = "chevron-right",
        variant = "ghost",
        controlSize = "sm",
        tooltip = tr("display.move_right"),
        enabled = not displayBusy and index < #list,
        onClick = function()
          moveOutput(output.name, 1)
        end,
      }),
    })
  end

  local connected = false
  for _, output in ipairs(list) do
    if output.name == default then
      connected = true
    end
  end
  if default ~= nil and not connected then
    children[#children + 1] = ui.label({
      text = tr("display.disconnected", { name = default }),
      fontSize = 10,
      color = "on_surface/0.7",
      maxLines = 2,
    })
  end

  if default ~= nil then
    children[#children + 1] = ui.button({
      text = tr("display.follow_cursor"),
      variant = "outline",
      controlSize = "sm",
      enabled = not displayBusy,
      onClick = function()
        setDefaultOutput(nil)
      end,
    })
  else
    children[#children + 1] = muted(tr("display.follow_cursor_active"), 10)
  end

  children[#children + 1] = ui.button({
    text = tr("display.open_arrangement"),
    variant = "outline",
    controlSize = "sm",
    onClick = function()
      noctalia.togglePanel("rakia/system:display")
    end,
  })

  if displayBusy then
    children[#children + 1] = muted(tr("display.applying"), 10)
  end

  return section(tr("display.title"), "monitor", children)
end

local function render()
  local rows = {}
  local osInfo = (data and data.os) or {}
  local host = (data and data.host) or {}

  rows[#rows + 1] = ui.row({ align = "center", justify = "space_between" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "activity", size = 18, color = "primary" }),
      ui.label({ text = tr("panel.title"), fontSize = 16, fontWeight = "bold" }),
    }),
    ui.row({ gap = 2, align = "center" }, {
      ui.button({ glyph = "refresh", variant = "ghost", tooltip = tr("panel.refresh"), enabled = not busy and not checking, onClick = "reload" }),
      ui.button({ glyph = "close", variant = "ghost", onClick = "closePanel" }),
    }),
  })

  local subtitle = osInfo.pretty or tr("panel.loading")
  if host.hostname then
    subtitle = subtitle .. " · " .. host.hostname
  end
  if host.uptime then
    subtitle = subtitle .. " · " .. tr("panel.uptime", { value = fmtDuration(host.uptime) })
  end
  rows[#rows + 1] = muted(subtitle, 11)

  local body = {}
  if data == nil then
    body[#body + 1] = ui.label({ text = tr("panel.loading"), fontSize = 12, color = "on_surface/0.75" })
  else
    if data.reboot and data.reboot.needed then
      body[#body + 1] = rebootCard()
    end
    body[#body + 1] = updatesCard()
    body[#body + 1] = systemCard()
    body[#body + 1] = kernelCard()
    body[#body + 1] = displayCard()
    body[#body + 1] = hardwareCard()
    body[#body + 1] = servicesCard()
    body[#body + 1] = securityCard()
  end

  rows[#rows + 1] = ui.scroll({ flexGrow = 1, gap = 10 }, body)
  rows[#rows + 1] = muted(tr("panel.scroll_hint"), 10)

  if status ~= "" then
    rows[#rows + 1] = ui.label({ text = status, fontSize = 11, color = "on_surface/0.7", maxLines = 2 })
  end

  panel.render(ui.column({ padding = 14, gap = 8, flexGrow = 1 }, rows))
end

function closePanel()
  panel.close()
end

function reload()
  if busy then
    return
  end
  busy = true
  status = ""
  render()
  run({ SYS, "--json", "status" }, function(ok, out)
    if not ok then
      busy = false
      status = tr("panel.error", { message = out })
      render()
      return
    end
    local decoded = decode(out)
    if type(decoded) ~= "table" then
      busy = false
      status = tr("panel.error", { message = tr("panel.bad_json") })
      render()
      return
    end
    data = decoded
    updates = data.updates
    busy = false
    render()
    loadDisplay()
    if updates == nil or (updates.age or 999999) > 1800 then
      checkUpdates()
    end
  end)
end

function loadDisplay()
  if displayLoading then
    return
  end
  displayLoading = true
  run({ SYS, "--json", "outputs" }, function(ok, out)
    displayLoading = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        display = decoded
      end
    end
    render()
  end)
end

function setDefaultOutput(name)
  if displayBusy then
    return
  end
  displayBusy = true
  status = ""
  render()
  local args = { SYS, "--json", "default-output" }
  if name == nil then
    args[#args + 1] = "--clear"
  else
    args[#args + 1] = name
  end
  run(args, function(ok, out)
    displayBusy = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        display = decoded
      end
      status = tr(name ~= nil and "display.applied" or "display.cleared", { name = name or "" })
    else
      status = tr("panel.error", { message = out })
    end
    render()
  end)
end

function applyOutputOrder(names)
  if displayBusy then
    return
  end
  displayBusy = true
  status = ""
  render()
  local args = { SYS, "--json", "arrange-outputs" }
  for _, name in ipairs(names) do
    args[#args + 1] = name
  end
  run(args, function(ok, out)
    displayBusy = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        display = decoded
      end
      status = tr("display.order_applied")
    else
      status = tr("panel.error", { message = out })
    end
    render()
  end)
end

function moveOutput(name, delta)
  if displayBusy or display == nil then
    return
  end
  local names = {}
  local index = nil
  for position, output in ipairs(display.outputs or {}) do
    names[#names + 1] = output.name
    if output.name == name then
      index = position
    end
  end
  local target = (index or 0) + delta
  if index == nil or target < 1 or target > #names then
    return
  end
  names[index], names[target] = names[target], names[index]
  applyOutputOrder(names)
end

function refreshUpdates()
  checkUpdates(true)
end

function checkUpdates(force)
  if checking then
    return
  end
  checking = true
  status = ""
  render()
  local args = { SYS, "--json", "updates" }
  if force == true then
    args[#args + 1] = "--force"
  end
  run(args, function(ok, out)
    checking = false
    if ok then
      local decoded = decode(out)
      if type(decoded) == "table" then
        updates = decoded
      else
        updates = { count = nil, packages = {}, error = tr("panel.bad_json") }
      end
    else
      updates = { count = nil, packages = {}, error = out }
    end
    render()
  end)
end

function toggleUpdates()
  showAllUpdates = not showAllUpdates
  render()
end

function toggleFailed()
  showAllFailed = not showAllFailed
  render()
end

function startUpdate()
  local command = noctalia.commandExists("cachy-update") and "cachy-update" or "sudo pacman -Syu"
  if noctalia.runInTerminal(command) then
    status = tr("updates.opened")
  else
    status = tr("updates.no_terminal")
  end
  render()
end

function openBoot()
  noctalia.togglePanel("rakia/boot:panel")
end

function openSnapshots()
  noctalia.togglePanel("rakia/snapshots:panel")
end

function askReboot()
  confirmReboot = true
  render()
end

function cancelReboot()
  confirmReboot = false
  render()
end

function doReboot()
  confirmReboot = false
  busy = true
  render()
  noctalia.runAsync({ "systemctl", "reboot" }, function(result)
    if result ~= nil and result.exitCode ~= 0 then
      busy = false
      status = tr("reboot.failed", { message = (result.stderr or result.stdout or "") })
      render()
    end
  end)
end

render()
reload()

--!nonstrict
-- Rakia Boot: elige el kernel por defecto de GRUB/systemd-boot.

local BOOT = noctalia.fileExists("/usr/local/bin/noga-boot") and "/usr/local/bin/noga-boot" or "noga-boot"
local data = nil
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
    done(false, "no se pudo ejecutar noga-boot")
  end
end

local function decode(text)
  local ok, value = pcall(noctalia.json.decode, text)
  if ok then
    return value
  end
  return nil
end

local function render()
  local rows = {}

  rows[#rows + 1] = ui.row({ align = "center", justify = "space_between" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.glyph({ name = "power", size = 18, color = "primary" }),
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

  if data == nil then
    rows[#rows + 1] = ui.label({ text = tr("panel.loading"), fontSize = 12, color = "on_surface/0.75" })
  elseif data.bootloader == "limine" then
    rows[#rows + 1] = ui.label({ text = tr("panel.limine"), fontSize = 12, color = "error", maxWidth = 420 })
  elseif #(data.kernels or {}) == 0 then
    rows[#rows + 1] = ui.label({ text = tr("panel.empty"), fontSize = 12, color = "error", maxWidth = 420 })
  else
    rows[#rows + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.label({ text = "Bootloader:", fontSize = 11, color = "on_surface/0.6" }),
      ui.label({ text = data.bootloader or "?", fontSize = 11, color = "primary" }),
      ui.label({ text = "· en ejecución: " .. (data.running or "?"), fontSize = 11, color = "on_surface/0.6" }),
    })
    rows[#rows + 1] = ui.separator({})

    for _, kernel in ipairs(data.kernels) do
      local active = kernel.id == data.default
      local marks = {}
      if kernel.running then
        marks[#marks + 1] = "en ejecución"
      end
      local suffix = #marks > 0 and ("  · " .. table.concat(marks, ", ")) or ""
      rows[#rows + 1] = ui.column({ gap = 2 }, {
        ui.button({
          text = (active and "●  " or "○  ") .. kernel.id .. suffix,
          variant = active and "primary" or "ghost",
          contentAlign = "start",
          controlSize = "sm",
          enabled = not busy,
          tooltip = kernel.version or "",
          onClick = function()
            apply(kernel, active)
          end,
        }),
        ui.label({
          text = kernel.version or tr("panel.unknown_version"),
          fontSize = 11,
          color = "on_surface/0.6",
        }),
      })
    end

    rows[#rows + 1] = ui.separator({})
    rows[#rows + 1] = ui.button({
      text = tr("panel.rollback"),
      variant = "outline",
      controlSize = "sm",
      enabled = not busy,
      onClick = rollback,
    })
  end

  if status ~= "" then
    rows[#rows + 1] = ui.label({ text = status, fontSize = 12, color = "on_surface/0.8", maxWidth = 420 })
  end

  panel.render(ui.column({ padding = 14, gap = 8 }, rows))
end

local function load()
  run({ BOOT, "--json", "list" }, function(ok, out)
    if not ok then
      data = nil
      status = tr("panel.error", { message = out })
      render()
      return
    end
    data = decode(out)
    if type(data) ~= "table" then
      data = nil
      status = tr("panel.error", { message = tr("panel.bad_json") })
    end
    render()
  end)
end

function apply(kernel, active)
  if busy or active then
    return
  end
  busy = true
  status = tr("panel.applying_kernel", { name = kernel.id })
  render()
  run({ "pkexec", BOOT, "--json", "set", kernel.id }, function(ok, out)
    if ok then
      status = tr("panel.applied", { name = kernel.id })
    else
      status = tr("panel.error", { message = out })
    end
    busy = false
    load()
  end)
end

function rollback()
  if busy then
    return
  end
  busy = true
  status = tr("panel.rolling_back")
  render()
  run({ "pkexec", BOOT, "--json", "rollback" }, function(ok, out)
    if ok then
      status = tr("panel.rolled_back")
    else
      status = tr("panel.error", { message = out })
    end
    busy = false
    load()
  end)
end

render()
load()

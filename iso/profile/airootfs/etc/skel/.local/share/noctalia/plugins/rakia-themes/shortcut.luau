--!nonstrict
-- Control-center tile: opens the Rakia Themes panel.

local function tr(key)
  local value = noctalia.tr(key)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return key
end

function onClick()
  noctalia.togglePanel("rakia/themes:panel")
end

shortcut.setLabel(tr("shortcut.label"))
shortcut.setIcon("palette")
shortcut.setActive(true)

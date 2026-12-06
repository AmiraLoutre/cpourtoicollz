-- ========== CONFIG ==========
local NPC_NAME  = "Gelfradus"
local MENU_MAIN = 2            -- Sigmascape Part Exchange (IL 350)
local CANCEL    = 3

-- { index du sous-menu, nombre de lignes, base des quantites (nil si non verifiee) }
local SUBMENUS = {
  { 0, 23, 700 },   -- DoW I (confirme)
  { 1, 14, nil },   -- DoW II (base a verifier)
  { 2, 18, nil },   -- DoM (base a verifier)
}

local T_ROW  = 0.5
local T_MENU = 0.4

-- Deplacement
local ZONE_ID      = 635       -- Rhalgr's Reach
local AETHERYTE_ID = 104
local TP_NAME      = "Rhalgr's Reach"
local POS_X, POS_Y, POS_Z = 125, 0.65, 40
local MOVE_WAIT = 12

-- ========== FONCTIONS ==========
local function sleep(s)
  yield("/wait " .. s)
end

local function addonReady(name)
  local ok, res = pcall(function()
    return Addons.GetAddon(name).Ready
  end)
  return ok and res == true
end

local function waitAny(names, timeout)
  local t = 0
  while t < timeout do
    for _, n in ipairs(names) do
      if addonReady(n) then return n end
    end
    sleep(0.1)
    t = t + 0.1
  end
  yield("/echo [Script] Timeout : " .. table.concat(names, "/"))
  return nil
end

-- true si l'objet de la ligne est deja possede (Qty >= 1)
local function owned(base, row)
  if base == nil then return false end
  local ok, v = pcall(function()
    return Addons.GetAddon("ShopExchangeItem"):GetAtkValue(base + row).ValueString
  end)
  return ok and (tonumber(v) or 0) >= 1
end

local function getZone()
  local paths = {
    function() return Svc.ClientState.TerritoryType end,
    function() return Player.Territory end,
  }
  for _, f in ipairs(paths) do
    local ok, z = pcall(f)
    if ok and type(z) == "number" then return z end
  end
  return nil
end

local function getPos()
  local paths = {
    function() return Svc.Objects.LocalPlayer.Position end,
    function() return Svc.ClientState.LocalPlayer.Position end,
  }
  for _, f in ipairs(paths) do
    local ok, p = pcall(f)
    if ok and p then return p.X, p.Y, p.Z end
  end
  return nil
end

local function moveTo(x, y, z, timeout)
  yield("/vnav moveto " .. x .. " " .. y .. " " .. z)
  sleep(1)

  local lx, ly, lz = getPos()
  if lx == nil then
    sleep(MOVE_WAIT)
    yield("/vnav stop")
    return
  end

  local t, stuck = 0, 0
  while t < timeout do
    sleep(0.5)
    t = t + 0.5
    local cx, cy, cz = getPos()
    if cx == nil then break end

    local dx, dz = cx - x, cz - z
    if (dx * dx + dz * dz) ^ 0.5 < 1.5 then break end

    local mx, mz = cx - lx, cz - lz
    if (mx * mx + mz * mz) ^ 0.5 < 0.2 then
      stuck = stuck + 0.5
      if stuck >= 2 then break end
    else
      stuck = 0
    end
    lx, lz = cx, cz
  end
  yield("/vnav stop")
end

local function goToZone()
  local z = getZone()
  if z == ZONE_ID then
    yield("/echo [Script] Deja a " .. TP_NAME .. ", pas de TP.")
    return true
  end

  yield("/echo [Script] TP vers " .. TP_NAME)
  local ok, r = pcall(function() return IPC.Lifestream.Teleport(AETHERYTE_ID, 0) end)
  if not ok or r == false then
    yield("/echo [Script] Lifestream a refuse le TP : " .. tostring(r))
    return false
  end
  sleep(3)

  if getZone() == nil then
    sleep(15)
    return true
  end

  local t = 0
  while t < 40 do
    if getZone() == ZONE_ID then
      sleep(3)
      return true
    end
    sleep(0.5)
    t = t + 0.5
  end
  yield("/echo [Script] TP echoue ou trop long.")
  return false
end

-- ========== MAIN ==========
yield("/echo [Script] Demarrage")

if not goToZone() then return end

moveTo(POS_X, POS_Y, POS_Z, 60)
sleep(0.5)

yield("/target " .. NPC_NAME)
sleep(0.3)
yield("/interact")

local m1 = waitAny({ "SelectIconString", "SelectString" }, 6)
if not m1 then
  yield("/echo [Script] Menu non ouvert (trop loin ?). Arret.")
  return
end
sleep(T_MENU)
yield("/callback " .. m1 .. " true " .. MENU_MAIN)
sleep(T_MENU)

for _, s in ipairs(SUBMENUS) do
  local sub, nrows, base = s[1], s[2], s[3]
  yield("/echo [Script] Sous-menu " .. sub .. " (" .. nrows .. " lignes)")

  local m2 = waitAny({ "SelectString", "SelectIconString" }, 6)
  if not m2 then return end
  sleep(T_MENU)
  yield("/callback " .. m2 .. " true " .. sub)
  sleep(T_MENU)

  if not waitAny({ "ShopExchangeItem" }, 6) then return end
  sleep(0.5)

  local bought, skipped = 0, 0
  for row = 0, nrows - 1 do
    if not addonReady("ShopExchangeItem") then
      yield("/echo [Script] Fenetre fermee a la ligne " .. row .. ", arret.")
      return
    end
    if owned(base, row) then
      skipped = skipped + 1
    else
      yield("/callback ShopExchangeItem true 0 " .. row .. " 1")
      bought = bought + 1
      sleep(T_ROW)
    end
  end
  yield("/echo [Script] Sous-menu " .. sub .. " : " .. bought .. " tentee(s), " .. skipped .. " deja possedee(s)")

  yield("/callback ShopExchangeItem true -1")

  local t = 0
  while addonReady("ShopExchangeItem") and t < 5 do
    sleep(0.2)
    t = t + 0.2
  end
  sleep(1)
end

local m3 = waitAny({ "SelectString", "SelectIconString" }, 6)
if m3 then
  yield("/callback " .. m3 .. " true " .. CANCEL)
end

yield("/echo [Script] Termine")

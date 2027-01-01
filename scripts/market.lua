-- Markt: der Wechselkurs hängt davon ab, was und wie viel eine Force verkauft.
--
--   Angebot     Wer viel von einer Sorte einwechselt, drückt ihren Preis. Er fällt
--               höchstens bis zum Mindestpreis (Einstellung) und erholt sich von selbst.
--   Nachfrage   Ein paar Items, die die Force herstellen kann, sind für eine Weile
--               gefragt und bringen einen Aufschlag. Danach wechseln sie.
--
-- storage.market[force] = { supply = {[item] = {level, tick}}, demand = {...}, until_tick }
--
-- level ist die verkaufte Wertmenge geteilt durch die Markttiefe. Der Preisfaktor ist
-- floor + (1 - floor) × e^(-level). Bezahlt wird das Integral darüber: 1000 Platten auf
-- einmal bringen genau so viel wie zehnmal 100, Aufteilen lohnt sich also nicht.

local values = require("scripts.values")

local market = {}

market.DEMANDED = 5                    -- gefragte Items gleichzeitig
local FAMILIAR = 3                     -- davon möglichst so viele, die die Force schon produziert hat
market.DEMAND_TICKS = 15 * 60 * 60     -- so lange bleiben sie gefragt
market.HALF_LIFE = 10 * 60 * 60        -- in dieser Zeit halbiert sich der Preisdruck
local FORGET = 0.001                   -- darunter gilt der Preis als erholt

-- Items, die eine Force gerade herstellen kann. Setzt contracts.lua, das dieselbe
-- Liste für Aufträge braucht.
market.candidates = nil

local function floor_price()
  return settings.global["item-gamble-market-floor"].value
end

function market.bonus()
  return settings.global["item-gamble-demand-bonus"].value
end

function market.get(force)
  local all = storage.market
  local m = all[force.index]
  if not m then
    m = { supply = {}, demand = {}, until_tick = 0 }
    all[force.index] = m
  end
  return m
end

local function researched(force)
  local n = 0
  for _, tech in pairs(force.technologies) do
    if tech.researched then
      n = n + 1
    end
  end
  return n
end

-- Wertmenge, nach der der Preis einer Sorte deutlich nachgibt. Wächst mit der
-- Forschung wie die Aufträge, damit der Markt mit der Fabrik mithält.
local function depth(force)
  return 4 * (1000 + 100 * researched(force))
end

local function level(m, name)
  local s = m.supply[name]
  if not s then
    return 0
  end
  return s.level * 0.5 ^ ((game.tick - s.tick) / market.HALF_LIFE)
end

local function set_level(m, name, new)
  m.supply[name] = new > FORGET and { level = new, tick = game.tick } or nil
end

function market.in_demand(force, name)
  for _, wanted in ipairs(market.get(force).demand) do
    if wanted == name then
      return true
    end
  end
  return false
end

-- Preisfaktor des nächsten Items: 1 = normaler Kurs, mehr bei Nachfrage
function market.price(force, name)
  local floor = floor_price()
  local factor = floor + (1 - floor) * math.exp(-level(market.get(force), name))
  if market.in_demand(force, name) then
    factor = factor * (1 + market.bonus())
  end
  return factor
end

-- Coins für eine Wertmenge dieser Sorte, und um wie viel der Verkauf den Markt füllt
function market.quote(force, name, value)
  local floor = floor_price()
  local before = level(market.get(force), name)
  local size = depth(force)
  local added = value / size
  local paid = floor * added + (1 - floor) * (math.exp(-before) - math.exp(-before - added))
  local coins = paid * size * values.exchange_rate()
  if market.in_demand(force, name) then
    coins = coins * (1 + market.bonus())
  end
  return coins, added
end

-- Verkauf verbuchen. Gibt zurück, was market.undo braucht.
function market.sell(force, name, added)
  local m = market.get(force)
  set_level(m, name, level(m, name) + added)
  return { force = force.index, name = name, added = added, tick = game.tick }
end

-- Einen Verkauf zurücknehmen: der Rest seines Preisdrucks verschwindet wieder
function market.undo(sale)
  local m = sale and storage.market[sale.force]
  if m then
    local rest = sale.added * 0.5 ^ ((game.tick - sale.tick) / market.HALF_LIFE)
    set_level(m, sale.name, level(m, sale.name) - rest)
  end
end

local function produced(force, pool)
  local list = {}
  for index, name in ipairs(pool) do
    for _, surface in pairs(game.surfaces) do
      if force.get_item_production_statistics(surface).get_input_count(name) > 0 then
        list[#list + 1] = index
        break
      end
    end
  end
  return list
end

-- Neue gefragte Items auslosen. Was gerade gefragt war, setzt eine Runde aus,
-- solange es genug anderes gibt.
local function roll_demand(force, m)
  local previous = {}
  for _, name in ipairs(m.demand) do
    previous[name] = true
  end
  local pool = market.candidates(force, previous)
  if #pool < market.DEMANDED then
    pool = market.candidates(force, {})
  end
  m.demand = {}
  for i = 1, math.min(market.DEMANDED, #pool) do
    local familiar = i <= FAMILIAR and produced(force, pool) or {}
    local index = #familiar > 0 and familiar[storage.rng(#familiar)] or storage.rng(#pool)
    m.demand[i] = table.remove(pool, index)
  end
  m.until_tick = game.tick + market.DEMAND_TICKS
end

-- Gefragte Items einer Force und die Restzeit in Ticks. Lost neu aus, wenn die Zeit um
-- ist oder ein Item verschwunden ist (Mod entfernt).
function market.demand(force)
  local m = market.get(force)
  local stale = game.tick >= m.until_tick
  for _, name in ipairs(m.demand) do
    stale = stale or not values.is_selectable(name)
  end
  if stale then
    roll_demand(force, m)
  end
  return m.demand, m.until_tick - game.tick
end

function market.init()
  storage.market = storage.market or {}
  for _, m in pairs(storage.market) do
    for name in pairs(m.supply) do
      if not prototypes.item[name] then
        m.supply[name] = nil
      end
    end
  end
end

return market

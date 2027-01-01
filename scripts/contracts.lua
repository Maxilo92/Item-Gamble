-- Aufträge: Jede Force hat ein paar offene Lieferaufträge. Was in einer Auftragskiste
-- liegt und gefragt ist, wird jede Sekunde abgeholt und dem Erbauer der Kiste in
-- Coins bezahlt, zu einem besseren Kurs als beim Einwechseln.

local values = require("scripts.values")
local gamble = require("scripts.gamble")
local market = require("scripts.market")

local contracts = {}

contracts.CHEST = "item-gamble-contract-chest"
contracts.OPEN = 3   -- offene Aufträge je Force

local PANEL = "item_gamble_contracts"
local REJECT = "item_gamble_contract_reject"
local COIN = "[img=item/coin]"

-- Wird nach einer Zahlung aufgerufen, damit ein offenes Gamble-Fenster das Konto zeigt
contracts.on_paid = nil

local function rate()
  return settings.global["item-gamble-contract-rate"].value
end

local function format_coins(v)
  local text = string.format("%d", math.floor(v + 1e-9))
  local grouped
  repeat
    text, grouped = text:gsub("^(-?%d+)(%d%d%d)", "%1 %2")
  until grouped == 0
  return text
end

local function book(force)
  local b = storage.contracts[force.index]
  if not b then
    b = { list = {}, next_id = 1 }
    storage.contracts[force.index] = b
  end
  return b
end

-- Zwei geltende Stellen, damit Mengen nach Auftrag aussehen (1234 → 1200)
local function round_nice(x)
  if x < 20 then
    return math.max(1, math.floor(x + 0.5))
  end
  local step = 10 ^ (math.floor(math.log(x, 10)) - 1)
  return math.floor(x / step + 0.5) * step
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

-- Items, die beim Verderben etwas auslösen (Fünfbein-Eier schlüpfen als Gegner),
-- wären als Liefermenge eine Falle
local function hazardous(name)
  local prototype = prototypes.item[name]
  return prototype.spoil_to_trigger_result ~= nil
end

-- Rohstoffe mit festem Grundwert (Asteroidenbrocken, Eier, Samen) entstehen zwar auch
-- in Rezepten, bestellt wird aber nur, was eine Fabrik herstellt
local function raw(name)
  local source = values.source("item", name)
  return source == "base" or source == "auto"
end

-- Was die Force schon herstellen kann und einen Wert hat
local function candidates(force, taken)
  local list, seen = {}, {}
  for name, recipe in pairs(force.recipes) do
    if recipe.enabled and not recipe.hidden and not name:find("recycling", 1, true) then
      for _, product in pairs(recipe.products) do
        local item = product.name
        if product.type == "item" and not seen[item] and not taken[item]
          and item ~= contracts.CHEST and values.is_selectable(item) and not hazardous(item) and not raw(item) then
          seen[item] = true
          list[#list + 1] = item
        end
      end
    end
  end
  return list
end
-- Der Markt fragt nach denselben Items
market.candidates = candidates

-- Größe wächst mit dem Forschungsstand: früh ein paar hundert grüne Schaltkreise,
-- spät Verarbeitungseinheiten im Hunderterpack
local function new_contract(force, b)
  local taken = {}
  for _, c in pairs(b.list) do
    taken[c.name] = true
  end
  local pool = candidates(force, taken)
  if #pool == 0 then
    return nil
  end
  local rng = storage.rng
  local budget = (1000 + 100 * researched(force)) * (0.6 + 0.8 * rng())
  for _ = 1, 20 do
    local name = pool[rng(#pool)]
    local unit = values.unit("item", name)
    if unit and unit > 0 and unit <= budget * 2 then
      local amount = round_nice(budget / unit)
      local id = b.next_id
      b.next_id = id + 1
      return { id = id, name = name, amount = amount, delivered = 0, reward = amount * unit * rate() }
    end
  end
end

local function fill(force)
  local b = book(force)
  while #b.list < contracts.OPEN do
    local contract = new_contract(force, b)
    if not contract then
      break
    end
    b.list[#b.list + 1] = contract
  end
  return b
end

-- ── Kisten ─────────────────────────────────────────────────────────────────

local function register(entity)
  if entity and entity.valid and entity.name == contracts.CHEST then
    storage.contract_chests[entity.unit_number] = entity
  end
end

-- Bezahlt wird, wer die Kiste gebaut hat (bei Bots: wer den Bau beauftragt hat)
local function payee(chest)
  local player = chest.last_user
  if player and player.valid then
    return player
  end
  return chest.force.players[1]
end

local function deliver(chest, paid)
  local force = chest.force
  if not gamble.unlocked(force) then
    return
  end
  local inventory = chest.get_inventory(defines.inventory.chest)
  if not inventory or inventory.is_empty() then
    return
  end
  local player = payee(chest)
  if not player then
    return
  end
  local b = fill(force)
  local data = gamble.get(player.index)
  local kept = {}
  for _, c in ipairs(b.list) do
    local have = inventory.get_item_count(c.name)
    if have > 0 then
      local removed = inventory.remove({ name = c.name, quality = "normal", count = math.min(have, c.amount - c.delivered) })
      if removed > 0 then
        c.delivered = c.delivered + removed
        data.coins = (data.coins or 0) + c.reward * removed / c.amount
        paid[player.index] = player
      end
    end
    if c.delivered >= c.amount then
      player.print({ "item-gamble.contract-done", c.amount, "[item=" .. c.name .. "]", format_coins(c.reward), COIN })
      player.play_sound({ path = "utility/achievement_unlocked" })
    else
      kept[#kept + 1] = c
    end
  end
  if #kept < #b.list then
    b.list = kept
    fill(force)
  end
end

-- ── Fenster an der Kiste ───────────────────────────────────────────────────

local function rows_signature(list)
  local ids = {}
  for i, c in ipairs(list) do
    ids[i] = c.id
  end
  return table.concat(ids, ",")
end

local function build_rows(table_element, list)
  table_element.clear()
  for _, c in ipairs(list) do
    local prototype = prototypes.item[c.name]
    table_element.add({
      type = "sprite-button",
      style = "slot_button",
      sprite = "item/" .. c.name,
      number = c.amount,
      elem_tooltip = { type = "item", name = c.name },
    })
    local middle = table_element.add({ type = "flow", direction = "vertical" })
    middle.style.vertical_spacing = 2
    middle.add({ type = "label", style = "bold_label", caption = prototype and prototype.localised_name or c.name })
    local bar = middle.add({ type = "progressbar", name = "bar" })
    bar.style.width = 220
    middle.add({ type = "label", name = "progress" })
    local reward = table_element.add({ type = "label", style = "bold_green_label",
      caption = { "item-gamble.contract-reward", format_coins(c.reward), COIN } })
    reward.style.minimal_width = 72
    reward.style.horizontal_align = "right"
    table_element.add({
      type = "sprite-button",
      style = "tool_button",
      sprite = "utility/refresh",
      tooltip = { "item-gamble.contract-reject" },
      tags = { [REJECT] = c.id },
    })
  end
end

function contracts.refresh_panel(player)
  local frame = player.gui.relative[PANEL]
  local chest = player.opened
  if not (frame and frame.valid) then
    return
  end
  if not (chest and chest.valid and chest.object_name == "LuaEntity" and chest.name == contracts.CHEST) then
    return
  end
  local b = fill(chest.force)
  local rows = frame.inner.rows
  local signature = rows_signature(b.list)
  if rows.tags.signature ~= signature then
    build_rows(rows, b.list)
    rows.tags = { signature = signature }
  end
  for i, c in ipairs(b.list) do
    local middle = rows.children[(i - 1) * 4 + 2]
    middle.bar.value = c.delivered / c.amount
    middle.progress.caption = { "item-gamble.contract-progress", c.delivered, c.amount }
  end
  local owner = payee(chest)
  frame.inner.payee.caption = owner and { "item-gamble.contract-payee", owner.name } or ""
  frame.inner.empty.visible = #b.list == 0
end

function contracts.open_panel(player, chest)
  local relative = player.gui.relative
  if relative[PANEL] then
    relative[PANEL].destroy()
  end
  local frame = relative.add({
    type = "frame",
    name = PANEL,
    direction = "vertical",
    caption = { "item-gamble.contracts-title" },
    anchor = {
      gui = defines.relative_gui_type.container_gui,
      position = defines.relative_gui_position.right,
      name = contracts.CHEST,
    },
  })
  local inner = frame.add({ type = "frame", name = "inner", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  inner.style.minimal_width = 360
  local rows = inner.add({ type = "table", name = "rows", column_count = 4 })
  rows.style.vertical_spacing = 8
  rows.style.horizontal_spacing = 8
  rows.style.column_alignments[2] = "left"
  rows.style.column_alignments[3] = "right"
  inner.add({ type = "label", name = "empty", caption = { "item-gamble.contracts-none" } })
  local payee_label = inner.add({ type = "label", name = "payee" })
  payee_label.style.top_margin = 8
  payee_label.style.font_color = { 0.7, 0.7, 0.7 }
  contracts.refresh_panel(player)
end

function contracts.on_click(player, element)
  local id = element.tags[REJECT]
  if not id then
    return false
  end
  local b = book(player.force)
  for i, c in ipairs(b.list) do
    if c.id == id then
      table.remove(b.list, i)
      break
    end
  end
  fill(player.force)
  for _, other in pairs(player.force.connected_players) do
    contracts.refresh_panel(other)
  end
  return true
end

-- ── Ablauf ─────────────────────────────────────────────────────────────────

function contracts.init()
  storage.contracts = storage.contracts or {}
  storage.contract_chests = storage.contract_chests or {}
end

-- Wer die Gamble-Forschung schon hat, bekommt das Kistenrezept nachgereicht
function contracts.unlock_existing()
  for _, force in pairs(game.forces) do
    local recipe = force.recipes[contracts.CHEST]
    if recipe and gamble.unlocked(force) then
      recipe.enabled = true
    end
  end
end

local function tick()
  local paid = {}
  for unit, chest in pairs(storage.contract_chests) do
    if chest.valid then
      deliver(chest, paid)
    else
      storage.contract_chests[unit] = nil
    end
  end
  for _, player in pairs(paid) do
    if contracts.on_paid then
      contracts.on_paid(player)
    end
  end
  for _, player in pairs(game.connected_players) do
    if player.gui.relative[PANEL] then
      contracts.refresh_panel(player)
    end
  end
end

function contracts.register_events()
  local filter = { { filter = "name", name = contracts.CHEST } }
  for _, event in pairs({ "on_built_entity", "on_robot_built_entity", "script_raised_built",
    "script_raised_revive", "on_space_platform_built_entity" }) do
    script.on_event(defines.events[event], function(e) register(e.entity) end, filter)
  end
  script.on_event(defines.events.on_entity_cloned, function(e) register(e.destination) end, filter)
  script.on_event(defines.events.on_gui_opened, function(event)
    local entity = event.entity
    if entity and entity.valid and entity.name == contracts.CHEST then
      register(entity)
      contracts.open_panel(game.get_player(event.player_index), entity)
    end
  end)
  script.on_nth_tick(60, tick)
end

return contracts

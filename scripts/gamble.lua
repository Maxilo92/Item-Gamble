-- Spiellogik ohne GUI: Konto, Einwechseln, Chance, Dreh, Auszahlung.
--
-- Gespielt wird mit Coins wie mit Casino-Chips. Sie liegen als Zahl auf einem Konto pro
-- Spieler (data.coins), nicht als Item, und bleiben auch bei geschlossenem Fenster.
-- Items legt man in den Wechsel-Slot und wechselt sie zum Wechselkurs ein; Coins
-- lassen sich nicht zurücktauschen, man kann mit ihnen nur drehen.
-- Pro Dreh setzt man die eingestellten Coins mal Multiplikator ein. Gewinne sind Items
-- und landen im Gewinn-Bereich, der mit dem Gewinn wächst (fit_output); Trostpreise
-- sind Coins und gehen aufs Konto.
--
-- Wechsel-Slot und Gewinn-Bereich sind eigene Script-Inventare (game.create_inventory),
-- im Fenster als Slots angezeigt, die sich wie Vanilla-Slots bedienen lassen.

local values = require("scripts.values")
local market = require("scripts.market")
local reel = require("scripts.reel")

local gamble = {}

gamble.OUTPUT_COLUMNS = 10      -- Gewinn-Bereich: Slots pro Reihe, mindestens eine Reihe
gamble.MAX_OUTPUT_SLOTS = 200   -- wächst mit dem möglichen Gewinn bis hierhin
gamble.MAX_MULTI = 100     -- höchster Multiplikator für Einsatz und Gewinn

-- Spieler bekommt Items, was nicht passt, fällt vor der Spielfigur auf den Boden.
-- stack ist ein LuaItemStack oder eine Tabelle {name, quality, count}.
local function give(player, stack)
  local count = stack.count
  local inserted = player.insert(stack)
  local rest = count - inserted
  if rest > 0 then
    if type(stack) == "table" then
      stack = { name = stack.name, quality = stack.quality, count = rest }
    else
      stack.count = rest
    end
    -- In der Fernsicht steht die Figur woanders als die Kamera
    local where = player.character or player
    where.surface.spill_item_stack({ position = where.position, stack = stack, allow_belts = false })
  end
  return rest
end

-- Ältere Versionen: 0.3.0 hatte ein Einsatz-Inventar unter anderem Namen (Items
-- zurückgeben), 0.4.0/0.5.0 merkten sich nur eine Auswahl im Inventar (verwerfen).
local function migrate(player_index, data)
  local old = data.inventory
  data.inventory = nil
  if old and old.valid then
    local player = game.get_player(player_index)
    if player and old[1].valid_for_read then
      give(player, old[1])
    end
    old.destroy()
  end
  data.stake = nil
  data.location = nil
  -- 0.9.0 öffnete ein leeres Inventar als Fenster
  if data.window_inventory and data.window_inventory.valid then
    data.window_inventory.destroy()
  end
  data.window_inventory = nil
end

-- Der Einsatz-Slot bis 0.25.0 ist jetzt der Wechsel-Slot, sein Inhalt bleibt liegen
local function migrate_exchange_slot(data)
  if data.stake_inventory then
    data.exchange_inventory = data.exchange_inventory or data.stake_inventory
    data.stake_inventory = nil
  end
end

-- Bis 0.25.0 war der Einsatz ein Item. Offene Freispins behalten ihre Chance und
-- setzen den Einsatzwert als Coins (sie kosten ja nichts), die Statistik zählte
-- Itemwerte statt Coins und fängt neu an.
local function migrate_to_coins(data)
  if data.coins then
    return
  end
  data.coins = 0
  data.stats = nil
  data.last = nil
  data.stake_count = nil
  data.stake_key = nil
  for _, bet in ipairs(data.freespins or {}) do
    if bet.stake then
      bet.coins = math.max(1, math.floor((bet.stake_value or 1) + 0.5))
      bet.stake = nil
      bet.stake_value = nil
    end
  end
end

function gamble.init()
  storage.players = storage.players or {}
  storage.rng = storage.rng or game.create_random_generator()
  storage.spins = storage.spins or {}
  storage.flashes = storage.flashes or {}
  storage.jackpot = storage.jackpot or { amount = gamble.JACKPOT_SEED }
  for player_index, data in pairs(storage.players) do
    migrate(player_index, data)
    migrate_exchange_slot(data)
    migrate_to_coins(data)
    data.recent = nil   -- „Zuletzt“ aus 0.29.0, wieder entfernt
    data.elems = nil
    data.picker = nil
    -- Walzenplan aus älterer Version ohne Dauer: im nächsten Tick auflösen
    if data.spin and not data.spin.reel.duration then
      data.spin.reel.duration = 0
    end
  end
end

function gamble.get(player_index)
  local data = storage.players[player_index]
  if not data then
    data = { count = 1, coins = 0 }
    storage.players[player_index] = data
  end
  migrate_exchange_slot(data)
  if not (data.exchange_inventory and data.exchange_inventory.valid) then
    data.exchange_inventory = game.create_inventory(1)
  end
  local output = data.output_inventory
  if not (output and output.valid) then
    data.output_inventory = game.create_inventory(gamble.OUTPUT_COLUMNS)
  elseif #output < gamble.OUTPUT_COLUMNS then
    -- Gewinn-Slot aus 0.12.0 und früher hatte nur einen Platz
    output.resize(gamble.OUTPUT_COLUMNS)
  end
  return data
end

-- Vor dem Auszahlen: so viele Reihen anhängen, wie der Gewinn über den freien Platz
-- hinaus braucht (höchstens bis MAX_OUTPUT_SLOTS, der Rest geht ins Inventar).
local function grow_output(output, stack)
  local missing = stack.count - output.get_insertable_count({ name = stack.name, quality = stack.quality })
  if missing <= 0 then
    return
  end
  local columns = gamble.OUTPUT_COLUMNS
  local slots = math.ceil(missing / prototypes.item[stack.name].stack_size)
  local size = math.ceil((#output + slots) / columns) * columns
  output.resize(math.min(gamble.MAX_OUTPUT_SLOTS, size))
end

-- Gewinn-Bereich so groß wie sein Inhalt: Lücken rücken nach vorne (Reihenfolge
-- bleibt), dann genau so viele Reihen wie belegt, mindestens eine. Wachsen tut er beim
-- Auszahlen (grow_output). resize löscht Items hinter der neuen Größe - nach dem
-- Aufrücken liegt dort nichts mehr.
-- Gibt true zurück, wenn sich die Größe geändert hat.
function gamble.fit_output(data)
  local output = data.output_inventory
  local used = 0
  for i = 1, #output do
    if output[i].valid_for_read then
      used = used + 1
      if used < i then
        output[used].swap_stack(output[i])
      end
    end
  end
  local columns = gamble.OUTPUT_COLUMNS
  local size = math.max(columns, math.ceil(used / columns) * columns)
  if size == #output then
    return false
  end
  output.resize(size)
  return true
end

local function quality_name(quality)
  if type(quality) == "table" then
    return quality.name
  end
  return quality or "normal"
end
gamble.quality_name = quality_name

local function has_equipment(stack)
  local item = stack.item
  return item ~= nil and item.grid ~= nil and item.grid.count() > 0
end

-- Nicht eingewechselte Items und nicht abgeholter Gewinn zurück ins Inventar, Rest
-- auf den Boden. Die Coins bleiben auf dem Konto.
function gamble.return_items(player, data)
  for _, inventory in pairs({ data.exchange_inventory, data.output_inventory }) do
    if inventory and inventory.valid then
      for i = 1, #inventory do
        local slot = inventory[i]
        if slot.valid_for_read then
          give(player, slot)
          slot.clear()
        end
      end
    end
  end
end

local function same_item(a, b)
  return a.name == b.name and a.quality.name == b.quality.name
end

-- ── Forschung ───────────────────────────────────────────────────────────────

gamble.TECHNOLOGY = "item-gamble"
gamble.LUCK_TECHNOLOGY = "item-gamble-luck"
gamble.LUCK_PER_LEVEL = 0.01   -- je erforschter Stufe +1 % der Chance

function gamble.unlocked(force)
  local tech = force and force.technologies[gamble.TECHNOLOGY]
  return tech == nil or tech.researched
end

-- Erforschte Stufen der unendlichen Glücks-Forschung. level ist die Stufe, die als
-- nächste erforscht wird; erst wenn alle Stufen durch sind, ist researched gesetzt.
function gamble.luck_levels(force)
  local tech = force and force.technologies[gamble.LUCK_TECHNOLOGY]
  if not tech then
    return 0
  end
  return math.max(0, tech.researched and tech.level or tech.level - 1)
end

function gamble.luck(force)
  return 1 + gamble.LUCK_PER_LEVEL * gamble.luck_levels(force)
end

-- Seit 0.29.0 braucht das Glücksspiel eine Forschung. Wer in einem Spielstand schon
-- gespielt hat, soll den Zugang nicht verlieren: dessen Force bekommt sie geschenkt.
function gamble.grant_existing()
  for player_index, data in pairs(storage.players or {}) do
    local player = game.get_player(player_index)
    local played = (data.coins or 0) ~= 0 or data.stats ~= nil or data.open or data.target ~= nil
    local tech = player and player.force.technologies[gamble.TECHNOLOGY]
    if played and tech and not tech.researched then
      tech.researched = true
    end
  end
end

-- ── Konto ───────────────────────────────────────────────────────────────────

-- Ganze Coins auf dem Konto. Intern zählen auch Bruchteile (ein Holz bringt einen
-- Viertel-Coin), gesetzt werden nur ganze. Nach einem Rückgängig kann das Konto im
-- Minus stehen, dann geht nichts, bis man wieder genug einwechselt.
function gamble.balance(data)
  return math.floor((data.coins or 0) + 1e-9)
end

-- Belegte Stacks eines Inventars: erster Stack, Gesamtmenge, alle Stacks
local function contents(inventory)
  local stacks, count = {}, 0
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read then
      stacks[#stacks + 1] = stack
      count = count + stack.count
    end
  end
  return stacks[1], count, stacks
end

-- Der Wechsel-Slot fasst eine Sorte in beliebiger Menge. Dahinter liegt ein
-- Skript-Inventar, das bei Bedarf wächst; das Fenster zeigt es als einen Slot.
function gamble.exchange_content(data)
  return contents(data.exchange_inventory)
end

-- Legt amount Items (nil = alle) aus source in den Wechsel-Slot, wenn die Sorte passt
local function exchange_put(data, source, amount)
  local inventory = data.exchange_inventory
  local first = contents(inventory)
  if not source.valid_for_read or (first and not same_item(first, source)) then
    return
  end
  local remaining = math.min(amount or source.count, source.count)
  while remaining > 0 and source.valid_for_read do
    local target
    for i = 1, #inventory do
      local slot = inventory[i]
      if not slot.valid_for_read or slot.count < slot.prototype.stack_size then
        target = slot
        break
      end
    end
    if not target then
      inventory.resize(#inventory + 1)
      target = inventory[#inventory]
    end
    local before = source.count
    target.transfer_stack(source, remaining)
    local moved = before - (source.valid_for_read and source.count or 0)
    if moved <= 0 then
      break
    end
    remaining = remaining - moved
  end
end
gamble.exchange_put = exchange_put

-- Was der Wechsel-Slot gerade einbringt: coins, problem, added. problem ist nil,
-- "empty", "no-value" oder "equipment". added: wie stark der Verkauf den Markt füllt.
function gamble.exchange_offer(data, force)
  local first, _, stacks = gamble.exchange_content(data)
  if not first then
    return nil, "empty"
  end
  local total = 0
  for _, stack in ipairs(stacks) do
    if has_equipment(stack) then
      return nil, "equipment"
    end
    local value = values.is_selectable(stack.name)
      and values.stack(stack.name, stack.quality.name, stack.count, stack.spoil_percent)
    if not value or value <= 0 then
      return nil, "no-value"
    end
    total = total + value
  end
  local coins, added = market.quote(force, first.name, total)
  return coins, nil, added
end

-- Wechselt den ganzen Wechsel-Slot ein. Gibt die gutgeschriebenen Coins zurück.
-- Das Eingewechselte bleibt unverändert als data.undo_inventory liegen, damit
-- Rückgängig genau diese Items zurückgibt - mit ihrer Frische, die dort weiterläuft
-- wie überall sonst. Das nächste Einwechseln ersetzt es.
function gamble.exchange(data, force)
  local coins, _, added = gamble.exchange_offer(data, force)
  if not coins then
    return nil
  end
  data.undo_sale = market.sell(force, gamble.exchange_content(data).name, added)
  if data.undo_inventory and data.undo_inventory.valid then
    data.undo_inventory.destroy()
  end
  data.undo_inventory = data.exchange_inventory
  data.exchange_inventory = game.create_inventory(1)
  data.undo_coins = coins
  data.coins = (data.coins or 0) + coins
  local stats = gamble.stats(data)
  stats.exchanged = (stats.exchanged or 0) + coins
  return coins
end

-- Was Rückgängig zurückgäbe: erster Stack, coins, Gesamtmenge. nil, wenn es nichts
-- rückgängig zu machen gibt.
function gamble.undo_offer(data)
  local inventory = data.undo_inventory
  if not (inventory and inventory.valid and data.undo_coins) then
    return nil
  end
  local first, count = contents(inventory)
  if not first then
    return nil
  end
  return first, data.undo_coins, count
end

-- Letztes Einwechseln zurücknehmen: die Items zurück (in den Wechsel-Slot, ist der
-- belegt ins Inventar, Rest auf den Boden), die Coins wieder ab - auch ins Minus,
-- wenn sie inzwischen verspielt sind. Ein Kredit ohne Gewinn: Spielen geht erst
-- wieder, wenn das Konto über null ist.
function gamble.undo_exchange(player, data)
  local first, coins = gamble.undo_offer(data)
  if not first then
    return false
  end
  local undo = data.undo_inventory
  if not gamble.exchange_content(data) then
    data.exchange_inventory.destroy()
    data.exchange_inventory = undo
  else
    for i = 1, #undo do
      if undo[i].valid_for_read then
        give(player, undo[i])
        undo[i].clear()
      end
    end
    undo.destroy()
  end
  data.undo_inventory = nil
  data.undo_coins = nil
  market.undo(data.undo_sale)
  data.undo_sale = nil
  data.coins = (data.coins or 0) - coins
  local stats = gamble.stats(data)
  stats.exchanged = (stats.exchanged or 0) - coins
  return true
end

-- Gewinn-Bereich ins Inventar räumen: alles, oder mit like nur die Sorte (Item und
-- Qualität) dieses Stacks, wie Strg-Klick im Spiel. Was nicht passt, bleibt liegen.
function gamble.take_output(player, data, like)
  local inventory = player.get_main_inventory()
  if not inventory then
    return
  end
  local name = like and like.valid_for_read and like.name
  local quality = name and like.quality.name
  local output = data.output_inventory
  for i = 1, #output do
    local slot = output[i]
    if slot.valid_for_read and (not name or (slot.name == name and slot.quality.name == quality)) then
      local inserted = inventory.insert(slot)
      if inserted >= slot.count then
        slot.clear()
      elseif inserted > 0 then
        slot.count = slot.count - inserted
      end
    end
  end
end

-- Klick auf einen Slot im Panel, wie bei Vanilla-Slots:
--   Links: ablegen, aufnehmen, tauschen    Rechts: ein Item ablegen / halben Stack nehmen
--   Shift: ins Inventar
-- accepts_input = false für den Gewinn-Slot: dort kann man nur herausnehmen.
function gamble.click_slot(player, slot, event, accepts_input)
  local cursor = player.cursor_stack
  if not cursor then
    return
  end
  local right = event.button == defines.mouse_button_type.right

  if event.shift then
    -- Wie im Spiel: Shift ins Inventar, Shift + Rechtsklick nur den halben Stack
    local inventory = player.get_main_inventory()
    if slot.valid_for_read and inventory then
      local count = right and math.ceil(slot.count / 2) or slot.count
      local inserted
      if count >= slot.count then
        inserted = inventory.insert(slot)
      else
        inserted = inventory.insert({ name = slot.name, quality = slot.quality, count = count })
      end
      if inserted >= slot.count then
        slot.clear()
      elseif inserted > 0 then
        slot.count = slot.count - inserted
      end
    end
    return
  end

  if cursor.valid_for_read then
    if not accepts_input then
      -- Gleiches Item in der Hand: dazunehmen, wie bei einer Maschinenausgabe
      if slot.valid_for_read and same_item(slot, cursor) then
        cursor.transfer_stack(slot, right and math.ceil(slot.count / 2) or nil)
      end
    elseif right then
      if not slot.valid_for_read or same_item(slot, cursor) then
        slot.transfer_stack(cursor, 1)
      end
    elseif not slot.valid_for_read or same_item(slot, cursor) then
      slot.transfer_stack(cursor)
    else
      slot.swap_stack(cursor)
    end
  elseif slot.valid_for_read then
    if right then
      cursor.transfer_stack(slot, math.ceil(slot.count / 2))
    else
      cursor.transfer_stack(slot)
    end
  end
end

-- Klick auf den Wechsel-Slot. Wie ein Slot, nur ohne Obergrenze: Ablegen kommt dazu,
-- Aufnehmen nimmt einen Stack, Shift räumt alles ins Inventar (Shift+Rechts: halber Stack).
function gamble.click_exchange(player, data, event)
  local cursor = player.cursor_stack
  if not cursor then
    return
  end
  local right = event.button == defines.mouse_button_type.right
  local first, _, stacks = gamble.exchange_content(data)
  if event.shift then
    if right then
      if first then
        gamble.click_slot(player, stacks[#stacks], event, true)
      end
    else
      for _, stack in ipairs(stacks) do
        gamble.click_slot(player, stack, event, true)
      end
    end
  elseif cursor.valid_for_read then
    if not first or same_item(first, cursor) then
      exchange_put(data, cursor, right and 1 or nil)
    elseif #stacks == 1 and not right then
      first.swap_stack(cursor)
    end
  elseif first then
    gamble.click_slot(player, stacks[#stacks], event, true)
  end
end

-- Alle Items dieser Sorte aus dem Inventar in den Wechsel-Slot (Strg-Klick im
-- Inventar). quality nil: die erste Qualität, die im Inventar liegt.
function gamble.exchange_all(player, data, name, quality)
  local inventory = player.get_main_inventory()
  if not inventory then
    return
  end
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read and stack.name == name and (not quality or stack.quality.name == quality) then
      quality = stack.quality.name
      exchange_put(data, stack)
    end
  end
end

-- Klick auf einen Slot des eigenen Inventars im Fenster, wie im Spiel:
--   Links:        aufnehmen (der Slot wird mit der Hand markiert), ablegen, tauschen
--   Rechts:       halben Stack aufnehmen / ein Item ablegen
--   Shift:        Stack in den Wechsel-Slot (Shift+Rechts: die Hälfte)
--   Strg:         alle Items dieser Sorte in den Wechsel-Slot
function gamble.click_inventory(player, data, index, event)
  local inventory = player.get_main_inventory()
  local cursor = player.cursor_stack
  if not (inventory and cursor and index <= #inventory) then
    return
  end
  local slot = inventory[index]
  local right = event.button == defines.mouse_button_type.right

  if event.shift or event.control then
    if not slot.valid_for_read then
      return
    end
    if event.control then
      gamble.exchange_all(player, data, slot.name, slot.quality.name)
    else
      exchange_put(data, slot, right and math.ceil(slot.count / 2) or nil)
    end
    return
  end

  if cursor.valid_for_read then
    if right then
      if not slot.valid_for_read or same_item(slot, cursor) then
        slot.transfer_stack(cursor, 1)
      end
    elseif not slot.valid_for_read or same_item(slot, cursor) then
      slot.transfer_stack(cursor)
    else
      slot.swap_stack(cursor)
    end
  elseif slot.valid_for_read then
    if right then
      cursor.transfer_stack(slot, math.ceil(slot.count / 2))
    else
      cursor.transfer_stack(slot)
      -- Wie im Spiel: der leere Slot gehört weiter der Hand, Q legt dorthin zurück
      if cursor.valid_for_read and not slot.valid_for_read then
        player.hand_location = { inventory = inventory.index, slot = index }
      end
    end
  end
end

-- Kann der Gewinn-Bereich das Ziel noch annehmen? Gesperrt ist er nur, wenn kein
-- Slot mehr frei ist und kein Stapel des Ziels Platz hat - wie eine Maschine mit
-- voller Ausgabe. Was beim Gewinn nicht mehr hineinpasst, geht ins Inventar.
local function output_accepts(data, target)
  local output = data.output_inventory
  return #output < gamble.MAX_OUTPUT_SLOTS
    or output.can_insert({ name = target.name, quality = target.quality, count = 1 })
end

-- Alles, was das Fenster anzeigt und der Dreh braucht.
-- problem: nil oder "no-coins", "no-target", "target-no-value", "output-blocked"
-- (Gewinn-Bereich voll), "lower" (Ziel weniger als ein Coin wert) oder "below-min".
--
-- Einsatz in Coins pro Dreh: die eingestellte Zahl (data.stake_coins), ohne
-- Einstellung das Höchstmögliche. Höchstens so viel, wie das Ziel wert ist - mehr
-- brächte keine bessere Chance als das Maximum - und höchstens das Konto.
function gamble.evaluate(data, force)
  local state = { balance = gamble.balance(data), luck = gamble.luck(force) }

  local target = data.target
  if target then
    local prototype = prototypes.item[target.name]
    if prototype then
      state.max_count = prototype.stack_size
      state.count = math.max(1, math.min(math.floor(data.count or 1), prototype.stack_size))
      if values.is_selectable(target.name) then
        state.target_value = values.stack(target.name, target.quality, state.count)
      end
    end
  end

  local max_stake = state.balance
  if state.target_value then
    max_stake = math.min(max_stake, math.floor(state.target_value + 1e-9))
  end
  if max_stake >= 1 then
    state.max_stake = max_stake
    state.stake = math.max(1, math.min(math.floor(data.stake_coins or max_stake), max_stake))
    -- Der Multiplikator vervielfacht Einsatz und Gewinn eines Drehs, soweit das Konto
    -- reicht. Die Chance bleibt gleich, beide Seiten wachsen im selben Verhältnis.
    state.max_multi = math.max(1, math.min(gamble.MAX_MULTI, math.floor(state.balance / state.stake)))
    state.multi = math.max(1, math.min(math.floor(data.multi or 1), state.max_multi))
  end

  if state.balance < 1 then
    state.problem = "no-coins"
  elseif not target then
    state.problem = "no-target"
  elseif not state.target_value then
    state.problem = "target-no-value"
  elseif not output_accepts(data, target) then
    state.problem = "output-blocked"
  elseif not state.stake then
    state.problem = "lower"
  else
    local chance, ratio, reason = values.chance(state.stake, state.target_value, state.luck)
    state.chance, state.ratio, state.problem = chance, ratio, reason
  end
  state.ok = state.problem == nil
  return state
end

-- ── Freispins ───────────────────────────────────────────────────────────────
--
-- Eine Niete kann einen Freispin bringen. Ein Freispin spielt genau die Wette, mit der
-- er gewonnen wurde (Einsatz, Ziel, Menge, Chance, Multiplikator), nur ohne Kosten -
-- sonst könnte man Freispins mit billigen Wetten sammeln und auf teure umschalten.
-- Wie am Spielautomaten bringt ein ×N-Dreh ×N-Freispins; gewürfelt wird dafür nur
-- einmal, so ist ein Freispin pro eingesetztem Coin bei jedem Multiplikator gleich viel
-- wert.
--
-- Balance: Ein Coin bringt am Tisch im Schnitt Maximum × Wertfaktor (Standard 50 %)
-- seines Werts als Items zurück, beim Einwechseln bekommt man Kurs × Wert Coins
-- (Standard 45 %). Vom eingewechselten Wert kommen so 22,5 % zurück, Freispins heben
-- das auf etwa 22,5 % ÷ (1 - p), bei 5 % rund 23,7 %, Trostpreise um gut 1 % der
-- eingesetzten Coins. Gemessen: 24-26 %. Die Freispin-Chance ist auf 25 % begrenzt.

gamble.MAX_FREESPINS = 100   -- mehr sammeln sich nicht an

local function same_bet(a, b)
  return a.coins == b.coins and a.name == b.name and a.quality == b.quality
    and a.count == b.count and (a.multi or 1) == (b.multi or 1) and math.abs(a.chance - b.chance) < 1e-9
end

function gamble.freespins_left(data)
  local left = 0
  for _, bet in ipairs(data.freespins or {}) do
    left = left + bet.left
  end
  return left
end

local function add_freespins(data, bet, count)
  data.freespins = data.freespins or {}
  count = math.min(count, gamble.MAX_FREESPINS - gamble.freespins_left(data))
  if count <= 0 then
    return
  end
  for _, queued in ipairs(data.freespins) do
    if same_bet(queued, bet) then
      queued.left = queued.left + count
      return
    end
  end
  data.freespins[#data.freespins + 1] = {
    coins = bet.coins,
    name = bet.name,
    quality = bet.quality,
    count = bet.count,
    chance = bet.chance,
    multi = bet.multi or 1,
    left = count,
  }
end

-- Die nächste Freispin-Wette, oder nil. Wetten mit Items, die es nicht mehr gibt
-- (Mod entfernt), fallen weg.
function gamble.next_freespin(data)
  local queue = data.freespins
  while queue and queue[1] do
    local bet = queue[1]
    if bet.left > 0 and prototypes.item[bet.name] and bet.coins then
      return bet
    end
    table.remove(queue, 1)
  end
  return nil
end

-- ── Jackpot ─────────────────────────────────────────────────────────────────
--
-- Ein Topf für alle Spieler (storage.jackpot). Jeder bezahlte Dreh legt einen Anteil
-- seines Einsatzes hinein (Einstellung, Standard 1 %) und hat eine kleine Chance, den
-- ganzen Topf zu gewinnen - je mehr Coins, desto größer. Freispins kosten nichts und
-- spielen nicht mit. Nach einem Treffer fängt der Topf beim Grundstock wieder an.
--
-- Balance: Im Schnitt zahlt der Topf aus, was hineinfließt, plus den Grundstock
-- (Grundstock × Chance pro Coin = 0,2 % der Einsätze). Ein großer Topf hebt den
-- Erwartungswert pro Coin auf Topf × Chance pro Coin: bei 500.000 Coins 10 % -
-- auch dann bleibt das Spiel weit unter Pari.

gamble.JACKPOT_SEED = 10000
gamble.JACKPOT_PER_COIN = 2e-7   -- Chance pro eingesetztem Coin, Ø-Topf ≈ Grundstock + Anteil / das
gamble.JACKPOT_MAX_CHANCE = 0.01 -- mehr als 1 % pro Dreh gibt es nicht, egal wie hoch der Einsatz

function gamble.jackpot_share()
  return settings.global["item-gamble-jackpot-share"].value
end

function gamble.jackpot()
  storage.jackpot = storage.jackpot or { amount = gamble.JACKPOT_SEED }
  return storage.jackpot
end

-- Chance eines Drehs mit so vielen bezahlten Coins (Einsatz × Multiplikator)
function gamble.jackpot_chance(paid)
  if gamble.jackpot_share() <= 0 then
    return 0
  end
  return math.min(gamble.JACKPOT_MAX_CHANCE, paid * gamble.JACKPOT_PER_COIN)
end

-- Einzahlen und würfeln. Gibt den Gewinn zurück oder nil. Der Topf wird sofort
-- geleert, damit kein zweiter Spieler denselben Topf gewinnt, solange die Walze läuft.
local function roll_jackpot(player, rng, paid)
  local share = gamble.jackpot_share()
  if share <= 0 or paid <= 0 then
    return nil
  end
  local pot = gamble.jackpot()
  pot.amount = pot.amount + paid * share
  if rng() >= gamble.jackpot_chance(paid) then
    return nil
  end
  local won = pot.amount
  pot.amount = gamble.JACKPOT_SEED
  pot.last = { player = player.index, amount = won, tick = game.tick }
  return won
end

-- Startet einen Dreh. Liegen Freispins an, wird zuerst einer davon gespielt, sonst
-- gehen die Coins sofort vom Konto. Das Ergebnis steht sofort fest und liegt in
-- data.spin. Ausgezahlt wird erst in gamble.finish, wenn die Walze steht - sonst
-- verriete das Inventar daneben den Gewinn vorher.
function gamble.spin(player, data)
  if data.spin then
    return
  end
  local bet
  local free = gamble.next_freespin(data)
  if free then
    if not output_accepts(data, free) then
      return
    end
    free.left = free.left - 1
    if free.left <= 0 then
      table.remove(data.freespins, 1)
    end
    bet = {
      coins = free.coins,
      name = free.name,
      quality = free.quality,
      count = free.count,
      chance = free.chance,
      multi = free.multi or 1,
      free = true,
    }
  else
    local state = gamble.evaluate(data, player.force)
    if not state.ok then
      return
    end
    data.coins = data.coins - state.stake * state.multi
    bet = {
      coins = state.stake,
      name = data.target.name,
      quality = data.target.quality,
      count = state.count,
      chance = state.chance,
      multi = state.multi,
    }
  end
  local multi = bet.multi

  -- Ein Wurf: Gewinn, sonst eventuell ein Freispin (mit diesem Multiplikator) und ein
  -- Trostpreis (mal Multiplikator).
  local rng = storage.rng
  local density = settings.global["item-gamble-consolation-chance"].value
  local freespin_chance = settings.global["item-gamble-freespin-chance"].value
  local pick = values.prize_picker(rng, bet.coins)
  local won = rng() < bet.chance
  local jackpot = not bet.free and roll_jackpot(player, rng, bet.coins * multi) or nil
  local prize, freespins = nil, 0
  if not won then
    if rng() < freespin_chance then
      freespins = 1
    end
    if density > 0 and rng() < density then
      prize = pick()
    end
  end

  -- Die Walze zeigt das Ergebnis: ein Gewinn, sonst Freispins, ein Trostpreis oder ein
  -- leeres Feld. Ihre Felder tragen die einfachen Mengen, die GUI zeigt sie mal
  -- Multiplikator.
  local plan = reel.plan(rng, won, bet.chance, { density = density, pick = pick, freespin = freespin_chance })
  if not won and (prize or freespins > 0 or plan.fill) then
    plan.fill = plan.fill or {}
    plan.fill[plan.stop] = freespins > 0 and { freespin = freespins } or prize
  end
  local prizes = {}
  if prize then
    prizes[1] = { coins = prize.coins * multi }
  end
  data.last = nil
  data.spin = {
    won = won,
    wins = won and 1 or 0,
    multi = multi,
    free = bet.free,
    freespins = freespins,
    bet = bet,
    chance = bet.chance,
    name = bet.name,
    quality = bet.quality,
    count = bet.count * multi,
    coins = bet.coins * multi,
    frame = 0,
    reel = plan,
    prizes = prizes,
    jackpot = jackpot,
  }
  storage.spins[player.index] = true
end

-- ── Statistik ───────────────────────────────────────────────────────────────
--
-- Pro Spieler in Coins: eingewechselt, eingesetzt, zurück, dazu Drehs, Gewinne,
-- Freispins und der wertvollste Treffer. Eingesetzt zählt nur, was bezahlt wurde
-- (Freispins kosten nichts). Zurück zählen Trostpreise und Gewinne zu dem, was sie
-- beim Einwechseln brächten - so zeigt das Verhältnis den ganzen Hausvorteil.

function gamble.stats(data)
  data.stats = data.stats or { staked = 0, returned = 0, spins = 0, wins = 0, freespins = 0, jackpots = 0 }
  return data.stats
end

function gamble.reset_stats(data)
  data.stats = nil
end

local function item_coins(stack)
  return values.is_selectable(stack.name) and values.coins(stack.name, stack.quality, stack.count) or 0
end

local function record_stats(data, result, wins, prizes)
  local stats = gamble.stats(data)
  stats.spins = stats.spins + 1
  if result.free then
    stats.freespins = stats.freespins + 1
  elseif result.bet then
    stats.staked = stats.staked + (result.bet.coins or 0) * (result.multi or 1)
  end
  if wins > 0 then
    stats.wins = stats.wins + 1
    local hit = { name = result.name, quality = result.quality, count = result.count * wins }
    hit.value = item_coins(hit)
    stats.returned = stats.returned + hit.value
    if not stats.best or hit.value > stats.best.value then
      stats.best = hit
    end
  end
  for _, prize in ipairs(prizes) do
    stats.returned = stats.returned + (prize.coins or item_coins(prize))
  end
  if result.jackpot then
    stats.returned = stats.returned + result.jackpot
    stats.jackpots = (stats.jackpots or 0) + 1
  end
end

-- Walze steht (oder der Dreh wird abgebrochen, z.B. beim Schließen): auszahlen.
-- Gibt das Ergebnis zurück, nil wenn kein Dreh lief.
function gamble.finish(player, data)
  local result = data.spin
  if not result then
    return nil
  end
  data.spin = nil
  storage.spins[player.index] = nil
  -- Freispins gelten ab jetzt, vorher würde der Knopf sie verraten
  if (result.freespins or 0) > 0 and result.bet then
    add_freespins(data, result.bet, result.freespins)
  end
  -- Gewinne in den Gewinn-Bereich; was nicht passt (z.B. Abbruch beim Schließen),
  -- ins Inventar, der Rest auf den Boden. Trostpreise sind Coins fürs Konto.
  local function pay(paid)
    local stack = { name = paid.name, quality = paid.quality, count = paid.count }
    grow_output(data.output_inventory, stack)
    local inserted = data.output_inventory.insert(stack)
    if inserted < stack.count then
      stack.count = stack.count - inserted
      return give(player, stack)
    end
    return 0
  end
  local wins = result.wins or (result.won and 1 or 0)
  if wins > 0 then
    result.spilled = pay({ name = result.name, quality = result.quality, count = result.count * wins })
  end
  -- Trostpreise aus 0.12.0: ein einzelner Preis statt einer Liste
  local prizes = result.prizes or (result.prize and { result.prize }) or {}
  result.prizes = prizes
  result.prize_spilled = 0
  for _, prize in ipairs(prizes) do
    if prize.coins then
      data.coins = (data.coins or 0) + prize.coins
    else
      -- Item-Trostpreis eines Drehs, der vor 0.26.0 begonnen hat
      result.prize_spilled = result.prize_spilled + pay(prize)
    end
  end
  if result.jackpot then
    data.coins = (data.coins or 0) + result.jackpot
  end
  record_stats(data, result, wins, prizes)
  data.last = result
  return result
end

function gamble.remove_player(player_index)
  local data = storage.players[player_index]
  if data then
    for _, key in pairs({ "exchange_inventory", "stake_inventory", "output_inventory", "undo_inventory" }) do
      if data[key] and data[key].valid then
        data[key].destroy()
      end
    end
  end
  storage.players[player_index] = nil
  storage.spins[player_index] = nil
  storage.flashes[player_index] = nil
  if storage.autospins then
    storage.autospins[player_index] = nil
  end
end

return gamble

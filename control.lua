local values = require("scripts.values")
local gamble = require("scripts.gamble")
local gui = require("scripts.gui")
local translate = require("scripts.translate")
local commands_debug = require("scripts.debug")
local contracts = require("scripts.contracts")
local market = require("scripts.market")

commands_debug.register_commands()
gui.register_events()
contracts.register_events()
contracts.on_paid = gui.refresh
translate.register_events()

script.on_init(function()
  gamble.init()
  contracts.init()
  market.init()
  translate.init()
  values.rebuild()
  translate.request_all()
end)

-- Neue oder geänderte Mods können neue Items und Rezepte bringen
script.on_configuration_changed(function()
  gamble.init()
  gamble.grant_existing()
  contracts.init()
  contracts.unlock_existing()
  market.init()
  translate.init()
  values.rebuild()
  translate.request_all()
  gui.reopen_all()
end)

-- Der Fortschritt steckt in den gespeicherten Werten, Qualität und Chancen nicht
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting == "item-gamble-progression-weight" then
    values.rebuild()
  end
  gui.refresh_all()
end)

-- Glücks-Forschung ändert die Chancen, offene Fenster zeigen sie gleich neu
script.on_event(defines.events.on_research_finished, function(event)
  local name = event.research.name
  if name == gamble.TECHNOLOGY or name == gamble.LUCK_TECHNOLOGY then
    gui.refresh_all()
  end
end)

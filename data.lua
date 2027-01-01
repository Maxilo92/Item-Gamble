data:extend({
  {
    type = "custom-input",
    name = "item-gamble-toggle",
    key_sequence = "ALT + G",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "item-gamble-toggle",
    order = "z[item-gamble]",
    action = "lua",
    associated_control_input = "item-gamble-toggle",
    technology_to_unlock = "item-gamble",
    unavailable_until_unlocked = true,
    icon = "__item-gamble__/graphics/shortcut-x56.png",
    icon_size = 56,
    small_icon = "__item-gamble__/graphics/shortcut-x24.png",
    small_icon_size = 24,
  },
})

-- Glücksspiel gibt es erst mit grüner Wissenschaft, damit man das frühe Spiel nicht
-- überspringt. Später verbessert eine unendliche Forschung die Chancen ein klein wenig
-- (je Stufe +1 % der Chance, nie über die Höchstchance von 50 %).
data:extend({
  {
    type = "technology",
    name = "item-gamble",
    icon = "__item-gamble__/graphics/technology/item-gamble.png",
    icon_size = 256,
    effects = {
      { type = "nothing", effect_description = { "technology-effect.item-gamble" } },
      { type = "unlock-recipe", recipe = "item-gamble-contract-chest" },
    },
    prerequisites = { "logistic-science-pack" },
    unit = {
      count = 100,
      ingredients = {
        { "automation-science-pack", 1 },
        { "logistic-science-pack", 1 },
      },
      time = 15,
    },
  },
  {
    type = "technology",
    name = "item-gamble-luck",
    icons = {
      { icon = "__item-gamble__/graphics/technology/item-gamble.png", icon_size = 256 },
      { icon = "__item-gamble__/graphics/technology/constant-luck.png", icon_size = 128, scale = 0.5, shift = { 50, 50 }, floating = true },
    },
    effects = {
      { type = "nothing", effect_description = { "technology-effect.item-gamble-luck" }, use_icon_overlay_constant = false },
    },
    prerequisites = { "item-gamble", "space-science-pack" },
    unit = {
      count_formula = "500*2^(L-1)",
      ingredients = {
        { "automation-science-pack", 1 },
        { "logistic-science-pack", 1 },
        { "chemical-science-pack", 1 },
        { "production-science-pack", 1 },
        { "utility-science-pack", 1 },
        { "space-science-pack", 1 },
      },
      time = 60,
    },
    max_level = "infinite",
    upgrade = true,
  },
})

-- Auftragskiste: eine Stahlkiste mit Messingrahmen und Münze. Was darin liegt und ein offener Auftrag
-- verlangt, wird abgeholt und dem Erbauer in Coins bezahlt.
local CHEST = "item-gamble-contract-chest"
local ICON = "__item-gamble__/graphics/icons/contract-chest.png"

local chest = table.deepcopy(data.raw.container["steel-chest"])
chest.name = CHEST
chest.minable.result = CHEST
chest.icon = ICON
chest.picture.layers[1].filename = "__item-gamble__/graphics/entity/contract-chest.png"
chest.next_upgrade = nil
chest.corpse = "steel-chest-remnants"

local item = table.deepcopy(data.raw.item["steel-chest"])
item.name = CHEST
item.place_result = CHEST
item.icon = ICON
item.order = "a[items]-c[steel-chest]-z[contract]"

data:extend({
  chest,
  item,
  {
    type = "recipe",
    name = CHEST,
    enabled = false,
    energy_required = 2,
    ingredients = {
      { type = "item", name = "steel-chest", amount = 1 },
      { type = "item", name = "electronic-circuit", amount = 5 },
    },
    results = { { type = "item", name = CHEST, amount = 1 } },
  },
})

-- =========================================================================
-- Core/Constants.lua
-- Molten Forge palette, item qualities, equipment slots, class supplies & labels
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

ns.MEDIA_PATH = "Interface\\AddOns\\GoHam\\Media\\"

ns.MEDIA = {
    ICON     = ns.MEDIA_PATH .. "GoHamIcon",
    VIGNETTE = ns.MEDIA_PATH .. "VignetteEdge",
    GLOW     = ns.MEDIA_PATH .. "GlowDisc",
    EMBLEM   = ns.MEDIA_PATH .. "RankEmblem",
    SPARK    = ns.MEDIA_PATH .. "SparkParticle",
}

ns.COLORS = {
    BG_DARK       = { 0.06, 0.05, 0.05, 0.96 },
    BG_PANEL      = { 0.09, 0.07, 0.07, 0.95 },
    BG_CARD       = { 0.13, 0.10, 0.09, 0.95 },
    BG_HOVER      = { 0.19, 0.14, 0.11, 0.98 },
    BORDER_BRONZE = { 0.50, 0.36, 0.18, 0.90 },
    BORDER_GOLD   = { 0.92, 0.68, 0.20, 1.00 },
    EMBER         = { 1.00, 0.48, 0.08, 1.00 },
    GOLD          = { 1.00, 0.82, 0.25, 1.00 },
    CRIMSON       = { 0.92, 0.22, 0.20, 1.00 },
    TEXT_MAIN     = { 0.96, 0.93, 0.88, 1.00 },
    TEXT_MUTED    = { 0.66, 0.61, 0.56, 1.00 },
    GREEN         = { 0.26, 0.88, 0.42, 1.00 },
    BLUE          = { 0.25, 0.66, 1.00, 1.00 },
    PURPLE        = { 0.78, 0.34, 0.98, 1.00 },
    ORANGE        = { 1.00, 0.52, 0.10, 1.00 },
}

ns.QUALITY_COLORS = {
    [0] = { hex = "9d9d9d", rgb = { 0.62, 0.62, 0.62 } }, -- Poor
    [1] = { hex = "ffffff", rgb = { 1.00, 1.00, 1.00 } }, -- Common
    [2] = { hex = "1eff00", rgb = { 0.12, 1.00, 0.00 } }, -- Uncommon
    [3] = { hex = "0070dd", rgb = { 0.00, 0.44, 0.87 } }, -- Rare
    [4] = { hex = "a335ee", rgb = { 0.64, 0.21, 0.93 } }, -- Epic
    [5] = { hex = "ff8000", rgb = { 1.00, 0.50, 0.00 } }, -- Legendary
}

ns.CLASS_COLORS = {
    WARRIOR     = "c79c6e",
    PALADIN     = "f58cba",
    HUNTER      = "abd473",
    ROGUE       = "fff569",
    PRIEST      = "ffffff",
    SHAMAN      = "0070de",
    MAGE        = "69ccf0",
    WARLOCK     = "9482c9",
    DRUID       = "ff7d0a",
}

function ns.GetClassHex(classFile)
    if RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile] and RAID_CLASS_COLORS[classFile].colorStr then
        return string.sub(RAID_CLASS_COLORS[classFile].colorStr, 3)
    end
    return ns.CLASS_COLORS[classFile or "WARRIOR"] or "ffd140"
end

ns.EQUIP_SLOTS = {
    { slotName = "HeadSlot",          label = "Head",      armorCore = true },
    { slotName = "NeckSlot",          label = "Neck",      armorCore = false },
    { slotName = "ShoulderSlot",      label = "Shoulders", armorCore = true },
    { slotName = "BackSlot",          label = "Cloak",     armorCore = false },
    { slotName = "ChestSlot",         label = "Chest",     armorCore = true },
    { slotName = "WristSlot",         label = "Wrists",    armorCore = true },
    { slotName = "HandsSlot",         label = "Hands",     armorCore = true },
    { slotName = "WaistSlot",         label = "Waist",     armorCore = true },
    { slotName = "LegsSlot",          label = "Legs",      armorCore = true },
    { slotName = "FeetSlot",          label = "Feet",      armorCore = true },
    { slotName = "Finger0Slot",       label = "Ring 1",    armorCore = false },
    { slotName = "Finger1Slot",       label = "Ring 2",    armorCore = false },
    { slotName = "Trinket0Slot",      label = "Trinket 1", armorCore = false },
    { slotName = "Trinket1Slot",      label = "Trinket 2", armorCore = false },
    { slotName = "MainHandSlot",      label = "Main Hand", armorCore = true },
    { slotName = "SecondaryHandSlot", label = "Off Hand",  armorCore = false },
    { slotName = "RangedSlot",        label = "Ranged",    armorCore = false },
}

ns.NON_MANA_CLASSES = {
    WARRIOR = true,
    ROGUE   = true,
}

ns.CLASS_SUPPLY_RULES = {
    HUNTER = {
        label = "Ammo / Arrows",
        minLevel = 1,
        checkType = "PROJECTILE", -- classID == 6
        minCount = 200,
        icon = "Interface\\Icons\\INV_Ammo_Arrow_02",
    },
    WARLOCK = {
        label = "Soul Shards",
        minLevel = 10,
        itemIDs = { 6265 },
        minCount = 3,
        icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02",
    },
    SHAMAN = {
        label = "Ankh (Reincarnation)",
        minLevel = 30,
        itemIDs = { 17030 },
        minCount = 1,
        icon = "Interface\\Icons\\INV_Jewelry_Talisman_06",
    },
    MAGE = {
        label = "Teleport / Portal Runes",
        minLevel = 20,
        itemIDs = { 17031, 17032 },
        minCount = 1,
        icon = "Interface\\Icons\\INV_Misc_Rune_06",
    },
    ROGUE = {
        label = "Tools / Tea / Powder",
        minLevel = 20,
        itemIDs = { 5060, 5140, 7676 },
        minCount = 1,
        icon = "Interface\\Icons\\INV_Misc_Gear_03",
    },
}

ns.STANDING_LABELS = {
    [1] = "Hated",
    [2] = "Hostile",
    [3] = "Unfriendly",
    [4] = "Neutral",
    [5] = "Friendly",
    [6] = "Honored",
    [7] = "Revered",
    [8] = "Exalted",
}

ns.GOAL_TYPES = {
    { value = "GOLD",  label = "Gold Target (g)" },
    { value = "ITEM",  label = "Item / Material" },
    { value = "LEVEL", label = "Target Level" },
    { value = "REP",   label = "Watched Faction" },
    { value = "KILLS", label = "Session Kills" },
}

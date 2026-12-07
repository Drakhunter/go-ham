-- =========================================================================
-- Core/SoundEngine.lua
-- Throttled semantic audio cues for GoHam! v2.0 practical utilities
-- =========================================================================
local _, ns = ...

local Sound = {}
ns.Sound = Sound

local lastCueTime = {}
local SK = SOUNDKIT or {}

local PACKS = {
    GLADIATOR = {
        GOAL_DONE  = { id = SK.IG_QUEST_LIST_COMPLETE or 878, cd = 0.60 },
        PREP_WARN  = { id = SK.RAID_WARNING or 8959, cd = 2.00 },
        REPAIR     = { id = SK.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, cd = 0.30 },
        SELL_JUNK  = { id = SK.LOOT_WINDOW_COIN_SOUND or 120, cd = 0.40 },
        LOOT_RARE  = { id = SK.UI_BONUS_LOOT_ROLL_END or 31579, cd = 0.50 },
        LOOT_EPIC  = { id = SK.UI_EPICLOOT_TOAST or 31578, cd = 0.80 },
        LEVEL_UP   = { id = SK.LEVELUP or 888, cd = 1.00 },
        UI_CLICK   = { id = SK.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, cd = 0.04 },
    },
    ARCANE = {
        GOAL_DONE  = { id = SK.READY_CHECK or 8960, cd = 0.60 },
        PREP_WARN  = { id = SK.IG_SPELLBOOK_OPEN or 829, cd = 2.00 },
        REPAIR     = { id = SK.IG_ABILITY_PAGE_TURN or 836, cd = 0.30 },
        SELL_JUNK  = { id = SK.LOOT_WINDOW_COIN_SOUND or 120, cd = 0.40 },
        LOOT_RARE  = { id = SK.UI_BONUS_LOOT_ROLL_END or 31579, cd = 0.50 },
        LOOT_EPIC  = { id = SK.UI_EPICLOOT_TOAST or 31578, cd = 0.80 },
        LEVEL_UP   = { id = SK.LEVELUP or 888, cd = 1.00 },
        UI_CLICK   = { id = SK.IG_CHARACTER_INFO_TAB or 841, cd = 0.04 },
    },
}

function Sound:Play(cue)
    if not cue then return end
    local packName = (ns.GetSetting and ns.GetSetting("soundPack")) or "GLADIATOR"
    if packName == "MUTED" then return end

    local pack = PACKS[packName] or PACKS.GLADIATOR
    local entry = pack[cue]
    if not entry or not entry.id then return end

    local now = ns.Clock()
    local prev = lastCueTime[cue] or 0
    if (now - prev) < (entry.cd or 0.1) then
        return
    end
    lastCueTime[cue] = now
    ns.SafePlaySound(entry.id, "SFX")
end

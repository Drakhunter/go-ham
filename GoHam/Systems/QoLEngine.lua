-- =========================================================================
-- Systems/QoLEngine.lua
-- Quality-of-Life Automation: Faster Auto-Loot, Quest & Single-Gossip Skip
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local QoL = {}
ns.QoL = QoL

local initialized = false
local lastLootTime = 0
local lastGossipTime = 0
local lastGossipKey = nil

local function SafeIsShiftDown()
    if type(IsShiftKeyDown) ~= "function" then return false end
    local ok, down = pcall(IsShiftKeyDown)
    return ok and (ns.PlainBool(down) == true)
end

local function IsAutoLootActive(rawArg)
    local argBool = ns.PlainBool(rawArg)
    if argBool ~= nil then
        return argBool
    end

    local defaultOn = false
    if type(GetCVarBool) == "function" then
        local ok, v = pcall(GetCVarBool, "autoLootDefault")
        defaultOn = ok and (ns.PlainBool(v) == true)
    elseif type(GetCVar) == "function" then
        local ok, v = pcall(GetCVar, "autoLootDefault")
        defaultOn = ok and (ns.PlainString(v) == "1")
    end

    local modHeld = false
    if type(IsModifiedClick) == "function" then
        local ok, v = pcall(IsModifiedClick, "AUTOLOOTTOGGLE")
        modHeld = ok and (ns.PlainBool(v) == true)
    end

    return defaultOn ~= modHeld
end

local function OnLootReady(_, rawAutoLoot)
    if not (ns.GetSetting and ns.GetSetting("fasterAutoLoot")) then return end
    if ns.Suite and ns.Suite:IsFeatureOwnedByOther("loot.fasterAutoLoot", "GoHam") then return end
    if not IsAutoLootActive(rawAutoLoot) then return end

    local now = ns.Clock()
    if (now - lastLootTime) < 0.05 then return end
    lastLootTime = now

    if type(GetNumLootItems) ~= "function" or type(LootSlot) ~= "function" then return end
    local okN, numItems = pcall(GetNumLootItems)
    numItems = (okN and ns.PlainNumber(numItems)) or 0
    if numItems <= 0 then return end

    for slot = numItems, 1, -1 do
        local canLoot = true
        if type(LootSlotHasItem) == "function" then
            local okHas, hasItem = pcall(LootSlotHasItem, slot)
            if okHas and ns.PlainBool(hasItem) == false then
                canLoot = false
            end
        end
        if canLoot and type(GetLootSlotInfo) == "function" then
            local okInfo, _, _, _, _, locked = pcall(GetLootSlotInfo, slot)
            if okInfo and ns.PlainBool(locked) == true then
                canLoot = false
            end
        end
        if canLoot then
            pcall(LootSlot, slot)
        end
    end
end

local function OnQuestDetail()
    if not (ns.GetSetting and ns.GetSetting("autoAcceptQuests")) then return end
    if ns.Suite and ns.Suite:IsFeatureOwnedByOther("quest.autoAutomation", "GoHam") then return end
    if ns.Integrations and ns.Integrations.IsZygorHandlingQuest and ns.Integrations:IsZygorHandlingQuest("accept") then return end
    if SafeIsShiftDown() then return end

    if type(QuestGetAutoAccept) == "function" then
        local okAuto, isAuto = pcall(QuestGetAutoAccept)
        if okAuto and ns.PlainBool(isAuto) == true then
            if type(AcknowledgeAutoAcceptQuest) == "function" then
                pcall(AcknowledgeAutoAcceptQuest)
            elseif type(CloseQuest) == "function" then
                pcall(CloseQuest)
            end
            return
        end
    end

    if type(AcceptQuest) == "function" then
        if not ns.GetSetting or ns.GetSetting("preserveChronicleLore") ~= false then
            if ns.Suite then
                ns.Suite:Emit("BEFORE_AUTO_QUEST_DETAIL")
            end
        end
        pcall(AcceptQuest)
    end
end

local function OnQuestProgress()
    if not (ns.GetSetting and ns.GetSetting("autoTurnInQuests")) then return end
    if ns.Suite and ns.Suite:IsFeatureOwnedByOther("quest.autoAutomation", "GoHam") then return end
    if ns.Integrations and ns.Integrations.IsZygorHandlingQuest and ns.Integrations:IsZygorHandlingQuest("turnin") then return end
    if SafeIsShiftDown() then return end

    if type(IsQuestCompletable) == "function" and type(CompleteQuest) == "function" then
        local ok, completable = pcall(IsQuestCompletable)
        if ok and ns.PlainBool(completable) == true then
            pcall(CompleteQuest)
        end
    end
end

local function OnQuestComplete()
    if not (ns.GetSetting and ns.GetSetting("autoTurnInQuests")) then return end
    if ns.Suite and ns.Suite:IsFeatureOwnedByOther("quest.autoAutomation", "GoHam") then return end
    if ns.Integrations and ns.Integrations.IsZygorHandlingQuest and ns.Integrations:IsZygorHandlingQuest("turnin") then return end
    if SafeIsShiftDown() then return end

    if type(GetNumQuestChoices) ~= "function" or type(GetQuestReward) ~= "function" then return end
    local ok, numChoices = pcall(GetNumQuestChoices)
    numChoices = (ok and ns.PlainNumber(numChoices)) or 0
    if numChoices <= 1 then
        if not ns.GetSetting or ns.GetSetting("preserveChronicleLore") ~= false then
            if ns.Suite then
                ns.Suite:Emit("BEFORE_AUTO_QUEST_COMPLETE")
            end
        end
        pcall(GetQuestReward, 1)
    end
end

local function SafeCountVarargs(ok, ...)
    if not ok then return 0 end
    return select("#", ...)
end

local function GetNpcThrottleKey()
    if type(UnitGUID) == "function" then
        local ok, guid = pcall(UnitGUID, "npc")
        guid = ok and ns.PlainString(guid)
        if guid and guid ~= "" then return guid end
    end
    return ns.GetUnitNameSafe("npc") or "npc"
end

local function OnGossipShow()
    if not (ns.GetSetting and ns.GetSetting("autoSkipSingleGossip")) then return end
    if ns.Suite and ns.Suite:IsFeatureOwnedByOther("gossip.autoSkip", "GoHam") then return end
    if (not ns.GetSetting or ns.GetSetting("preserveChronicleLore") ~= false)
        and ns.Suite and ns.Suite:Query("ChronicleWeaver", "IsCurrentGossipLorePlaque", true) == true then
        return
    end
    if SafeIsShiftDown() then return end

    local npcKey = GetNpcThrottleKey()
    local now = ns.Clock()
    if lastGossipKey == npcKey and (now - lastGossipTime) < 1.0 then
        return
    end

    if C_GossipInfo and type(C_GossipInfo.GetOptions) == "function" then
        local okAv, avail = pcall(C_GossipInfo.GetAvailableQuests)
        local okAc, active = pcall(C_GossipInfo.GetActiveQuests)
        local okOp, opts = pcall(C_GossipInfo.GetOptions)

        avail = okAv and ns.Plain(avail)
        active = okAc and ns.Plain(active)
        opts = okOp and ns.Plain(opts)

        if type(avail) == "table" and type(active) == "table" and type(opts) == "table" then
            if #avail == 0 and #active == 0 and #opts == 1 then
                local opt = opts[1]
                local optID = type(opt) == "table" and ns.PlainNumber(opt.gossipOptionID)
                lastGossipKey = npcKey
                lastGossipTime = now
                if optID and type(C_GossipInfo.SelectOption) == "function" then
                    pcall(C_GossipInfo.SelectOption, optID)
                elseif type(SelectGossipOption) == "function" then
                    pcall(SelectGossipOption, 1)
                end
            end
        end
        return
    end

    if type(GetGossipOptions) == "function" and type(SelectGossipOption) == "function" then
        local availCount = type(GetGossipAvailableQuests) == "function" and SafeCountVarargs(pcall(GetGossipAvailableQuests)) or 0
        local activeCount = type(GetGossipActiveQuests) == "function" and SafeCountVarargs(pcall(GetGossipActiveQuests)) or 0
        local optValues = SafeCountVarargs(pcall(GetGossipOptions))

        if availCount == 0 and activeCount == 0 and optValues == 2 then
            lastGossipKey = npcKey
            lastGossipTime = now
            pcall(SelectGossipOption, 1)
        end
    end
end

function QoL:Init()
    if initialized then return end
    initialized = true

    ns.RegisterEvent("LOOT_READY", OnLootReady)
    ns.RegisterEvent("QUEST_DETAIL", OnQuestDetail)
    ns.RegisterEvent("QUEST_PROGRESS", OnQuestProgress)
    ns.RegisterEvent("QUEST_COMPLETE", OnQuestComplete)
    ns.RegisterEvent("GOSSIP_SHOW", OnGossipShow)
end

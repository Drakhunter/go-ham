-- =========================================================================
-- Core/EventBus.lua
-- Safe WoW event dispatcher + internal pub/sub message bus
--
-- Standardized Internal Topics:
--   "SESSION_UPDATED"       (metrics)
--   "LOOT_RECORDED"         (entry)
--   "MERCHANT_SCAN_UPDATED" (bagStats)
--   "QUEST_AUDIT_UPDATED"   (questSummary)
--   "CONSUMABLES_UPDATED"   (consumableState)
--   "PREP_UPDATED"          (report)
--   "GOALS_UPDATED"         ()
--   "GOAL_COMPLETED"        (goal)
--   "ALTS_UPDATED"          ()
--   "CALLOUT"               (payload) -- { kind, title, subtitle, color, icon, sound, duration }
--   "DB_UPDATED"            ()
--   "SETTINGS_CHANGED"      (key, value)
-- =========================================================================
local _, ns = ...

local eventFrame = CreateFrame("Frame")
local wowHandlers = {}
local topicHandlers = {}

local function AppendHandler(list, fn)
    local out = {}
    if list then
        for i = 1, #list do
            if list[i] == fn then
                return list
            end
            out[i] = list[i]
        end
    end
    out[#out + 1] = fn
    return out
end

local function RemoveHandler(list, fn)
    if not list then return nil end
    local out = {}
    for i = 1, #list do
        if list[i] ~= fn then
            out[#out + 1] = list[i]
        end
    end
    if #out == 0 then return nil end
    return out
end

local function DispatchList(list, ...)
    if not list then return end
    for i = 1, #list do
        local fn = list[i]
        if type(fn) == "function" then
            xpcall(fn, CallErrorHandler, ...)
        end
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    DispatchList(wowHandlers[event], event, ...)
end)

function ns.RegisterEvent(event, handler)
    if type(event) ~= "string" or type(handler) ~= "function" then return end
    if not wowHandlers[event] then
        ns.SafeRegisterEvent(eventFrame, event)
    end
    wowHandlers[event] = AppendHandler(wowHandlers[event], handler)
end

function ns.UnregisterEvent(event, handler)
    local remaining = RemoveHandler(wowHandlers[event], handler)
    wowHandlers[event] = remaining
    if not remaining and eventFrame.UnregisterEvent then
        pcall(eventFrame.UnregisterEvent, eventFrame, event)
    end
end

function ns.On(topic, handler)
    if type(topic) ~= "string" or type(handler) ~= "function" then return end
    topicHandlers[topic] = AppendHandler(topicHandlers[topic], handler)
end

function ns.Off(topic, handler)
    topicHandlers[topic] = RemoveHandler(topicHandlers[topic], handler)
end

function ns.Emit(topic, ...)
    DispatchList(topicHandlers[topic], ...)
end

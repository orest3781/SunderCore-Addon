-- From the repository root, run lua tests/addon.lua
local listeners, timers = {}, {}
SlashCmdList = {}
local frame = {}
function frame:RegisterEvent(name) listeners[name] = true end
function frame:RegisterUnitEvent(name, unit)
    assert(unit == "player")
    self:RegisterEvent(name)
end
function frame:SetScript(key, callback) self[key] = callback end
function CreateFrame() return frame end
local function fire(name, ...)
    assert(listeners[name], "Event not registered: " .. name)
    frame:OnEvent(name, ...)
end
local function flush()
    while #timers > 0 do table.remove(timers, 1)() end
end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }

local secret, now, inCombat, split = {}, 100, false, true
function issecretvalue(value) return value == secret end
function GetServerTime() return now end
function InCombatLockdown() return inCombat end
function UnitName()
    if split then return "Example", "Hunter" end
    return "Example Hunter", "Hunter"
end
function UnitClass() return "Hunter", "HUNTER" end
function UnitRace() return "Orc", "Orc" end
function UnitLevel() return 12 end
function UnitFactionGroup() return "Horde" end
function UnitXP() return 143 end
function UnitXPMax() return 10100 end
function GetRealZoneText() return "The Barrens" end
function GetMoney() return 500 end
function UnitArmor() return 102, 120 end
function UnitStat(_, stat) return 30, 30 + stat end
function UnitPowerType() return 0, "MANA" end
function UnitPowerMax() return 210 end
function UnitHealthMax() return 200 end
function UnitAttackPower() return 21, 9, -1 end
function UnitRangedAttackPower() return 62 end
function GetCritChance() return secret end
function GetRangedCritChance() return 4.5 end

local items = { [4] = 1, [18] = 2, [19] = 3 }
local cached = false
function GetInventoryItemID(_, slot) if slot ~= 18 then return items[slot] end end
function GetInventoryItemTexture(_, slot)
    if slot == 18 then return [[Interface\Icons\inv_bow.blp]] end
    return 12345
end
function GetInventoryItemLink(_, slot)
    if slot == 18 then return "|Hitem:2:extension|h[A Bow]|h" end
end
function GetInventoryItemQuality(_, slot) if slot == 18 then return 0 end end
C_Item = {
    GetItemInfo = function(key)
        if key == 1 then return "A Shirt", nil, 1, 1 end
        if key == 3 and not cached then return nil end
        if key == 3 then return "Tabard", nil, 2, 2 end
        return "Bow", nil, 1, 8
    end,
    GetDetailedItemLevelInfo = function(key) if type(key) == "string" then return 9 end end,
}

local here = arg[0]:gsub("[^/\\]+$", "")
dofile(here .. "../SunderCore/SunderCore.lua")
SunderCoreDB = { characters = { Other = { seen = 10 } } }
fire("PLAYER_LOGIN")
split = false
fire("PLAYER_ENTERING_WORLD")
flush()
local roster = SunderCoreDB.characters
local player = assert(roster["Example Hunter"])
local journey = player.journal
assert(#journey == 1 and journey[1].kind == "start" and journey[1].at == 100)
assert(player.generation == 1 and not player.generationStarted and journey[1].seq == 1)
assert(journey[1].level == 12 and journey[1].zone == "The Barrens")
assert(not roster.Example and not roster["Example Hunter Hunter"] and roster.Other.seen == 10)
assert(player.seen == 100 and player.gearSeen == 100 and player.money == 500 and player.class == "HUNTER")
assert(player.zone == "The Barrens" and player.mapID == nil and player.instanceID == nil)
assert(player.stats.agility == 32 and player.stats.spirit == 35 and player.stats.armor == 120)
assert(player.stats.crit == nil and player.stats.rangedCrit == 4.5)
assert(player.stats.attackPower == 29 and player.stats.rangedAttackPower == 62)
assert(player.stats.health == 200 and player.stats.power == 210 and player.stats.powerType == "MANA")
assert(#player.equipment == 3 and player.equipment[1].slot == 4 and player.equipment[3].slot == 19)
local bow = player.equipment[2]
assert(bow.itemID == 2 and bow.name == "A Bow" and bow.itemLevel == 9 and bow.quality == 0)
assert(bow.icon == "inv_bow" and not bow.link and player.equipment[1].icon == 12345)
assert(not player.equipment[3].name)
cached = true
fire("GET_ITEM_INFO_RECEIVED", 77, true)
assert(#timers == 0)
fire("GET_ITEM_INFO_RECEIVED", 3, true)
flush()
assert(player.equipment[3].name == "Tabard")
assert(#journey == 1)
items[4] = nil
inCombat = true
now = 101
fire("PLAYER_EQUIPMENT_CHANGED")
fire("PLAYER_XP_UPDATE")
flush()
assert(#player.equipment == 3 and player.gearSeen == 100 and player.seen == 100)
inCombat = false
fire("PLAYER_REGEN_ENABLED")
-- No hasCurrent flag: one blank read does not prove a removal.
assert(#player.equipment == 3 and player.gearSeen == 100)
flush()
assert(#player.equipment == 2 and player.gearSeen == 101)
assert(#journey == 1 and player.journalSeq == 1)
assert(player.knownGearIDs[1] and player.knownGearIDs[2] and player.knownGearIDs[3])
function UnitHealthMax() return 215 end
fire("UNIT_STATS", "player")
fire("UNIT_MAXHEALTH", "player")
assert(#timers == 1)
flush()
assert(player.stats.health == 215)
-- A zone can become available only after the first event. Multiple related
-- notifications and a stat refresh should still schedule just one retry.
local map, inside = nil, false
local maps = {
    [1456] = { mapType = 3, name = "Thunder Bluff", parentMapID = 1412 },
    [4422] = { mapType = 5, name = "Inn", parentMapID = 1456 },
    [1412] = { mapType = 3, name = "Mulgore" },
    [1414] = { mapType = 2, name = "Kalimdor" },
    [9999] = { mapType = 5, name = "Cave", parentMapID = 9999 },
}
C_Map = {
    GetBestMapForUnit = function(unit) assert(unit == "player"); return map end,
    GetMapInfo = function(id) return maps[id] end,
}
function IsInInstance() return inside end
function GetInstanceInfo() return "Wailing Caverns", "party", 1, "", 5, 0, false, 43 end
function GetRealZoneText() return "Thunder Bluff" end
function GetZoneText() return "Inn" end
fire("ZONE_CHANGED_NEW_AREA")
assert(player.zone == "Thunder Bluff" and not player.mapID)
fire("UNIT_STATS", "player")
fire("ZONE_CHANGED_INDOORS")
fire("PLAYER_UPDATE_RESTING")
assert(#timers == 1)
map = 4422
flush()
assert(player.zone == "Thunder Bluff" and player.mapID == 1456)
assert(#journey == 2 and journey[2].kind == "zone" and journey[2].mapID == 1456)
function GetRealZoneText() return "Mulgore" end
fire("ZONE_CHANGED_NEW_AREA")
assert(player.zone == "Mulgore" and player.mapID == nil)
map = 1412
flush()
assert(player.zone == "Mulgore" and player.mapID == 1412)
assert(#journey == 3 and journey[3].zone == "Mulgore" and journey[3].mapID == 1412)
function GetRealZoneText() return "Thunder Bluff" end
map = 1414
fire("ZONE_CHANGED")
assert(player.zone == "Thunder Bluff" and player.mapID == nil)
map = 9999
fire("ZONE_CHANGED")
assert(player.zone == "Thunder Bluff" and player.mapID == nil)
inside, map = true, 1412
fire("PLAYER_ENTERING_WORLD")
assert(player.zone == "Wailing Caverns" and player.instanceID == 43 and not player.mapID)
function GetRealZoneText() return "" end
function GetZoneText() return secret end
function GetInstanceInfo() error("Not ready") end
flush()
assert(player.zone == "Wailing Caverns" and player.instanceID == 43)
assert(#journey == 4 and journey[4].instanceID == 43 and not journey[4].mapID)
inside, map, inCombat = false, secret, true
fire("ZONE_CHANGED_NEW_AREA")
assert(player.zone == "Wailing Caverns" and player.instanceID == 43)
map = 1412
fire("ZONE_CHANGED_NEW_AREA")
assert(player.zone == "Mulgore" and player.mapID == 1412 and not player.instanceID)
inCombat = false
flush()
assert(#journey == 5 and journey[5].kind == "zone" and journey[5].zone == "Mulgore")
now = 103
items[19] = nil
fire("PLAYER_EQUIPMENT_CHANGED")
assert(#player.equipment == 2 and player.gearSeen == 101)
flush()
assert(#player.equipment == 1 and player.gearSeen == 103 and #journey == 5)
map = 1456
fire("ZONE_CHANGED_NEW_AREA")
assert(player.zone == "Thunder Bluff" and player.mapID == 1456)
now = 110
function GetMoney() return 0 end
function UnitHealthMax() return 0 end
map = 1412
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_LOGOUT")
flush()
assert(player.zone == "Thunder Bluff" and player.mapID == 1456)
assert(player.seen == 110 and player.gearSeen == 103 and player.stats.health == 215 and player.money == 500)
assert(journey[#journey].zone == "Thunder Bluff" and journey[#journey].kind == "zone")

local function login()
    dofile(here .. "../SunderCore/SunderCore.lua")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
    flush()
end

-- Re-loading the addon and resolving the name and map a second time must not
-- append duplicate visits or report the entire initial inventory as new.
local prior = #journey
-- Simulate an older numbered-by-position save.
player.generation, player.journalSeq = nil, nil
for _, event in ipairs(journey) do event.seq = nil end
now, map = 115, 1456
login()
assert(player.journal == journey and #journey == prior)
assert(player.generation == 1 and not player.generationStarted and player.journalSeq == prior)
for index, event in ipairs(journey) do assert(event.seq == index) end

-- Upgrade an existing save without changing its historical time or level.
local level = 5
function UnitName() return "Second" end
function UnitLevel() return level end
local second = { name = "Second", zone = "Mulgore", seen = 85, level = 5 }
roster.Second = second
login()
local entries = second.journal
assert(#entries == 2 and entries[1].kind == "start" and entries[1].at == 85)
assert(entries[1].zone == "Mulgore" and entries[1].level == 5)
assert(entries[2].kind == "zone" and entries[2].at == 115 and entries[2].mapID == 1456)
assert(#journey == prior and player.seen == 115)

-- Distinct ordered events in the same second. A short-lived blank slot
-- during a swap is not a removal, and refreshing item details is not a swap.
now, items[4] = 120, 1
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
assert(#entries == 3 and entries[3].item.itemID == 1 and not entries[3].previous)
items[4] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
assert(#entries == 3)
assert(second.equipment[1].slot == 4 and second.equipment[1].itemID == 1)
cached, items[4] = false, 3
flush()
assert(#entries == 4 and entries[4].item.itemID == 3 and entries[4].previous.itemID == 1)
assert(entries[4].at == entries[3].at and not entries[4].item.name)
assert(not entries[4].previous.icon and not entries[4].previous.itemLevel)
cached = true
fire("GET_ITEM_INFO_RECEIVED", 3, true)
flush()
assert(#entries == 4 and entries[4].item.name == "Tabard" and entries[4].item.quality == 2)
fire("PLAYER_EQUIPMENT_CHANGED", 4)
items[4] = nil
fire("UNIT_INVENTORY_CHANGED", "player")
flush()
items[4] = 3
fire("UNIT_INVENTORY_CHANGED", "player")
flush()
assert(#entries == 4)

-- UnitLevel can still be stale when PLAYER_LEVEL_UP arrives. The payload
-- alone should survive /reload, including when stat reads are restricted.
now, inCombat = 121, true
fire("PLAYER_LEVEL_UP", secret)
fire("PLAYER_LEVEL_UP", 6)
fire("PLAYER_LEVEL_UP", 6)
assert(#entries == 5 and entries[5].kind == "level" and entries[5].level == 6)
assert(entries[5].zone == "Thunder Bluff" and entries[5].at == 121)
inCombat = false
fire("PLAYER_XP_UPDATE")
flush()
assert(#entries == 5 and second.level == 6)
level = 6
fire("UNIT_LEVEL", "player")
flush()
assert(#entries == 5)

-- No timer between the map change, gear removal, level and logout.
now, map, items[4] = 130, 1412, nil
fire("ZONE_CHANGED_NEW_AREA")
fire("PLAYER_EQUIPMENT_CHANGED", 4, false)
fire("PLAYER_LEVEL_UP", 7)
fire("PLAYER_LOGOUT")
flush()
assert(#entries == 7 and entries[6].kind == "zone" and entries[6].zone == "Mulgore")
assert(second.equipment[1].slot == 18 and second.gearSeen == 130)
assert(entries[7].kind == "level" and entries[7].level == 7 and entries[7].at == 130)
assert(second.seen == 130 and #journey == prior)

-- Keep the most recent 500 events in chronological array order. Repeated
-- visits to the same two zones should survive trimming and login.
level = 7
login()
for i = 1, 505 do
    now, map = 200 + i, i % 2 == 0 and 1412 or 1456
    fire("ZONE_CHANGED_NEW_AREA")
    flush()
end
assert(#entries == 500 and entries[1].at == 206 and entries[500].at == 705)
for index, entry in ipairs(entries) do
    assert(entry.at == 205 + index and entry.kind == "zone" and entry.seq == 12 + index)
end
login()
assert(#entries == 500 and entries[1].at == 206 and entries[500].at == 705)
assert(second.journalSeq == 512 and entries[1].seq == 13 and entries[500].seq == 512)
now, map = 706, 1412
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(#entries == 500 and entries[1].seq == 14 and entries[500].seq == 513)
-- Earlier gear rows are gone, but a return to a known shirt stays quiet.
items[4] = 1
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
flush()
assert(second.equipment[1].itemID == 1 and second.journalSeq == 513)
items[4] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 4, false)
flush()

-- A rerolled name must not transfer a different class's equipment or visits.
function UnitClass() return "Druid", "DRUID" end
login()
assert(roster.Second ~= second and #roster.Second.journal == 1)
assert(roster.Second.journal[1].kind == "start" and roster.Second.journal[1].level == 7)
assert(roster.Second.generation == 2 and roster.Second.generationStarted == 706)
assert(roster.Second.journal[1].seq == 1)

-- The old map ID can survive both the crossing and an already queued retry.
function UnitName() return "Third" end
local real = "Thunder Bluff"
function GetRealZoneText() return real end
now, map, items[4] = 800, 1456, 1
login()
local third = roster.Third
fire("UNIT_STATS", "player")
now, real = 801, "Mulgore"
fire("ZONE_CHANGED_NEW_AREA")
assert(third.zone == "Mulgore" and not third.mapID and #timers == 1)
table.remove(timers, 1)()
assert(third.zone == "Mulgore" and not third.mapID and #timers == 1)
map = 1412
flush()
assert(third.zone == "Mulgore" and third.mapID == 1412 and #third.journal == 2)
now, real = 802, "Thunder Bluff"
fire("ZONE_CHANGED_NEW_AREA")
flush()
fire("PLAYER_LOGOUT")
assert(third.zone == "Thunder Bluff" and not third.mapID and #third.journal == 3)
map = 1456
login()
assert(third.mapID == 1456 and #third.journal == 3)

-- Seeing a new level via XP before the level-up notification must commit the
-- level immediately. A following zone change must not relocate the milestone.
now, level = 803, 8
fire("PLAYER_XP_UPDATE", "player")
assert(third.journal[4].kind == "level" and third.journal[4].level == 8)
fire("PLAYER_LEVEL_UP", 8)
now, real, map = 804, "Mulgore", 1412
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(#third.journal == 5 and third.journal[4].zone == "Thunder Bluff" and third.journal[4].at == 803)
assert(third.journal[5].kind == "zone" and third.journal[5].zone == "Mulgore")
now, level = 805, 9
fire("UNIT_LEVEL", "player")
fire("PLAYER_LEVEL_UP", 9)
assert(#third.journal == 6 and third.journal[6].kind == "level" and third.journal[6].at == 805)
flush()

-- A blank during a swap must not erase a slot or advance its capture time
-- even when the next thing the player does is /reload.
local gearSeen = third.gearSeen
now, items[4] = 806, nil
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
fire("PLAYER_LOGOUT")
flush()
assert(third.gearSeen == gearSeen and third.equipment[1].itemID == 1 and #third.journal == 6)
items[4] = 3
login()
assert(third.equipment[1].itemID == 3 and #third.journal == 6)
now, items[4] = 807, nil
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
flush()
assert(third.gearSeen == 806 and third.equipment[1].itemID == 3)
items[4] = 1
fire("UNIT_INVENTORY_CHANGED", "player")
flush()
assert(third.gearSeen == 807 and third.equipment[1].itemID == 1 and #third.journal == 6)
-- Explicit removal wins even if the API still returns the old item.
now = 808
fire("PLAYER_EQUIPMENT_CHANGED", 4, false)
fire("PLAYER_LOGOUT")
flush()
assert(third.equipment[1].slot == 18 and third.gearSeen == 808)
assert(#third.journal == 6 and third.knownGearIDs[1] and third.knownGearIDs[3])

-- A transient lower level in the same session, or on the first login read,
-- must not destroy a save. A sustained login regression without a matching
-- GUID identifies a new character, even with identical class and race.
function UnitName() return "Fourth" end
local guid, realm
function UnitGUID(unit) assert(unit == "player"); return guid end
function GetRealmName() return realm end
level, now = 12, 900
login()
local fourth = roster.Fourth
level, now = 1, 901
fire("PLAYER_XP_UPDATE")
fire("PLAYER_ENTERING_WORLD")
flush()
assert(roster.Fourth == fourth and fourth.level == 12 and #fourth.journal == 1)
dofile(here .. "../SunderCore/SunderCore.lua")
fire("PLAYER_LOGIN")
assert(roster.Fourth == fourth and fourth.level == 12)
level = 12
fire("PLAYER_ENTERING_WORLD")
flush()
assert(roster.Fourth == fourth and fourth.generation == 1)
level, now = 1, 902
login()
local reroll = roster.Fourth
assert(reroll ~= fourth and reroll.generation == 2 and reroll.generationStarted == 902)
assert(#reroll.journal == 1 and reroll.journal[1].level == 1 and reroll.journal[1].seq == 1)
level, guid, realm = 2, "Player-One", "Forest"
fire("PLAYER_XP_UPDATE")
assert(reroll.guid == guid and reroll.realm == realm)
assert(#reroll.journal == 2 and reroll.journal[2].kind == "level" and reroll.journal[2].level == 2)
level, now = 1, 903
login()
assert(roster.Fourth == reroll and reroll.level == 2 and reroll.generationStarted == 902)

-- A temporarily restricted GUID leaves the saved profile, equipment and
-- journal intact. Once available, a different GUID starts its own history.
level, now, guid, items[4], map, real = 2, 904, secret, 3, 1456, "Thunder Bluff"
local oldSeen, oldGear = reroll.seen, reroll.equipment
login()
assert(roster.Fourth == reroll and reroll.seen == oldSeen and reroll.equipment == oldGear)
assert(reroll.guid == "Player-One" and #reroll.journal == 2 and reroll.zone == "Mulgore")
guid = "Player-Two"
fire("PLAYER_ENTERING_WORLD")
flush()
local replacement = roster.Fourth
assert(replacement ~= reroll and replacement.generation == 3 and replacement.generationStarted == 904)
assert(replacement.guid == "Player-Two" and replacement.realm == "Forest")
assert(#replacement.journal == 1 and replacement.journal[1].seq == 1)
assert(replacement.equipment[1].itemID == 3 and replacement.zone == "Thunder Bluff")
now, guid, realm = 905, secret, "Ocean"
login()
assert(roster.Fourth ~= replacement and roster.Fourth.generation == 4)
assert(roster.Fourth.realm == "Ocean" and not roster.Fourth.guid and roster.Fourth.generationStarted == 905)
now, guid = 906, "Player-Three"
login()
assert(roster.Fourth.guid == guid and roster.Fourth.generation == 4 and roster.Fourth.generationStarted == 905)

-- Without a stable ID, independently changing race is also a replacement.
function UnitName() return "Fifth" end
guid, realm, now = nil, "Forest", 907
login()
local fifth = roster.Fifth
function UnitRace() return "Tauren", "Tauren" end
now = 908
login()
assert(roster.Fifth ~= fifth and roster.Fifth.generation == 2 and roster.Fifth.generationStarted == 908)
assert(roster.Fifth.race == "Tauren" and roster.Fifth.journalSeq == 1)

-- Ordinary login reads the player's body even when the barber component
-- hasn't loaded yet. No fallback to a fabricated male appearance.
local hero = roster.Fifth
assert(not hero.appearance)
local logs, output = {}, print
function print(message) logs[#logs + 1] = message end
function UnitSex() return 3 end
guid = "Player-Five"
login()
assert(hero.appearance.body == 1 and not next(hero.appearance.choices))
local sex, race, changed, form, altered, model = 0, "Tauren", false, 0, false, nil
local barberBody = 0
local categories
function UnitSexBase() return sex end
function GetShapeshiftForm() return form end
C_BarberShop = {
    GetCurrentCharacterData = function() return {fileName = race, sex = barberBody} end,
    GetAvailableCustomizations = function() return categories end,
    HasAnyChanges = function() return changed end,
    IsViewingAlteredForm = function() return altered end,
    GetViewingChrModel = function() return model end,
}
local function option(id, value)
    return { id = id, choices = {{id = 123}, {id = value, name = "private"}}, currentChoiceIndex = 2 }
end
local face, horns = option(71, 1085), option(27, 98)
local valid = {
    {options = {face, {isSound = true, id = 13}}},
    {spellShapeshiftFormID = 1, options = {option(17, 117)}},
    {chrModelID = 32, options = {option(18, 118)}},
    {options = {horns}},
}
categories = valid
login()
local look = hero.appearance
assert(look.body == 0 and look.choices[71] == 1085 and look.choices[27] == 98)
assert(not look.choices[13] and not look.choices[17] and not look.choices[18])
assert(not look.name and not look.guid and #logs == 0)
categories = nil
login()
assert(hero.appearance == look and #logs == 0)
assert(SLASH_SUNDERCORELOOK1 == "/sclook")
SlashCmdList.SUNDERCORELOOK()
assert(logs[1]:find("retained"))

-- Retry a delayed open once. Hovering or cancelling must leave the last
-- committed IDs untouched, even through another save or a late timer.
fire("BARBER_SHOP_OPEN")
categories = valid
flush()
assert(#logs == 2 and logs[2]:find("captured"))
look = hero.appearance
changed, horns.currentChoiceIndex = true, 1
fire("BARBER_SHOP_COST_UPDATE")
fire("BARBER_SHOP_FORCE_CUSTOMIZATIONS_UPDATE")
assert(hero.appearance == look and look.choices[27] == 98 and #logs == 2)
fire("BARBER_SHOP_CLOSE")
fire("BARBER_SHOP_RESULT", true)
assert(hero.appearance == look)
fire("BARBER_SHOP_OPEN")
fire("BARBER_SHOP_COST_UPDATE")
fire("BARBER_SHOP_RESULT", false)
fire("BARBER_SHOP_CLOSE")
flush()
assert(hero.appearance == look)

-- Confirmed edits can arrive after the appearance API is cleared. A pair of
-- success events should commit and announce the selection only once.
fire("BARBER_SHOP_OPEN")
fire("BARBER_SHOP_COST_UPDATE")
categories = nil
fire("BARBER_SHOP_RESULT", true)
fire("BARBER_SHOP_APPEARANCE_APPLIED")
flush()
assert(hero.appearance.choices[27] == 123 and #logs == 3)
categories, horns.currentChoiceIndex, barberBody = valid, 2, 1
fire("BARBER_SHOP_OPEN")
fire("BARBER_SHOP_FORCE_CUSTOMIZATIONS_UPDATE")
fire("BARBER_SHOP_APPEARANCE_APPLIED")
fire("BARBER_SHOP_RESULT", true)
flush()
look = hero.appearance
assert(look.body == 1 and look.choices[27] == 98 and #logs == 4)

-- Partial reads, alternate forms, unsupported IDs and secrets never replace
-- a previous complete look. A stale player's events must also be ignored.
changed, sex, horns.currentChoiceIndex = false, 1, 1
local function reject()
    fire("BARBER_SHOP_OPEN")
    flush()
    fire("BARBER_SHOP_CLOSE")
    assert(hero.appearance == look and #logs == 4)
end
race = "Orc"
reject()
race, altered = "Tauren", true
reject()
altered, model = false, 75
reject()
model, form = nil, 1
reject()
form, changed = 0, secret
reject()
changed, valid[1].spellShapeshiftFormID = false, secret
reject()
valid[1].spellShapeshiftFormID, face.currentChoiceIndex = nil, secret
reject()
face.currentChoiceIndex = 3
reject()
face.currentChoiceIndex, face.id = 2, 1000000
reject()
face.id, face.choices[2].id = 71, 100000000
reject()
face.choices[2].id = 1085
categories = {{options = {horns}}}
reject()
categories = {{options = {face, horns, horns}}}
reject()
categories = {{options = {face, horns}}}
for i = 101, 131 do table.insert(categories[1].options, option(i, i + 1)) end
reject()
categories, inCombat = valid, true
reject()
inCombat, guid = false, "Different-player"
reject()
guid, categories = "Player-Five", nil
fire("BARBER_SHOP_OPEN")
categories = valid
fire("PLAYER_LOGOUT")
flush()
assert(hero.appearance == look and #logs == 4)

-- A new chair can also report an already settled change with no pending
-- update. An old timer or another login must not clobber that selection.
categories = nil
login()
fire("BARBER_SHOP_OPEN")
categories = valid
fire("BARBER_SHOP_APPEARANCE_APPLIED")
flush()
assert(hero.appearance.choices[27] == 123 and #logs == 5)
categories, sex = nil, nil
C_PlayerInfo = {GetPlayerCharacterData = function() return {sex = 0} end}
login()
assert(hero.appearance.body == 0 and not next(hero.appearance.choices))
SlashCmdList.SUNDERCORELOOK()
assert(logs[6]:find("Body type saved") and logs[6]:find("barber chair"))
SlashCmdList.SUNDERCORE("look")
assert(logs[7] == logs[6])
function UnitSex() return secret end
C_PlayerInfo.GetPlayerCharacterData = function() return {sex = secret} end
login()
assert(hero.appearance.body == 0)
print = output

-- Dungeon visits persist in their original journal entry. Only localized
-- self-loot lines qualify and details come from the game's item cache.
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
INSTANCE_RESET_SUCCESS = "%s has been reset."
local instanceName, instanceKind, instanceMap = "Shadowfang Keep", "party", 33
function GetInstanceInfo() return instanceName, instanceKind, 1, "", 5, 0, false, instanceMap end
local size, xp, cap = 3, 940, 1000
function GetNumGroupMembers() return size end
function UnitXP() return xp end
function UnitXPMax() return cap end
function UnitName() return "Dungeoneer" end
C_QuestLog = {GetTitleForQuestID = function(id)
    if id == 35 then return "The lost relic" end
    return secret
end}
local previousInfo, available = C_Item.GetItemInfo, false
C_Item.GetItemInfo = function(id)
    if type(id) ~= "number" or id < 100 then return previousInfo(id) end
    if id == 100 then return "Linen", nil, 1 end
    if id == 101 then return "Quest gem", nil, 1, nil, nil, nil, nil, nil, nil, nil, nil, 12 end
    if id == 102 then return "Silver Ring", nil, 3 end
    if id == 103 and available then return "Greens", nil, 2 end
    if id == 104 and available then return "Trash", nil, 0 end
end
local function drop(id, quantity)
    local link = "|cff00ff00|Hitem:" .. id .. ":0:0|h[Do not save this text]|h|r"
    local text = quantity and string.format(LOOT_ITEM_SELF_MULTIPLE, link, quantity)
        or string.format(LOOT_ITEM_SELF, link)
    fire("CHAT_MSG_LOOT", text, "Other players must stay private")
end
level, guid, now, inside = 24, "Player-Test", 1000, true
login()
local dungeoneer = roster.Dungeoneer
local visits = dungeoneer.journal
local report = visits[1]
local run = report.run
assert(#visits == 1 and report.kind == "zone" and report.instanceID == 33 and report.level == 24)
assert(report.at == 1000 and run.entered == 1000 and report.xp == 0 and report.seconds == 0)
assert(run.groupSize == size and run.deaths == 0 and not run.left)
size = 5
fire("GROUP_ROSTER_UPDATE")
size = secret
fire("GROUP_ROSTER_UPDATE")
assert(run.groupSize == 5)
now, inCombat = 1003, true
fire("ENCOUNTER_START", 1, "Rethilgore", 1, 5)
now = 1010
fire("PLAYER_DEAD")
fire("PLAYER_DEAD")
fire("ENCOUNTER_END", 1, "Rethilgore", 1, 5, 0)
fire("PLAYER_ALIVE")
assert(#run.bosses == 1 and run.bosses[1].seconds == 7 and run.bosses[1].won == false)
assert(run.deaths == 1)
now = 1011
fire("ENCOUNTER_START", 1, "Rethilgore", 1, 5)
now = 1030
fire("ENCOUNTER_END", 1, "Rethilgore", 1, 5, 1)
fire("ENCOUNTER_END", 2, secret, 1, 5, true)
fire("ENCOUNTER_END", 2, "Hidden", 1, 5, secret)
fire("ENCOUNTER_END", 2, "|Hplayer:unexpected|h", 1, 5, true)
assert(#run.bosses == 2 and run.bosses[2].won and run.bosses[2].at == 1030)
assert(run.bosses[2].seconds == 19 and run.bosses[2].name == "Rethilgore")
xp = 975
fire("PLAYER_XP_UPDATE", "player")
assert(report.xp == 35)
inCombat = false
fire("PLAYER_REGEN_ENABLED")
flush()
fire("QUEST_TURNED_IN", 35)
fire("QUEST_TURNED_IN", secret)
fire("QUEST_TURNED_IN", 36)
assert(#run.quests == 2 and run.quests[1].name == "The lost relic" and run.quests[2].id == 36)
assert(not run.quests[2].name and run.quests[2].at == 1030)
fire("CHAT_MSG_LOOT", secret)
fire("CHAT_MSG_LOOT", "Someone else receives loot: |Hitem:102:|h[Ring]|h.")
drop(100)
drop(101)
drop(102, 4)
drop(103)
drop(104)
assert(#run.loot == 4 and run.loot[1].itemID == 101 and run.loot[1].quantity == 1)
assert(run.loot[2].name == "Silver Ring" and run.loot[2].quality == 3 and run.loot[2].quantity == 4)
assert(run.loot[3].itemID == 103 and not run.loot[3].name and run.loot[3].at == now)
assert(not run.loot[3].link and not run.loot[3].sender and not run.loot[3].message)
available = true
fire("GET_ITEM_INFO_RECEIVED", 103, true)
fire("GET_ITEM_INFO_RECEIVED", 104, true)
assert(#run.loot == 3 and run.loot[3].name == "Greens")

-- Level events can precede or follow the XP rollover.
xp = 10
fire("PLAYER_XP_UPDATE", "player")
fire("PLAYER_LEVEL_UP", 25)
level, cap = 25, 1200
fire("UNIT_LEVEL", "player")
flush()
assert(report.xp == 70 and #visits == 2 and visits[2].kind == "level")
now = 1040
fire("ZONE_CHANGED_INDOORS")
fire("PLAYER_LOGOUT")
flush()
assert(report.seconds == 40 and not run.left)
now, size = 1044, 2
login()
assert(#visits == 2 and visits[1] == report and report.xp == 70 and report.seconds == 40)
assert(run.groupSize == 5 and run.deaths == 1 and not run.left and dungeoneer.runSeq == report.seq)
now, xp = 1049, 40
fire("PLAYER_XP_UPDATE", "player")
fire("PLAYER_LEAVING_WORLD")
inside, map, real, now = false, 1412, "Mulgore", 1050
fire("PLAYER_ENTERING_WORLD")
flush()
assert(report.seconds == 45 and run.left == 1049 and report.xp == 100)
assert(#visits == 3 and visits[3].zone == "Mulgore")
fire("PLAYER_DEAD")
drop(102)
fire("QUEST_TURNED_IN", 35)
fire("ENCOUNTER_END", 2, "Outdoor boss", 1, 5, 1)
assert(run.deaths == 1 and #run.loot == 3 and #run.quests == 2 and #run.bosses == 2)
fire("CHAT_MSG_SYSTEM", "A different instance has been reset.")
now, xp, inside = 1100, 150, true
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(not run.left and #visits == 3 and report.xp == 100)
fire("ENCOUNTER_END", 2, "Baron Silverlaine", 1, 5, true)
assert(#run.bosses == 3 and not run.bosses[3].seconds)
now, xp = 1120, 181
fire("PLAYER_XP_UPDATE", "player")
-- Reading an ongoing return must leave the live counter and report intact.
do
    local messages = {}
    print = function(text) messages[#messages + 1] = text end
    SlashCmdList.SUNDERCORE("find run Shadowfang")
    print = output
    assert(#messages == 1 and messages[1]:find("In progress · 1m 05s inside"))
    assert(report.seconds == 45 and not run.left)
end
inside = false
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(run.left == 1120 and report.seconds == 65 and report.xp == 131)
do
    local messages = {}
    print = function(text) messages[#messages + 1] = text end
    SlashCmdList.SUNDERCORE("find run SHADOWFANG KEEP")
    print = output
    assert(#messages == 1 and messages[1]:find("2m 00s elapsed · 1m 05s inside · Baron Silverlaine defeated · Peak group 5"))
end
fire("CHAT_MSG_SYSTEM", "Shadowfang Keep has been reset.")
now, inside = 1130, true
fire("ZONE_CHANGED_NEW_AREA")
flush()
local secondReport = visits[#visits]
assert(secondReport.run.entered == now and secondReport.seq ~= report.seq and secondReport.xp == 0)
assert(secondReport.run.deaths == 0 and #secondReport.run.bosses == 0)
-- At capacity, a known item displaces a cache miss.
for i = 1, 70 do drop(200+i) end
drop(102)
assert(#secondReport.run.loot == 64 and secondReport.run.loot[64].name == "Silver Ring")
now = 1140
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_LOGOUT")
flush()
now = 4800
login()
assert(secondReport.run.left == 1140 and secondReport.seconds == 10)
assert(visits[#visits].run.entered == 4800)
instanceName, instanceKind, instanceMap = "Raid", "raid", 409
now = 4810
fire("ZONE_CHANGED_NEW_AREA")
flush()
local raid = visits[#visits]
assert(raid.run.entered == now and visits[#visits-1].run.left == now)
-- The opposite ordering: the new level and cap arrive before UnitXP rolls over.
fire("PLAYER_LEVEL_UP", 26)
level, cap = 26, 1400
fire("UNIT_LEVEL", "player")
assert(raid.xp == 1200 - 181)
xp = 17
fire("PLAYER_XP_UPDATE", "player")
flush()
assert(raid.xp == 1200 - 181 + 17)
instanceName, instanceKind, instanceMap = "Battleground", "pvp", 489
now = 4855
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(raid.run.left == now and raid.seconds == 45)
assert(visits[#visits].instanceID == 489 and not visits[#visits].run)

-- A localized count-first template must still identify only our own item.
LOOT_ITEM_SELF_MULTIPLE = "Reçu : %2$d objets (%1$s)."
instanceName, instanceKind, instanceMap, now = "Dungeon", "party", 389, 5000
login()
fire("CHAT_MSG_LOOT", "Reçu : 7 objets (|Hitem:102:|h[private]|h).")
local localized = visits[#visits].run
assert(#localized.loot == 1 and localized.loot[1].quantity == 7)
assert(localized.loot[1].name == "Silver Ring")
for i = 1, 66 do
    fire("QUEST_TURNED_IN", 1000 + i)
    fire("ENCOUNTER_END", i, "Another boss", 1, 5, false)
end
assert(#localized.quests == 64 and #localized.bosses == 64)
now = 5010
fire("PLAYER_LOGOUT")
inside, now = false, 5140
login()
assert(localized.left == 5010)

-- A temporarily unavailable instance ID must not create a second arrival.
now, inside, instanceMap, size = 9300, true, nil, 0
local before = #visits
fire("ZONE_CHANGED_NEW_AREA")
table.remove(timers, 1)()
assert(#timers == 1 and #visits == before)
instanceMap = 389
flush()
assert(#visits == before + 1 and visits[#visits].run.groupSize == 1)

-- Polestar can confirm another group's copy several events after returning.
-- Keep each report's own XP, party size and milestones, even before that signal.
local original = visits[#visits]
PolestarCharDB = { instanceRuns = {{id = 389, entered = now}} }
now, xp, size = 9310, 42, 5
fire("PLAYER_XP_UPDATE", "player")
fire("GROUP_ROSTER_UPDATE")
fire("QUEST_TURNED_IN", 51)
inside = false
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(original.run.left == 9310 and original.xp == 25 and original.seconds == 10)
inside, now, size = true, 9320, 2
fire("ZONE_CHANGED_NEW_AREA")
flush()
now, xp = 9322, 62
fire("PLAYER_XP_UPDATE", "player")
fire("PLAYER_DEAD")
fire("QUEST_TURNED_IN", 52)
drop(102)
fire("PLAYER_LEVEL_UP", 27)
level, cap, xp = 27, 1600, 2
fire("UNIT_LEVEL", "player")
flush()
PolestarCharDB.instanceRuns[1].left = 9310
PolestarCharDB.instanceRuns[2] = {id = 389, entered = 9320}
fire("ENCOUNTER_END", 99, "Another boss", 1, 2, 1)
now, inside = 9340, false
fire("ZONE_CHANGED_NEW_AREA")
flush()
local other, milestone = visits[#visits - 2], visits[#visits - 1]
assert(milestone.kind == "level" and milestone.level == 27 and other.level == 26)
assert(milestone.seq == other.seq + 1 and visits[#visits].kind == "zone")
assert(original.run.left == 9310 and original.xp == 25 and original.seconds == 10)
assert(original.run.groupSize == 5 and original.run.deaths == 0 and #original.run.loot == 0)
assert(#original.run.quests == 1 and original.run.quests[1].id == 51 and #original.run.bosses == 0)
assert(other.at == 9320 and other.run.entered == 9320 and other.run.left == 9340)
assert(other.zone == "Dungeon" and other.instanceID == 389 and not other.mapID)
assert(other.xp == 1360 and other.seconds == 20 and other.run.groupSize == 2 and other.run.deaths == 1)
assert(other.run.quests[1].id == 52 and other.run.loot[1].itemID == 102 and other.run.bosses[1].won)
assert(dungeoneer.runSeq == other.seq)

-- An ordinary corpse run and /reload reuse the original record and merge once.
local count = #visits
now, inside, size = 9350, true, 3
fire("ZONE_CHANGED_NEW_AREA")
flush()
now, xp = 9360, 22
fire("PLAYER_XP_UPDATE", "player")
drop(102)
fire("QUEST_TURNED_IN", 53)
fire("PLAYER_LOGOUT")
assert(other.xp == 1380 and other.seconds == 30 and other.run.groupSize == 3 and not other.run.left)
assert(#other.run.loot == 2 and #other.run.quests == 2 and other.run.quests[2].id == 53)
now = 9362
login()
now = 9365
fire("PLAYER_LOGOUT")
assert(#visits == count and other.seconds == 33 and other.xp == 1380 and #other.run.loot == 2)

-- Legacy must work independently of the game's optional Legacy window and
-- preserve account credit separately from what each character has done.
assert(not dungeoneer.legacy)
Constants = { LegacyConsts = {
    LEGACY_TREE_PROFESSIONS_ID = 101, LEGACY_TREE_ADVENTURE_ID = 102, LEGACY_TREE_PROGRESSION_ID = 103,
    LEGACY_POINTS_TRAIT_CURRENCY_ID = 44, LEGACY_REWARD_TRACK_FACTION_ID = 22,
} }
local earned, unspent, ranks, staged, secretNode = 65, 3, { 1, 2, 0 }, false, false
local committed, seasonCap = nil, 16
local scans, credited, progress, partial = 0, false, 4, false
local hardcore = false
C_GameRules = { IsHardcoreActive = function() return hardcore end }
C_MajorFactions = { GetCurrentRenownLevel = function(id) assert(id == 22); return earned end }
C_Traits = {
    GetConfigIDByTreeID = function(tree) return tree + 100 end,
    ConfigHasStagedChanges = function(config) return staged and config == 202 end,
    GetTreeCurrencyInfo = function(config, tree, excludeStaged)
        assert(config == 201 and tree == 101 and excludeStaged == true)
        return { { traitCurrencyID = 99, quantity = 900 },
            { traitCurrencyID = 44, quantity = unspent, maxQuantity = seasonCap, spent = committed } }
    end,
    GetTreeNodes = function(tree) return { tree + 200, tree + 500 } end,
    GetNodeInfo = function(config, id)
        if id > 600 then return { isVisible = false } end
        assert(config == id - 100)
        return { ranksPurchased = secretNode and secret or ranks[id - 300], maxRanks = 3,
            entryIDs = { id }, activeEntry = id == 302 and { entryID = 377 } or nil }
    end,
    GetEntryInfo = function(_, id) return { definitionID = id + 100 } end,
    GetDefinitionInfo = function(id)
        if id == 401 then return { overrideName = "Harvest" } end
        return { spellID = id + 100 }
    end,
    GetTraitCurrencyForAchievement = function(currency, id)
        assert(currency == 44)
        if id == 704 then return 0 end
        return 2
    end,
}
C_Spell = { GetSpellName = function(id) return "Spell " .. id end }
function GetCategoryList() scans = scans + 1; return partial and { 1 } or { 1, 2 } end
function GetCategoryInfo(id) return "Group " .. id end
function GetCategoryNumAchievements() return 2, 1, 1 end
function GetAchievementInfo(cat, i)
    local id = 698 + 2 * cat + i
    local mine = id == 703 or (id == 702 and credited)
    return id, "Challenge " .. id, 99, mine or id == 701, nil, nil, nil, "Find it", 0, nil, nil, nil, mine
end
function GetAchievementNumCriteria(id) return id == 702 and 1 or 0 end
function GetAchievementCriteriaInfo() return "Explore", 1, false, progress, 10, nil, 1 end
function UnitName() return "Planner" end
now, inside, guid = 10000, false, "Player-Legacy"
login()
local legacy = assert(roster.Planner.legacy)
assert(scans == 1 and legacy.version == 1 and legacy.mode == "normal" and legacy.at == now)
assert(legacy.earned == 65 and legacy.cap == 16 and legacy.spent == 3 and legacy.unspent == 3)
assert(legacy.perks[301].name == "Harvest" and legacy.perks[301].tree == 101)
assert(legacy.perks[302].name == "Spell 577" and legacy.perks[302].spellID == 577)
assert(legacy.perks[303].rank == 0 and legacy.perks[303].max == 3 and not legacy.perks[601])
local challenges = legacy.challenges
assert(challenges[701].done and challenges[701].mine == false and challenges[701].points == 2)
assert(challenges[703].mine and not challenges[703].steps and not challenges[704])
assert(not challenges[702].done and challenges[702].category == "Group 1" and challenges[702].description == "Find it")
local step = challenges[702].steps[1]
assert(step.text == "Explore" and not step.done and step.have == 4 and step.need == 10)
do
    local message
    print = function(text) message = text end
    SlashCmdList.SUNDERCORE("legacy")
    assert(message:find("65 earned on account") and message:find("3 spent") and message:find("3 unspent"))
    assert(message:find("Account challenges left 1") and scans == 1 and #timers == 0)
    print = output
end

-- Staged edits, restricted data and partial responses must not erase good
-- sections. Independently available sections can advance.
now, staged, unspent, ranks[3] = 10010, true, 2, 1
fire("TRAIT_TREE_CURRENCY_INFO_UPDATED")
fire("TRAIT_CONFIG_UPDATED")
assert(#timers == 1)
flush()
assert(legacy.spent == 3 and legacy.buildAt == 10000 and scans == 1)
now, staged, secretNode, progress, earned = 10020, false, true, 7, secret
fire("ACHIEVEMENT_EARNED")
flush()
assert(legacy.spent == 3 and legacy.earned == 65 and legacy.earnedAt == 10010)
assert(legacy.challengesAt == 10020 and legacy.challenges[702].steps[1].have == 7)
now, partial, secretNode, earned = 10030, true, false, 0
fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
flush()
assert(legacy.challengesAt == 10020 and legacy.challenges[703].done)
assert(legacy.buildAt == 10030 and legacy.spent == 4 and legacy.unspent == 2 and legacy.earned == 65)
now, partial, progress, hardcore = 10040, false, secret, secret
fire("ACHIEVEMENT_EARNED")
flush()
assert(legacy.at == 10030 and scans == 3)
hardcore = false
fire("ACHIEVEMENT_EARNED")
flush()
assert(legacy.challengesAt == 10020 and legacy.challenges[702].steps[1].have == 7)

-- No per-kill or per-stat achievement scans. Save pending criteria at
-- /reload, including when PLAYER_LEAVING_WORLD precedes PLAYER_LOGOUT.
now, progress = 10050, 8
for i = 1, 50 do fire("CRITERIA_UPDATE") end
assert(#timers == 0 and scans == 4)
fire("UNIT_STATS", "player")
flush()
assert(scans == 4)
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_LOGOUT")
assert(scans == 5 and legacy.challenges[702].steps[1].have == 8)
now, credited, inCombat, earned = 10060, true, true, 66
login()
assert(scans == 5)
inCombat = false
fire("PLAYER_REGEN_ENABLED")
flush()
assert(scans == 6 and legacy.challenges[702].mine and legacy.challenges[702].done and legacy.earned == 66)
now, unspent, ranks = 10070, 6, { 0, 0, 0 }
fire("TRAIT_CONFIG_UPDATED")
fire("PLAYER_LOGOUT")
flush()
assert(legacy.spent == 0 and legacy.unspent == 6 and legacy.buildAt == 10070)

-- A separate hardcore alt can have its own allocation and point total.
function UnitName() return "Hardcore" end
C_GameRules = { IsGameRuleActive = function(id) return id == 9 end }
Enum = { GameRule = { HardcoreRuleset = 9 } }
guid, earned, unspent, ranks, credited = "Player-Hardcore", 1, 0, { 0, 0, 1 }, false
login()
local alt = assert(roster.Hardcore.legacy)
assert(alt.mode == "hardcore" and alt.spent == 1 and alt.unspent == 0 and alt.earned == 1)
assert(not alt.challenges[702].done and legacy.challenges[702].mine and legacy.earned == 66)
do
    local message
    print = function(text) message = text end
    SlashCmdList.SUNDERCORE("legacy")
    assert(message:find("1 earned on account") and message:find("1 spent") and message:find("0 unspent"))
    print = output
end
-- On login the tree can be available before achievements. Retry only the
-- unfinished section instead of repeatedly re-reading everything.
now, C_GameRules = 10075, nil
local readCategories, readConfig = GetCategoryList, C_Traits.GetConfigIDByTreeID
local attempts, configs = 0, 0
function GetCategoryList()
    attempts = attempts + 1
    if attempts > 1 then return readCategories() end
end
C_Traits.GetConfigIDByTreeID = function(id) configs = configs + 1; return readConfig(id) end
login()
assert(configs == 3 and attempts == 2 and alt.mode == "hardcore" and alt.challengesAt == 10075)
-- An unavailable name, omitted zero-rank node and optional seasonal cap
-- must not block a complete allocation. Use the shared committed total to
-- distinguish those cases from missing purchased ranks.
now, committed, seasonCap, earned = 10076, 2, nil, 2
local readNode = C_Traits.GetNodeInfo
C_Traits.GetTreeNodes = function(tree)
    if tree == 102 then return { 302, 307, 308 } end
    if tree == 103 then return { 303 } end
end
C_Traits.GetNodeInfo = function(config, id)
    if id == 307 then return { ranksPurchased = 0 } end
    if id == 308 then return { ranksPurchased = 1, maxRanks = 2 } end
    return readNode(config, id)
end
C_Spell.GetSpellName = function() return nil end
fire("TRAIT_CONFIG_UPDATED")
flush()
assert(alt.buildAt == now and alt.spent == 2 and not alt.cap)
assert(not alt.perks[301] and not alt.perks[307] and alt.perks[303].name == "Spell 503")
assert(alt.perks[308].name == "Perk 308" and alt.perks[308].rank == 1)
now, committed = 10077, 3
fire("TRAIT_CONFIG_UPDATED")
flush()
assert(alt.buildAt == 10076 and alt.spent == 2)
now = 10078
function GetCategoryNumAchievements() return 2, 0, 0 end
fire("RECEIVED_ACHIEVEMENT_LIST")
flush()
assert(alt.challengesAt == now and alt.buildAt == 10076)
now, C_Traits, C_MajorFactions = 10080, nil, nil
login()
assert(alt.at == 10078 and alt.buildAt == 10076 and roster.Hardcore.legacy == alt)

-- Main/off-hand exchanges should still update the armory in slot order.
-- A rogue can generate several misleading unequip events per macro press.
Constants = nil
function UnitClass() return "Rogue", "ROGUE" end
function UnitName() return "Swapper" end
local sword, dagger, upgrade = 2850, 5540, 9001
now, guid, items = 11000, "Player-Swapper", { [16] = sword, [17] = dagger }
login()
local rogue = roster.Swapper
local log = rogue.journal
local function equipped(player, slot)
    for _, item in ipairs(player.equipment) do
        if item.slot == slot then return item.itemID end
    end
end
local function swap(main, off)
    items[16], items[17] = main, off
    fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    fire("PLAYER_EQUIPMENT_CHANGED", 17, false)
end
assert(#log == 1 and rogue.journalSeq == 1)
for i = 1, 20 do
    now = now + 1
    swap(dagger, sword)
    flush()
    assert(equipped(rogue,16) == dagger and equipped(rogue,17) == sword)
    now = now + 1
    swap(sword, dagger)
    flush()
    assert(equipped(rogue,16) == sword and equipped(rogue,17) == dagger)
end
assert(rogue.gearSeen == now and #log == 1 and rogue.journalSeq == 1)

-- Replay the noisy pull: A/B -> empty/A -> empty/empty, then brief
-- off-hand equips during combat and the original pair after the pull.
for _, pull in ipairs({
    { duration = 50, {45, dagger} },
    { duration = 108, {17, sword}, {76, dagger} },
    { duration = 34, {14, sword} },
}) do
    now = now + 10
    local start = now
    swap(nil, sword)
    items[17] = nil
    fire("PLAYER_EQUIPMENT_CHANGED", 17, false)
    flush()
    assert(#log == 1 and not equipped(rogue,16) and not equipped(rogue,17))
    inCombat = true
    for _, transient in ipairs(pull) do
        now, items[17] = start + transient[1], transient[2]
        fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
        items[17] = nil
        fire("PLAYER_EQUIPMENT_CHANGED", 17, false)
        flush()
        assert(#log == 1)
    end
    now, inCombat, items[16], items[17] = start + pull.duration, false, sword, dagger
    fire("PLAYER_REGEN_ENABLED")
    flush()
    assert(equipped(rogue,16) == sword and equipped(rogue,17) == dagger and #log == 1)
end

-- A blank hand followed by the real pair still updates the armory.
now = now + 1
swap(nil, sword)
flush()
now, items[16] = now + 2, dagger
fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
flush()
assert(#log == 1 and equipped(rogue,16) == dagger and rogue.gearSeen == now)

-- Swapping one weapon across and buying a different one is one new item.
swap(sword, upgrade)
flush()
assert(#log == 2 and log[2].slot == 17)
assert(log[2].item.itemID == upgrade and equipped(rogue,16) == sword)
-- Equipping a second copy and removing either item are not new equips.
items[17] = sword
fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
flush()
assert(#log == 2 and equipped(rogue,16) == sword and equipped(rogue,17) == sword)
items[16] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
flush()
assert(#log == 2 and not equipped(rogue,16) and equipped(rogue,17) == sword)
swap(sword, nil)
flush()
assert(#log == 2 and equipped(rogue,16) == sword and not equipped(rogue,17))

-- Armor remains immediate. An actual weapon change followed by /reload
-- before the coalescing timer should still be recorded exactly once.
now, items[4] = now + 1, 1
fire("PLAYER_EQUIPMENT_CHANGED", 4, true)
assert(#log == 3 and log[3].slot == 4 and log[3].item.itemID == 1)
items[17] = 9002
fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_LOGOUT")
flush()
assert(#log == 4 and log[4].slot == 17 and log[4].item.itemID == 9002)
login()
assert(#log == 4 and rogue.journalSeq == 4)
-- A missing item with an equip hint is not evidence of removal on logout.
now, items[17] = now + 1, nil
fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
fire("PLAYER_LOGOUT")
flush()
assert(#log == 4 and equipped(rogue,17) == 9002)

-- Re-login establishes a fresh baseline for a different rogue.
function UnitName() return "OtherRogue" end
guid, items = "Player-Other", { [16] = upgrade }
login()
assert(#roster.OtherRogue.journal == 1 and #log == 4)
items[16] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
fire("PLAYER_LOGOUT")
flush()
assert(#roster.OtherRogue.journal == 1 and not equipped(roster.OtherRogue,16))
-- A real weapon change made in combat survives the deferred read.
login()
inCombat, items[16] = true, sword
fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
flush()
assert(#roster.OtherRogue.journal == 1)
now, inCombat = now + 2, false
fire("PLAYER_REGEN_ENABLED")
flush()
assert(#roster.OtherRogue.journal == 2 and roster.OtherRogue.journal[2].item.itemID == sword)

-- All classes share this rule. Offhands and ranged items count too.
function UnitClass() return "Warrior", "WARRIOR" end
function UnitName() return "Warrior" end
guid, items = "Player-Warrior", { [16] = sword, [17] = dagger }
login()
items[16], items[17] = dagger, sword
fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
assert(#roster.Warrior.journal == 1)
flush()
assert(equipped(roster.Warrior,16) == dagger and equipped(roster.Warrior,17) == sword)

local function equip(slot, id, delay)
    now, items[slot] = now + (delay or 1), id
    fire("PLAYER_EQUIPMENT_CHANGED", slot, id ~= nil)
    flush()
end
function GetInventoryItemID(_, slot) return items[slot] end
function GetInventoryItemLink() end
equip(17, 9005)
equip(17, nil)
equip(17, 9005)
equip(18, 9006)
equip(18, nil)
equip(18, 9006)
assert(#roster.Warrior.journal == 3 and roster.Warrior.journal[2].slot == 17)
assert(roster.Warrior.journal[3].item.itemID == 9006 and equipped(roster.Warrior,18) == 9006)

-- Replay the warlock's five staff -> blank -> pole -> blank -> staff cycles.
function UnitClass() return "Warlock", "WARLOCK" end
function UnitName() return "Angler" end
guid, items = "Player-Angler", { [16] = 15106 }
login()
local angler = roster.Angler
-- Upgrade while the fishing pole is out. Only the pre-upgrade equipment
-- snapshot knows about the staff. Restoring it must not be a first equip.
angler.knownGearIDs = nil
items[16] = 6256
login()
assert(angler.knownGearIDs[15106] and equipped(angler,16) == 6256)
equip(16, 15106)
assert(#angler.journal == 1)
for i, gaps in ipairs({ {8,789,16}, {24,107,30}, {26,100,2}, {7,113,39}, {23,321,1} }) do
    equip(16, nil)
    equip(16, 6256, gaps[1])
    assert(equipped(angler,16) == 6256)
    if i == 3 then
        fire("PLAYER_LOGOUT")
        login()
    end
    equip(16, nil, gaps[2])
    equip(16, 15106, gaps[3])
    assert(#angler.journal == 1 and equipped(angler,16) == 15106)
end
for _, id in ipairs({6365, 6366, 6367, 12225, 19022, 19970, 285094}) do equip(16, id) end
assert(#angler.journal == 1)

-- Discover an unfamiliar pole by instant metadata. A combat polearm with
-- "Fishing Pole" in its name is still a real new weapon.
C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, nil, nil, 2, id == 9007 and 20 or 6
end
C_Item.GetItemInfo = function(id)
    if id == 276203 then return "Primitive Fishing Pole", nil, 2, 20 end
    return "Equipment", nil, 1, 20
end
equip(16, 9007)
assert(#angler.journal == 1 and equipped(angler,16) == 9007)
equip(16, 276203)
assert(#angler.journal == 2 and angler.journal[2].item.itemID == 276203 and not angler.journal[2].previous)

-- Upgrade a save with previously equipped IDs in both old journal columns.
angler.knownGearIDs = nil
angler.knownWeaponIDs = {[9010] = true}
angler.journal[2].previous = { itemID = 9008 }
angler.equipment = {}
items[16] = 15106
login()
equip(16, 9008)
equip(16, 276203)
equip(16, 15106)
equip(16, 9010)
assert(#angler.journal == 2 and angler.knownGearIDs[9008] and angler.knownGearIDs[276203])
assert(angler.knownGearIDs[9010] and not angler.knownWeaponIDs)
-- The first row can rotate away. The character's learned IDs persist.
table.remove(angler.journal, 2)
login()
equip(16, 9008)
assert(#angler.journal == 1 and equipped(angler,16) == 9008)
-- New lifetime, same name, separate weapon history.
guid, items = "Player-Angler-Replaced", { [16] = 15106 }
login()
assert(roster.Angler ~= angler and not roster.Angler.knownGearIDs[9008])
equip(16, 9008)
assert(#roster.Angler.journal == 2 and roster.Angler.journal[2].item.itemID == 9008)

-- Migrate an older armor history without rewriting it. The equipped
-- baseline, replaced and removed armor all count as previously worn.
function UnitName() return "Outfitter" end
guid, items = "Player-Outfitter", { [5] = 101, [11] = 111, [12] = 112, [14] = 114 }
login()
local outfitter = roster.Outfitter
local history = outfitter.journal
assert(#history == 1 and outfitter.knownGearIDs[101] and outfitter.knownGearIDs[112])
outfitter.knownGearIDs = nil
outfitter.knownWeaponIDs = { [9200] = true }
history[2] = { kind = "gear", slot = 5, previous = { itemID = 102 }, item = { itemID = 101 }, at = now, seq = 2 }
history[3] = { kind = "gear", slot = 19, previous = { itemID = 119 }, at = now, seq = 3 }
for i = 2, 3 do
    history[i].level, history[i].zone, history[i].mapID = outfitter.level, outfitter.zone, outfitter.mapID
end
login()
assert(#history == 3 and history[3].previous.itemID == 119 and outfitter.journalSeq == 3)
equip(5, 102)
equip(5, nil)
equip(5, 101)
equip(19, 119)
equip(16, 9200)
assert(#history == 3 and equipped(outfitter, 5) == 101 and equipped(outfitter, 19) == 119)
assert(outfitter.knownGearIDs[9200] and not outfitter.knownWeaponIDs)

-- The armory follows both rings even when remove hints arrive after the swap.
items[11], items[12] = items[12], items[11]
fire("PLAYER_EQUIPMENT_CHANGED", 11, false)
fire("PLAYER_EQUIPMENT_CHANGED", 12, false)
flush()
assert(equipped(outfitter, 11) == 112 and equipped(outfitter, 12) == 111 and #history == 3)
equip(12, 120)
assert(#history == 4 and history[4].item.itemID == 120 and history[4].previous.itemID == 111)
equip(11, 120)
equip(12, nil)
equip(12, 112)
assert(#history == 4 and equipped(outfitter, 11) == 120 and equipped(outfitter, 12) == 112)
equip(13, 121)
equip(14, 121)
assert(#history == 5 and history[5].slot == 13 and history[5].item.itemID == 121)
assert(equipped(outfitter, 13) == 121 and equipped(outfitter, 14) == 121)

-- A real new armor piece can arrive after an empty read. Preserve its old
-- slot through the miss, record it once, then remember it through /reload.
items[5] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 5, true)
flush()
assert(#history == 5 and equipped(outfitter, 5) == 101)
items[5] = 122
fire("UNIT_INVENTORY_CHANGED", "player")
flush()
assert(#history == 6 and history[6].item.itemID == 122 and history[6].previous.itemID == 101)
equip(5, 101)
fire("PLAYER_LOGOUT")
login()
equip(5, 122)
assert(#history == 6 and equipped(outfitter, 5) == 122 and outfitter.journalSeq == 6)
equip(4, 123)
equip(19, 124)
equip(4, nil)
equip(4, 123)
equip(19, 119)
assert(#history == 8 and history[7].slot == 4 and history[8].slot == 19)

-- Recreating the same character name starts with a fresh armor history.
guid, items = "Player-NewOutfitter", {}
login()
assert(roster.Outfitter ~= outfitter and not roster.Outfitter.knownGearIDs[122])
equip(5, 122)
assert(#roster.Outfitter.journal == 2 and roster.Outfitter.journal[2].item.itemID == 122)

-- The armory keeps applied appearances separate from actual equipment.
do
    function UnitName() return "Wardrobe" end
    guid, items, now = "Player-Wardrobe", { [1]=101, [5]=105, [11]=111, [15]=115, [16]=116 }, 14000
    login()
    local profile = roster.Wardrobe
    local function slot(id)
        for _, item in ipairs(profile.equipment) do if item.slot == id then return item end end
    end
    assert(not profile.transmogSeen and not slot(1).transmog)
    local entries = #profile.journal
    local locations, visuals = {}, {
        [1] = { baseSourceID=11, appliedSourceID=201, appliedVisualID=401, pendingSourceID=299, isHideVisual=true },
        [5] = { appliedSourceID=202, pendingSourceID=201 },
        [15] = { appliedSourceID=0, pendingSourceID=202, isHideVisual=true },
        [16] = { appliedSourceID=203 },
    }
    Enum.TransmogType, Enum.TransmogModification = { Appearance=0 }, { Main=0 }
    C_Transmog = {
        GetSlotVisualInfo = function(location)
            locations[location.slotID] = location
            if visuals[location.slotID] == false then error("unavailable") end
            return visuals[location.slotID]
        end,
        GetItemIDForSource = function(source) if source == 201 then return 301 end end,
    }
    C_TransmogCollection = {
        IsAppearanceHiddenVisual = function(source) return source == 202 end,
        GetSourceItemID = function(source) if source == 203 then return 303 end end,
        GetSourceIcon = function(source) if source == 201 or source == 204 then return source + 1000 end end,
    }
    local oldInfo, loaded = C_Item.GetItemInfo, false
    C_Item.GetItemInfo = function(id)
        if id == 301 then return "Fancy hat", nil, 0 end
        if id == 303 then
            if loaded then return "New weapon look", nil, 3 end
            return nil
        end
        return oldInfo(id)
    end
    C_Item.GetItemIconByID = function(id) return id + 2000 end
    fire("TRANSMOG_DISPLAYED_OUTFIT_CHANGED")
    flush()
    assert(locations[1].type == 0 and locations[1].modification == 0 and not locations[11])
    assert(profile.transmogSeen == now and profile.transmogSeen == profile.gearSeen and not profile.transmogPartial)
    local hat = slot(1).transmog
    assert(hat.sourceID == 201 and hat.itemID == 301 and hat.name == "Fancy hat" and not hat.hidden)
    assert(hat.quality == 0 and hat.icon == 1201 and slot(1).itemID == 101 and slot(1).name == "Equipment")
    assert(slot(5).transmog.hidden and not slot(5).transmog.itemID and not slot(5).transmog.sourceID)
    assert(not slot(15).transmog and not slot(11).transmog)
    assert(slot(16).transmog.itemID == 303 and slot(16).transmog.icon == 2303 and not slot(16).transmog.name)
    loaded = true
    fire("GET_ITEM_INFO_RECEIVED", 303, true)
    flush()
    assert(slot(16).transmog.name == "New weapon look")
    assert(#profile.journal == entries and not profile.knownGearIDs[301] and not profile.knownGearIDs[303])
    local message
    now = now + 1
    print = function(text) message = text end
    SlashCmdList.SUNDERCORELOOK()
    print = output
    assert(message:find("3 slots", 1, true))
    assert(profile.transmogSeen == now and profile.gearSeen == now)

    -- A wardrobe change can be followed by /reload before the timer runs.
    local original = visuals[1]
    now, visuals[1] = now + 1, { appliedSourceID=0 }
    fire("TRANSMOGRIFY_SUCCESS")
    assert(not slot(1).transmog and profile.transmogSeen == now and profile.gearSeen == now)
    fire("PLAYER_LEAVING_WORLD")
    flush()
    assert(not slot(1).transmog and profile.transmogSeen == now)
    visuals[1] = original
    login()

    -- Never replace a good outfit with a partial or unavailable logout read.
    local seen, transmog = profile.transmogSeen, C_Transmog
    now, C_Transmog = now + 1, nil
    fire("PLAYER_CAMPING")
    assert(profile.transmogSeen == seen and profile.gearSeen == seen and slot(5).transmog.hidden)
    C_Transmog, visuals[1] = transmog, false
    fire("PLAYER_LEAVING_WORLD")
    assert(profile.transmogSeen == seen and not profile.transmogPartial)
    assert(slot(1).transmog.itemID == 301 and slot(5).transmog.hidden)
    visuals[1] = original
    login()

    -- An incomplete ring read invalidates the whole snapshot, even though
    -- the ring itself has no visual. A new slot also changes the inventory.
    now, items[11] = now + 1, nil
    fire("PLAYER_EQUIPMENT_CHANGED", 11, true)
    assert(not profile.transmogSeen)
    fire("PLAYER_LOGOUT")
    flush()
    assert(not profile.transmogSeen and not slot(1).transmog)
    items[11] = 111
    login()
    seen = profile.transmogSeen
    now, items[12], visuals[1] = now + 1, 112, { appliedSourceID=0 }
    fire("PLAYER_LEAVING_WORLD")
    assert(profile.transmogSeen == seen and slot(1).transmog.itemID == 301)
    items[12], visuals[1] = nil, original
    login()

    -- Unknown, restricted and unavailable slots never inherit a previous look.
    visuals[1], visuals[5], visuals[16] = { appliedSourceID=204 }, { appliedSourceID=secret }, false
    fire("TRANSMOGRIFY_SUCCESS")
    flush()
    assert(profile.transmogPartial and profile.transmogSeen == profile.gearSeen)
    assert(slot(1).transmog.sourceID == 204 and slot(1).transmog.icon == 1204 and not slot(1).transmog.itemID)
    assert(not slot(5).transmog and not slot(16).transmog)
    C_TransmogCollection.IsAppearanceHiddenVisual = nil
    visuals[1], visuals[5] = { appliedSourceID=201, hasUndo=true, isHideVisual=true }, { appliedSourceID=202, isHideVisual=true }
    visuals[16] = { baseSourceID=203, appliedSourceID=203 }
    fire("TRANSMOGRIFY_CLOSE")
    flush()
    assert(not profile.transmogPartial and slot(1).transmog.itemID == 301)
    assert(slot(5).transmog.hidden and not slot(16).transmog and #profile.journal == entries)
    visuals[1] = { appliedSourceID=0 }
    equip(1, 107)
    local entry = profile.journal[#profile.journal]
    assert(#profile.journal == entries + 1 and entry.item.itemID == 107 and entry.previous.itemID == 101)
    assert(not entry.previous.transmog and not entry.item.transmog and not slot(1).transmog)
    items[5] = nil
    fire("PLAYER_EQUIPMENT_CHANGED", 5, true)
    flush()
    assert(slot(5).itemID == 105 and not slot(5).transmog and not profile.transmogSeen)
    items[5] = 105
    fire("UNIT_INVENTORY_CHANGED", "player")
    flush()
    assert(slot(5).transmog.hidden)

    -- A /reload can save before another timer tick. Keep the last confirmed
    -- snapshot when APIs disappear during teardown, then reread at login.
    visuals[1] = { appliedSourceID=201 }
    fire("PLAYER_LEAVING_WORLD")
    assert(slot(1).transmog.itemID == 301 and profile.transmogSeen == profile.gearSeen)
    C_Transmog = nil
    fire("PLAYER_LOGOUT")
    assert(slot(1).transmog.itemID == 301)
    login()
    assert(not slot(1).transmog and not slot(5).transmog and not profile.transmogSeen and not profile.transmogPartial)

    -- The delayed inventory timer need not run before camping. A new item
    -- must still be saved even on clients with no wardrobe API.
    now, items[16] = now + 1, 216
    fire("UNIT_INVENTORY_CHANGED", "player")
    fire("PLAYER_CAMPING")
    fire("PLAYER_LEAVING_WORLD")
    flush()
    assert(slot(16).itemID == 216 and profile.gearSeen == now and not profile.transmogSeen)
end

print("SunderCore addon tests passed")

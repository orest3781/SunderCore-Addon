-- WoW writes this account-wide table to SavedVariables on logout or /reload.
local frame = CreateFrame("Frame")
local current, active, pendingDrop, loginRetries
local staleMapID, pendingInstance, zoneRetries
local pendingItems = {}
local worn, slotChanges, gearReady, gearComplete
local JOURNAL_LIMIT = 500
local RUN_LIMIT, RESUME_SECONDS = 64, 3600
local report, insideSince, runXP, pull, dead, resumed
local atlas = {}
local legacySegment

-- Some Forever APIs can return restricted values, particularly in combat.
local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return plain(a), plain(b), plain(c), plain(d)
end

local function now()
    return GetServerTime and GetServerTime() or time()
end

local function fullName()
    local name, surname = read(UnitName, "player")
    if not name or name == "" or name == UNKNOWNOBJECT then return nil end
    if name:find(" ", 1, true) then return name end
    if not surname or surname == "" then
        local first, last = read(UnitNameUnmodified, "player")
        if first == name then surname = last end
    end
    if surname and surname ~= "" then return name .. " " .. surname end
    return name
end

local function positiveInteger(id)
    if type(id) == "number" and id > 0 and id < 2147483648 and id % 1 == 0 then return id end
end

local function knownText(name)
    if type(name) == "string" and name:find("%S") and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then
        return name
    end
end

local function weaponSlot(slot)
    return slot == 16 or slot == 17 or slot == 18
end

-- One set per character generation, shared by all equipment slots. Keep it
-- across reloads even after the original event leaves the rolling journal.
local function rememberGear(player, item)
    local id = item and positiveInteger(item.itemID)
    if not id or player.knownGearIDs[id] then return false end
    player.knownGearIDs[id] = true
    return true
end

-- Older saves only have array order. Number those rows once, then keep the
-- counter independent of the rolling window, even across UI reloads.
local function prepareJournal(player)
    player.journal = player.journal or {}
    if type(player.knownGearIDs) ~= "table" then player.knownGearIDs = {} end
    -- Version 1.5.2 remembered weapons separately. Some of those IDs may
    -- no longer appear in either the saved outfit or the last 500 events.
    if type(player.knownWeaponIDs) == "table" then
        for id, known in pairs(player.knownWeaponIDs) do
            if known and positiveInteger(id) then player.knownGearIDs[id] = true end
        end
    end
    player.knownWeaponIDs = nil
    for _, item in ipairs(player.equipment or {}) do rememberGear(player, item) end
    report, insideSince, runXP, pull, dead, resumed = nil, nil, nil, nil, nil, nil
    local seq = 0
    for _, entry in ipairs(player.journal) do
        if entry.kind == "gear" then
            rememberGear(player, entry.previous)
            rememberGear(player, entry.item)
        end
        seq = math.max(seq + 1, positiveInteger(entry.seq) or 0)
        entry.seq = seq
        if seq == player.runSeq and entry.kind == "zone" and entry.run then report = entry end
    end
    player.journalSeq = math.max(seq, positiveInteger(player.journalSeq) or 0)
end

local function record(player, kind, at)
    player.journalSeq = player.journalSeq + 1
    local entry = {
        kind = kind, at = at or now(), level = player.level, seq = player.journalSeq,
        zone = player.zone, mapID = player.mapID, instanceID = player.instanceID,
    }
    local journal = player.journal
    journal[#journal + 1] = entry
    if #journal > JOURNAL_LIMIT then
        -- A long run must still be present when it closes, even if the other
        -- 499 slots are full. A trimmed closed report cannot be resumed.
        local protected = resumed and resumed.previous or report
        local removed = table.remove(journal, insideSince and journal[1] == protected and 2 or 1)
        if removed == report then report, player.runSeq, player.runPausedAt = nil, nil, nil end
    end
    if kind == "level" then atlas.sample("level") end
    return entry
end

local function sameZone(a, b)
    if a.instanceID and b.instanceID then return a.instanceID == b.instanceID end
    if a.mapID and b.mapID then return a.mapID == b.mapID end
    return a.zone == b.zone
end

-- A map can be stale during a load. Commit the visit after the retry, or
-- immediately before a milestone or logout if it happens before the timer.
local function visit(player)
    if not player or not player.zone then return end
    local previous = player.journal[#player.journal]
    if not previous then
        record(player, "start")
        return
    end
    -- A corpse run may leave the last ordinary entry outside the dungeon.
    -- The original report already represents the visit when we step back in.
    if not insideSince and not sameZone(player, previous) then record(player, "zone") end
    if player.level > previous.level then record(player, "level") end
end

-- XP, unit and level-up notifications can arrive in either order. Commit the
-- increase at the first observation, before another zone can replace this one.
local function advanceLevel(player, level)
    if not player or not level or level <= player.level then return end
    visit(player)
    player.level, player.xp, player.xpMax = level, nil, nil
    visit(player)
end

-- Caves and buildings can have their own micro maps. Walk up to the zone
-- (Enum.UIMapType.Zone = 3). The journal only saves the zone.
local function zoneMap()
    local id = positiveInteger(read(C_Map and C_Map.GetBestMapForUnit, "player"))
    for _ = 1, 12 do
        if not id then break end
        local info = read(C_Map.GetMapInfo, id)
        if type(info) ~= "table" then break end
        local kind = plain(info.mapType)
        if kind == 3 then return knownText(plain(info.name)), id end
        if type(kind) ~= "number" or kind < 3 then break end
        local parent = positiveInteger(plain(info.parentMapID))
        if parent == id then break end
        id = parent
    end
end

local function instance()
    local name, kind, _, _, _, _, _, id = GetInstanceInfo()
    return name, id, kind
end

-- One journal entry per run. Persist its sequence number rather than a
-- duplicate table (WoW serializes references as separate copies). Clock
-- segments and XP baselines start afresh on every entry and UI reload.
local function trackXP(announced)
    if not insideSince then return end
    local level = positiveInteger(read(UnitLevel, "player"))
    local highest = math.max(announced or 0, level or 0)
    if runXP and highest > runXP.level then
        -- The level-up alone proves the previous bar was filled. UnitXP
        -- may still hold the old bar's value, even after UnitLevel changes.
        if runXP.cap then report.xp = math.min(2147483647, report.xp + runXP.cap - runXP.xp) end
        runXP = {level = highest, xp = 0, prior = runXP.xp}
    end
    local xp, cap = read(UnitXP, "player"), read(UnitXPMax, "player")
    if not level or not (xp == 0 or positiveInteger(xp)) or not (cap == 0 or positiveInteger(cap))
        or xp > cap then return end
    if runXP then
        if level < runXP.level or xp < runXP.xp or (xp > 0 and xp == runXP.prior) then return end
        report.xp = math.min(2147483647, report.xp + xp - runXP.xp)
    end
    report.xp = report.xp or 0
    runXP = {level = level, xp = xp, cap = cap}
end

local function groupSize()
    local size = read(GetNumGroupMembers)
    if size == 0 then size = 1 end -- Solo. An unreadable roster is unknown.
    if positiveInteger(size) and size <= 40 then report.run.groupSize = math.max(report.run.groupSize or 0, size) end
end

local function appendLoot(loot, item)
    if #loot >= RUN_LIMIT and item.quality then
        for i, older in ipairs(loot) do
            if not older.quality then table.remove(loot, i); break end
        end
    end
    if #loot < RUN_LIMIT then loot[#loot + 1] = item end
end

local function newRun(at)
    return {entered = at, deaths = 0, bosses = {}, quests = {}, loot = {}}
end

-- Optional Polestar integration. Only compare instance IDs and timestamps.
-- The same-map return may turn out to be another group's dungeon after
-- several events. Keep this segment separate until leaving or saving.
local function matchingVisit(entry, at, offset)
    local runs = type(PolestarCharDB) == "table" and PolestarCharDB.instanceRuns
    local last = type(runs) == "table" and runs[#runs - (offset or 0)]
    if type(last) == "table" and plain(last.id) == entry.instanceID and
        type(plain(last.entered)) == "number" and math.abs(last.entered - at) <= 5 then
        return last.entered
    end
end

local function finishReturn()
    local older, visit = resumed.previous, report
    local last = matchingVisit(visit, insideSince)
    if last and last > resumed.entered and matchingVisit(older, older.at, 1) == resumed.entered then
        older.run.left = resumed.left
        report = record(current, "zone", insideSince)
        -- The current map may already be the one outside the portal.
        report.zone, report.mapID, report.instanceID = visit.zone, nil, visit.instanceID
        report.level, report.seconds, report.xp, report.run = visit.level, 0, visit.xp, visit.run
        -- Keep the arrival before any level or gear events in this unsaved
        -- segment. Previously saved sequence numbers never change.
        local journal = current.journal
        for i = #journal, 2, -1 do
            local event = journal[i - 1]
            if event.seq <= resumed.after then break end
            journal[i - 1], journal[i] = report, event
            report.seq, event.seq = event.seq, report.seq
        end
        current.runSeq = report.seq
    else
        local run, part = older.run, visit.run
        if visit.xp then older.xp = math.min(2147483647, (older.xp or 0) + visit.xp) end
        if part.groupSize then run.groupSize = math.max(run.groupSize or 0, part.groupSize) end
        run.deaths = math.min(2147483647, run.deaths + part.deaths)
        for _, key in ipairs({"bosses", "quests"}) do
            local list = run[key]
            for i = 1, math.min(#part[key], RUN_LIMIT - #list) do list[#list + 1] = part[key][i] end
        end
        for _, item in ipairs(part.loot) do appendLoot(run.loot, item) end
        report = older
    end
    resumed = nil
end

local function pauseRun()
    if not insideSince then return end
    local at = now()
    if resumed then finishReturn() end
    report.seconds = math.min(2678400, report.seconds + math.max(0, at - insideSince))
    current.runPausedAt = at
    insideSince, runXP, pull, dead = nil, nil, nil, nil
end

local function settleRun(inDungeon)
    if insideSince and inDungeon and report.instanceID == current.instanceID then return end
    if insideSince then pauseRun() end
    if report and current.runPausedAt then
        report.run.left, current.runPausedAt = current.runPausedAt, nil
    end
    if not inDungeon then return end
    local at = now()
    if not report or report.instanceID ~= current.instanceID or not report.run.left
        or at < report.run.left or at - report.run.left > RESUME_SECONDS then
        report = record(current, "zone", at)
        report.seconds = 0
        report.run = newRun(at)
        current.runSeq = report.seq
    else
        local original = matchingVisit(report, report.at)
        if original then
            resumed = {previous = report, entered = original, left = report.run.left, after = current.journalSeq}
            report.run.left = nil
            report = {zone = current.zone, instanceID = current.instanceID, level = current.level, run = newRun(at)}
        end
    end
    report.run.left, insideSince = nil, at
    trackXP()
    groupSize()
end

local function reportName(value)
    if knownText(value) and #value <= 128 and not value:find("[|%c]") then return value end
end

-- Match only localized system lines for our own loot. Never persist chat,
-- player names or links from those lines. Look up items by numeric ID alone.
local function systemPattern(format)
    if type(format) ~= "string" then return end
    format = format:gsub("%%[12]%$", "%%")
    local pattern = format:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    pattern = pattern:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    local qty, item = format:find("%%d"), format:find("%%s")
    return "^" .. pattern .. "$", qty and item and qty < item
end
local singleLoot = systemPattern(LOOT_ITEM_SELF)
local multiLoot, quantityFirst = systemPattern(LOOT_ITEM_SELF_MULTIPLE)
local reset = systemPattern(INSTANCE_RESET_SUCCESS)

local function lootDetails(id)
    local name, _, quality, _, _, _, _, _, _, _, _, class =
        (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)
    return name, quality, class
end

local function keepLoot(item)
    local name, quality, class = read(lootDetails, item.itemID)
    item.name = reportName(name)
    if type(quality) == "number" and quality >= 0 and quality <= 7 and quality % 1 == 0 then
        -- Item class 12 is a quest item, even at common quality.
        if quality < 2 and class ~= 12 then return false end
        item.quality = quality
    end
    return true
end

local function resolveLoot(id, loot)
    if not report or not id then return end
    if resumed and not loot then resolveLoot(id, resumed.previous.run.loot) end
    loot = loot or report.run.loot
    for i = #loot, 1, -1 do
        local item = loot[i]
        if item.itemID == id and not item.quality and not keepLoot(item) then table.remove(loot, i) end
    end
end

local function trackLoot(message)
    if type(message) ~= "string" then return end
    local link, quantity
    if multiLoot then
        link, quantity = message:match(multiLoot)
        if quantityFirst then link, quantity = quantity, link end
    end
    if not link and singleLoot then link = message:match(singleLoot) end
    local id = link and positiveInteger(tonumber(link:match("|Hitem:(%d+)") or ""))
    if not id then return end
    local item = {at = now(), itemID = id, quantity = positiveInteger(tonumber(quantity or "1"))}
    if not keepLoot(item) then return end
    appendLoot(report.run.loot, item)
end

local function runEvent(event, id, name, result)
    if not report then return end
    if event == "CHAT_MSG_SYSTEM" then
        if not insideSince and reset and type(id) == "string" and id:match(reset) == report.zone then
            report, current.runSeq, current.runPausedAt = nil, nil, nil
        end
        return
    end
    if not insideSince then return end
    local run = report.run
    if event == "GROUP_ROSTER_UPDATE" then
        groupSize()
    elseif event == "PLAYER_DEAD" then
        if not dead then run.deaths = math.min(2147483647, run.deaths + 1) end
        dead = true
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        dead = nil
    elseif event == "ENCOUNTER_START" then
        pull = positiveInteger(id) and {id = id, at = now()}
    elseif event == "ENCOUNTER_END" then
        local start = pull and id == pull.id and pull.at
        pull = nil
        if #run.bosses >= RUN_LIMIT or not reportName(name) then return end
        local won = result == 1 or result == true
        if not won and result ~= false and result ~= 0 then return end
        local at = now()
        local fight = {name = name, at = at, won = won}
        if start and at >= start and at - start <= 2678400 then fight.seconds = at - start end
        run.bosses[#run.bosses + 1] = fight
    elseif event == "QUEST_TURNED_IN" and positiveInteger(id) and #run.quests < RUN_LIMIT then
        local title = read(C_QuestLog and C_QuestLog.GetTitleForQuestID, id)
        run.quests[#run.quests + 1] = {id = id, at = now(), name = reportName(title)}
    elseif event == "CHAT_MSG_LOOT" then
        trackLoot(id)
    end
end

local function saveZone(changedArea)
    if not active or not current then return end
    local zone, mapID, instanceID, kind
    local inside, instanceType = read(IsInInstance)
    if inside then
        -- Instance IDs are game maps, not UI maps. The latter can point to
        -- the entrance zone even after crossing a portal.
        local name, id, typeName = read(instance)
        zone, instanceID, kind = knownText(name), positiveInteger(id), typeName or instanceType
        staleMapID = nil
        -- On portal crossings the entrance map can be readable before
        -- GetInstanceInfo is ready. Retry rather than record two visits.
        if not instanceID or not kind or not zone then
            if not pendingInstance then pendingInstance, zoneRetries = true, 2 end
            return
        end
        pendingInstance = nil
    elseif inside == nil and report then
        return
    else
        pendingInstance = nil
        zone, mapID = zoneMap()
        -- The world map can still point at the old zone on a border crossing.
        -- Remember which ID was stale even after clearing current.mapID.
        -- A previously queued stat refresh might run just after the crossing.
        local real
        if changedArea and current.mapID and (not mapID or mapID == current.mapID) then
            real = knownText(read(GetRealZoneText))
            if real and real ~= current.zone then
                staleMapID, zoneRetries = current.mapID, 2
            end
        end
        if staleMapID then
            real = real or knownText(read(GetRealZoneText))
            if mapID and (mapID ~= staleMapID or zone == real) then
                staleMapID = nil
            else
                zone, mapID = real or current.zone, nil
            end
        end
    end
    zone = zone or knownText(read(GetRealZoneText)) or knownText(read(GetZoneText))
    if zone then
        current.zone, current.mapID, current.instanceID = zone, mapID, instanceID
        settleRun(instanceID and (kind == "party" or kind == "raid"))
    end
end

-- Atlas writes only to the character-level save. Nothing in the account
-- roster, journal or dungeon records points back to this private ring.
do
    local LIMIT = 8192
    local owner, db, session, last, inWorld, afterReload, leaving
    local warned
    local lastParty, pendingParty

    local function bind()
        if not current or not current.name then return end
        if current ~= owner then
            local saved = SunderCoreAtlasDB
            -- A rollback must never replace a newer recorder's private data.
            -- Leave it untouched even when the player tries /scatlas on.
            if saved ~= nil and (type(saved) ~= "table" or saved.version ~= 1) then
                if not warned then
                    warned = true
                    print("SunderCore Atlas • Unknown save version. Travel recording unavailable. Existing data left untouched.")
                end
                return
            end
            -- SunderCore's profile() has already checked the WoW identity
            -- and distinguished a reroll from a temporary loading-screen read.
            if not saved or type(saved.points) ~= "table"
                or not (saved.seq == 0 or positiveInteger(saved.seq))
                or saved.name ~= current.name or saved.generation ~= current.generation
                or saved.class ~= current.class or saved.race ~= current.race
                or (saved.guid and current.guid and saved.guid ~= current.guid)
                or (saved.realm and current.realm and saved.realm ~= current.realm) then
                saved = { version = 1, points = {}, seq = 0, name = current.name,
                    generation = current.generation, class = current.class, race = current.race,
                    disabled = type(saved) == "table" and saved.disabled == true or nil }
                SunderCoreAtlasDB = saved
            end
            owner, db, session, last = current, saved, nil, nil
        end
        if db.guid and db.guid ~= current.guid or db.realm and db.realm ~= current.realm then return end
        db.guid, db.realm = current.guid, current.realm
        return true
    end

    local function coordinates(mapID)
        local p = read(C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
        if not p then return end
        if type(p.GetXY) == "function" then return p:GetXY() end
        return p.x, p.y
    end

    local function position()
        -- An instance can report its entrance's outdoor coordinates for a
        -- few frames. Prefer a gap to a route through the wrong floor.
        if current.instanceID or staleMapID or pendingInstance or read(IsInInstance) then return end
        local _, id = zoneMap()
        if not id or id ~= current.mapID then return end
        local x, y = read(coordinates, id)
        if type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1
            and y >= 0 and y <= 1 and x + y > 0 then
            return id, math.floor(x * 10000 + 0.5) / 100, math.floor(y * 10000 + 0.5) / 100
        end
        return id
    end

    local function travelMode()
        if read(UnitIsGhost, "player") then return "ghost" end
        if read(UnitIsDead, "player") then return "dead" end
        if read(UnitOnTaxi, "player") then return "flight" end
        if read(IsMounted) then return "mounted" end
        if read(IsSwimming) then return "swim" end
        return "foot"
    end

    local function append(point)
        db.seq = db.seq + 1
        point.seq, point.session = db.seq, session
        db.points[(db.seq - 1) % LIMIT + 1] = point
        last = point
    end

    -- Read only the party and raid unit tokens. Forever returns the surname
    -- separately. Keep just the first name, and never guess at a partial list.
    local function partyNames()
        local inside, kind = read(IsInInstance)
        if inside == nil or (inside and kind ~= "party" and kind ~= "raid") then return end
        local size, grouped = read(GetNumGroupMembers), read(IsInGroup)
        if size == 0 and grouped == false then return {} end
        local raid = read(IsInRaid)
        if grouped ~= true or type(raid) ~= "boolean" or not positiveInteger(size)
            or size < 2 or size > (raid and 40 or 5) then return end
        local names, seen, selfFound = {}, {}, false
        for index = 1, (raid and size or size - 1) do
            local unit = (raid and "raid" or "party") .. index
            local self = false
            if raid then
                self = read(UnitIsUnit, unit, "player")
                if type(self) ~= "boolean" then return end
            end
            if self then
                if selfFound then return end
                selfFound = true
            else
                if read(UnitIsPlayer, unit) ~= true then return end
                -- Use the regular API only on clients lacking the unmodified
                -- name function. Never retry restricted values through it.
                local name = knownText(read(UnitNameUnmodified or UnitName, unit))
                if not name or #name > 64 or name:find("[^a-zA-Z\128-\255]") then return end
                local _, length = name:gsub("[^\128-\191]", "")
                if length < 1 or length > 24 then return end
                local key = name:lower()
                if not seen[key] then
                    seen[key] = true
                    names[#names + 1] = name
                end
            end
        end
        if raid and not selfFound then return end
        table.sort(names)
        return names
    end

    -- Unit APIs can disappear before the final save. Keep only a complete
    -- bar observed in this recording, never the account's previous save.
    local barLevel, barXP, barCap
    local function sampleXP(kind)
        local level = positiveInteger(read(UnitLevel, "player"))
        local xp, cap = read(UnitXP, "player"), positiveInteger(read(UnitXPMax, "player"))
        if kind ~= "level" and level and level == current.level and cap
            and (xp == 0 or positiveInteger(xp)) and xp <= cap then
            barLevel, barXP, barCap = level, xp, cap
        elseif (kind == "checkpoint" or kind == "stop") and barLevel and barLevel == current.level
            and (not level or level == barLevel) and (not cap or cap == barCap)
            and (xp == nil or xp == barXP or (not level and not cap and xp == 0)) then
            return barXP, barCap
        else
            barLevel, barXP, barCap = nil
        end
        return barXP, barCap
    end

    function atlas.xpChanged(levelUp)
        -- XP events can arrive in combat or while standing still, when
        -- neither the profile nor the route gains another saved point.
        if levelUp then
            barLevel, barXP, barCap = nil
        elseif session and inWorld and owner == current then
            sampleXP()
        end
    end

    function atlas.sample(kind, id, checkParty, legacy)
        if not inWorld or not active or not bind() or db.disabled then return end
        local at = now()
        if not session then
            -- PLAYER_ENTERING_WORLD identifies a UI reload. A quick real
            -- logout/login must still start a fresh journey.
            local prev = db.points[(db.seq - 1) % LIMIT + 1]
            local resume = afterReload and type(prev) == "table" and positiveInteger(prev.session)
                and positiveInteger(prev.at) and prev.at >= prev.session
                and at >= prev.at and at - prev.at <= 300 and prev.kind ~= "stop"
            session, afterReload = resume and prev.session or at, nil
            barLevel, barXP, barCap = nil
            legacySegment = nil
            if not kind then kind = resume and "resume" or "start" end
            lastParty, checkParty = nil, true
        end
        if not legacySegment and kind ~= "checkpoint" and kind ~= "stop" then
            atlas.beginLegacy()
        end
        local party
        if checkParty then
            local names = partyNames()
            pendingParty = not names
            if names then
                local key = table.concat(names, " ")
                if key ~= lastParty then party, lastParty = names, key end
            end
        end
        local zone = current.zone or knownText(read(GetRealZoneText))
        local mapID, x, y = read(position)
        local area = knownText(read(GetSubZoneText))
        local mode = kind == "death" and "dead" or travelMode()
        -- A temporary missing or restricted map sample creates a gap,
        -- never an extra zone arrival on either side of the gap.
        local changed = last and (zone ~= last.zone or current.instanceID ~= last.instanceID
            or (mapID and last.mapID and mapID ~= last.mapID))
        local distance = 0
        if x and last and last.x and not changed then
            distance = (last.x - x)^2 + (last.y - y)^2
        end
        local xp, cap = sampleXP(kind)
        if not kind and not party and last and not changed and mode == last.mode and area == last.area
            and (x ~= nil) == (last.x ~= nil) and distance < 0.01 then return end
        -- A 6% jump within one tick is normally a hearth or a teleport.
        -- Never interpolate across a missing location, load, or long pause.
        local gap = not last or not x or not last.x or changed or distance > 36
            or at < last.at or at - last.at > 15 or last.kind == "checkpoint"
        local point = { at = math.max(at, session, last and last.at or 0),
            kind = kind or (changed and "zone" or "move"), gap = gap or nil,
            zone = zone, area = area, mapID = mapID, x = x, y = y, mode = mode,
            instanceID = current.instanceID, level = current.level, party = party, legacy = legacy }
        point.xp, point.cap = xp, cap
        if kind == "quest" then
            point.questID = id
            point.questTitle = knownText(read(C_QuestLog and C_QuestLog.GetTitleForQuestID, id))
        elseif kind == "gear" then
            point.itemID = id
        end
        append(point)
    end

    function atlas.enter(reload)
        if not session then afterReload = reload == true end
        inWorld, leaving = true, nil
        atlas.sample(nil, nil, true)
    end
    function atlas.retryParty()
        if pendingParty then atlas.sample(nil, nil, true) end
    end
    function atlas.leave()
        atlas.sample(leaving and "stop" or "checkpoint", nil, nil, atlas.finishLegacy())
        inWorld = false
        barLevel, barXP, barCap = nil
    end
    function atlas.quitting(value)
        leaving = value
        if value and session and inWorld and owner == current then sampleXP("stop") end
    end

    function atlas.state()
        if not inWorld or not db or owner ~= current then return "unavailable" end
        return db.disabled and "off" or "on"
    end

    function atlas.status()
        local state = atlas.state()
        if state == "unavailable" then return state end
        return state .. " (" .. #db.points .. "/" .. LIMIT .. ")"
    end

    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(3, function() atlas.sample() end)
    end
    SLASH_SUNDERCOREATLAS1 = "/scatlas"
    SlashCmdList.SUNDERCOREATLAS = function(message)
        if not inWorld or not bind() then
            print("SunderCore Atlas • Travel recording unavailable.")
            return
        end
        local cmd = message:lower():match("^%s*(.-)%s*$")
        if cmd == "off" and not db.disabled then
            atlas.sample("stop", nil, nil, atlas.finishLegacy())
            db.disabled, last, session, afterReload = true, nil, nil, nil
        elseif cmd == "on" and db.disabled then
            db.disabled = nil
            atlas.sample()
        end
        print("SunderCore Atlas • Local travel recording " .. atlas.status()
            .. ". /scatlas on | off. Use /reload to save.")
    end
end

local function profile(settled)
    if InCombatLockdown and InCombatLockdown() then return end
    local name = fullName()
    local _, class = read(UnitClass, "player")
    local _, race = read(UnitRace, "player")
    local level = positiveInteger(read(UnitLevel, "player"))
    if not (name and knownText(class) and knownText(race) and level) then return end
    SunderCoreDB = SunderCoreDB or {}
    local roster = SunderCoreDB.characters or {}
    SunderCoreDB.characters = roster
    local saved = roster[name]
    local firstRead = not current or current ~= saved
    if firstRead then
        -- These identity hints stay in local SavedVariables. A reused name
        -- starts a new generation, including when race and class are unchanged.
        local guid = knownText(read(UnitGUID, "player"))
        local realm = knownText(read(GetRealmName))
        saved = saved or {}
        local generation = positiveInteger(saved.generation) or 1
        local sameGUID = guid and guid == saved.guid
        local replaced = (saved.guid and guid and not sameGUID)
            or (saved.realm and realm and saved.realm ~= realm)
            or (saved.class and saved.class ~= class) or (saved.race and saved.race ~= race)
        if not replaced and not sameGUID then
            -- Leave the previous save untouched while identity APIs load.
            if (saved.guid and not guid) or (saved.realm and not realm) then return end
            if not current and saved.level and level < saved.level then
                -- A low loading-screen reading alone is not a reroll.
                if pendingDrop ~= saved or not settled then
                    pendingDrop = saved
                    return
                end
                replaced = true
            end
        end
        if replaced then
            saved = { generationStarted = now() }
            generation = generation + 1
        end
        current = saved
        current.guid, current.realm = guid or current.guid, realm or current.realm
        current.generation = generation
        pendingDrop, staleMapID, pendingInstance = nil, nil, nil
        roster[name] = current
        prepareJournal(current)
        if #current.journal == 0 and current.seen and current.level and knownText(current.zone) then
            record(current, "start", current.seen)
        end
        worn, slotChanges, gearReady, gearComplete = {}, {}, false, false
    else
        if not current.guid then current.guid = knownText(read(UnitGUID, "player")) end
        if not current.realm then current.realm = knownText(read(GetRealmName)) end
        advanceLevel(current, level)
    end
    current.name, current.class, current.race = name, class, race
    -- UnitLevel can lag the PLAYER_LEVEL_UP payload by one or more frames.
    current.seen = now()
    if not current.level or level >= current.level then
        current.level = level
        current.xp = read(UnitXP, "player") or current.xp
        current.xpMax = read(UnitXPMax, "player") or current.xpMax
    end
    current.faction = read(UnitFactionGroup, "player") or current.faction
    current.bind = read(GetBindLocation) or current.bind
    current.money = read(GetMoney) or current.money
    current.rested = read(GetXPExhaustion) or 0
    return current
end

-- The base sex enum uses 0/1. Only the older UnitSex API uses 2/3.
local function playerBody()
    local sex = read(UnitSexBase, "player")
    if sex == 0 or sex == 1 then return sex end
    local info = read(C_PlayerInfo and C_PlayerInfo.GetPlayerCharacterData)
    sex = type(info) == "table" and plain(info.sex)
    if sex == 0 or sex == 1 then return sex end
    sex = read(UnitSex, "player")
    if sex == 2 or sex == 3 then return sex - 2 end
end

local barber, checkLook
local function samePlayer(player)
    if not active or not player or current ~= player or read(InCombatLockdown) then return false end
    local _, race = read(UnitRace, "player")
    local _, class = read(UnitClass, "player")
    return player.race == race and player.class == class and player.name == fullName()
        and (not player.guid or player.guid == read(UnitGUID, "player"))
        and (not player.realm or player.realm == read(GetRealmName))
end

-- A restricted optional flag must not be mistaken for an absent one. Abort
-- the entire read if any field is inaccessible. The caller uses pcall.
local function visible(value)
    if issecretvalue and issecretvalue(value) then error("Restricted value") end
    return value
end

local function selectedLook(player, editing)
    local shop = C_BarberShop
    if not shop or visible(shop.HasAnyChanges()) ~= editing then return end
    if shop.IsViewingAlteredForm and visible(shop.IsViewingAlteredForm()) ~= false then return end
    if shop.GetViewingChrModel and visible(shop.GetViewingChrModel()) then return end
    if GetShapeshiftForm and visible(GetShapeshiftForm()) ~= 0 then return end
    local info = visible(shop.GetCurrentCharacterData())
    local race = info and visible(info.fileName)
    if not race or race:lower() ~= player.race:lower() then return end
    local body = visible(info.sex)
    if body ~= 0 and body ~= 1 then return end
    if not editing and body ~= playerBody() then return end
    local categories = visible(shop.GetAvailableCustomizations())
    if not categories then return end
    local choices, count = {}, 0
    for _, category in ipairs(categories) do
        visible(category)
        if not visible(category.spellShapeshiftFormID) and not visible(category.chrModelID) then
            for _, option in ipairs(visible(category.options)) do
                visible(option)
                if not visible(option.isSound) then
                    local id = positiveInteger(visible(option.id))
                    local index = positiveInteger(visible(option.currentChoiceIndex))
                    local choice = index and visible(visible(option.choices)[index])
                    local value = choice and positiveInteger(visible(choice.id))
                    if not id or id > 999999 or not value or value > 99999999 or choices[id] then return end
                    count = count + 1
                    if count > 32 then return end
                    choices[id] = value
                end
            end
        end
    end
    if count == 0 then return end
    local old = player.appearance
    if old and old.body == body then
        for id in pairs(old.choices) do
            if not choices[id] then return end
        end
    end
    return { body = body, choices = choices }
end

local function captureLook(player)
    if not samePlayer(player) then return end
    local ok, look = pcall(selectedLook, player, false)
    if ok and look then
        player.appearance = look
        return true
    end
    -- Most clients expose detailed customization only while seated. Reuse
    -- the last complete selection between visits, including on /reload.
    local body = playerBody()
    if body and not barber and (not player.appearance or player.appearance.body ~= body) then
        player.appearance = { body = body, choices = {} }
    end
end

local function confirmLook()
    print("SunderCore • Appearance captured. Use /reload after leaving the barber to sync.")
end

local function barberEvent(event, success)
    if event == "BARBER_SHOP_CLOSE" then
        barber = nil
    elseif event == "BARBER_SHOP_OPEN" then
        local session = { player = current }
        barber = session
        if captureLook(current) then
            confirmLook()
        else
            C_Timer.After(0.2, function()
                if barber == session and captureLook(session.player) then confirmLook() end
            end)
        end
    elseif barber and samePlayer(barber.player) then
        -- The UI may already be closing by the time the server confirms
        -- changes. Keep the candidate out of SavedVariables until success.
        if event == "BARBER_SHOP_COST_UPDATE" or event == "BARBER_SHOP_FORCE_CUSTOMIZATIONS_UPDATE" then
            local ok, look = pcall(selectedLook, current, true)
            barber.pending = ok and look or nil
        elseif event == "BARBER_SHOP_APPEARANCE_APPLIED" or success == true then
            local ok, look = pcall(selectedLook, current, true)
            look = ok and look or barber.pending
            if look then
                current.appearance = look
                confirmLook()
            elseif captureLook(current) then
                -- Some clients expose only the committed selection here.
                confirmLook()
            end
            barber = nil
        elseif event == "BARBER_SHOP_RESULT" then
            barber.pending = nil
        end
    end
end

-- Forever's TransmogLocationMixin:GetData() uses the inventory slot ID.
-- The equipped source is independent of pending changes in the wardrobe.
local function appliedLook(slot)
    local info = visible(C_Transmog.GetSlotVisualInfo({
        slotID = slot, type = Enum and Enum.TransmogType and Enum.TransmogType.Appearance or 0,
        modification = Enum and Enum.TransmogModification and Enum.TransmogModification.Main or 0,
    }))
    if type(info) ~= "table" or (issecrettable and issecrettable(info)) then return end
    local source = visible(info.appliedSourceID)
    if source == 0 then return true end
    if not positiveInteger(source) then return end
    local collection = C_TransmogCollection
    local hidden = read(collection and collection.IsAppearanceHiddenVisual, source)
    if hidden == nil and (visible(info.pendingSourceID) or 0) == 0 and not visible(info.hasUndo) then
        hidden = visible(info.isHideVisual)
    end
    if hidden == true then return true, { hidden = true } end
    if source == visible(info.baseSourceID) then return true end

    local id = positiveInteger(read(C_Transmog.GetItemIDForSource, source))
        or positiveInteger(read(collection and collection.GetSourceItemID, source))
    local icon = positiveInteger(read(collection and collection.GetSourceIcon, source))
    local look = { sourceID = source, itemID = id, icon = icon }
    if id then
        local name, _, quality = read(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
        look.name = reportName(name)
        if quality == 0 or (positiveInteger(quality) and quality <= 8) then look.quality = quality end
        look.icon = icon or positiveInteger(read(C_Item and C_Item.GetItemIconByID or GetItemIcon, id))
        if not name then pendingItems[id] = true end
    end
    return true, look
end

local function equippedID(slot, link)
    return read(GetInventoryItemID, "player", slot)
        or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
end

-- Only the current equipment snapshot owns cosmetic data. Never annotate
-- a slot retained from an incomplete gear read, or a cached journal item.
local function captureTransmog(player, teardown)
    if not (gearComplete and C_Transmog and C_Transmog.GetSlotVisualInfo and positiveInteger(player.gearSeen)) then return end
    local looks, confirmed, partial = {}, false, false
    for _, item in ipairs(player.equipment or {}) do
        local slot = item.slot
        if slot ~= 2 and (slot < 11 or slot > 14) then
            local ok, look = read(appliedLook, slot)
            if ok then
                confirmed, looks[slot] = true, look
                if look and not (look.itemID or look.hidden) then partial = true end
            else
                partial = true
            end
        end
    end
    -- Commit only after all visual reads. A partial logout read must not
    -- replace an outfit we already saved for this equipment.
    if not confirmed or (teardown and partial and player.transmogSeen) then return end
    if teardown then player.gearSeen = now() end
    for _, item in ipairs(player.equipment) do item.transmog = looks[item.slot] end
    player.transmogSeen, player.transmogPartial = player.gearSeen, partial or nil
    return true
end

local capture
SLASH_SUNDERCORELOOK1 = "/sclook"
SlashCmdList.SUNDERCORELOOK = function()
    if not samePlayer(current) then
        print("SunderCore • Try /sclook again after loading or combat.")
        return
    end
    if captureLook(current) then
        print("SunderCore • Appearance captured. Use /reload to sync.")
    elseif current.appearance and next(current.appearance.choices) then
        print("SunderCore • Saved appearance retained. Reopen the barber chair to refresh it.")
    else
        local status = current.appearance and "Body type saved. " or ""
        print("SunderCore • " .. status .. "Sit in a barber chair once, then leave and /reload. No changes needed.")
    end
    if capture(true) then
        local count = 0
        for _, item in ipairs(current.equipment) do
            if item.transmog then count = count + 1 end
        end
        print("SunderCore • Transmog saved for " .. count .. (count == 1 and " slot" or " slots")
            .. (current.transmogPartial and " (partial)." or "."))
    end
end

-- Resolve the optional addon at command time. Status only reads the current
-- character's in-memory data and never starts a recording or a Legacy scan.
local function farmStatus()
    local scout = _G.ForeverFarmScout
    local db = type(scout) == "table" and scout.db
    if type(db) ~= "table" or type(SlashCmdList.FOREVERFARMSCOUT) ~= "function" then
        return "unavailable"
    end
    if not db.active then return "idle" end
    return db.active.paused and "paused" or "recording"
end

-- Starter observations from Efficient Games / EG Link contributors, CC BY 4.0.
-- https://efficient.games/wowf · https://creativecommons.org/licenses/by/4.0/
-- Selected and condensed for chat. Suggested level = highest observed level + 2.
-- Keep the small offline list available even without the optional recorder.
local farmLeads = {
    {"The Barrens", "Thorn Hill", "Razormane Thornweaver", 13, "Linen Cloth"},
    {"Silverpine Forest", "Fenris Isle", "Rot Hide Brute", 19, "Wool Cloth"},
    {"The Barrens", "", "Sunscale Scytheclaw", 20, "Light Leather", "Skinning"},
    {"Thousand Needles", "Splithoof Crag", "Galak Windchaser", 27, "Silk Cloth + Wool Cloth"},
    {"Stranglethorn Vale", "Bal'lal Ruins", "Young Lashtail Raptor", 35, "Heavy Leather", "Skinning"},
    {"Badlands", "Agmond's End", "Rock Elemental", 42, "Elemental Earth"},
    {"Tanaris", "Zalashji's Den", "Steeljaw Snapper", 45, "Thick Leather + Turtle Scale", "Skinning"},
    {"Tanaris", "Dunemaul Compound", "Dunemaul Brute", 50, "Mageweave Cloth"},
    {"Un'Goro Crater", "Ironstone Plateau", "Un'Goro Gorilla", 53, "Rugged Leather + Thick Leather", "Skinning"},
    {"Silithus", "", "Sand Skitterer", 58, "Ironweb Spider Silk"},
}

local function farmsHere()
    -- Ask the client at command time. The saved character and outdoor map
    -- can both be a zone behind while crossing borders or taking a portal.
    local inside = read(IsInInstance)
    local zone
    if inside then
        zone = reportName(read(instance))
    else
        zone = reportName(read(GetRealZoneText)) or reportName(read(GetZoneText))
        if not zone and inside == false and not staleMapID then zone = reportName(zoneMap()) end
    end
    if not zone or zone == "Unknown zone" then
        return print("SunderCore Farms • Zone unavailable. Try again after loading.")
    end
    local function key(text)
        return text:lower():gsub("’", "'"):gsub("^the ", "")
    end
    local where = key(zone)
    local level = positiveInteger(read(UnitLevel, "player"))
    local scout = _G.ForeverFarmScout
    local db = type(scout) == "table" and scout.db
    local count = 0
    print("SunderCore Farms • " .. zone)
    for _, lead in ipairs(farmLeads) do
        if not inside and key(lead[1]) == where then
            local parts = {lead[5], lead[3]}
            if lead[2] ~= "" then parts[#parts + 1] = lead[2] end
            local later = level and level < lead[4]
            parts[#parts + 1] = (later and "For later · Suggested " or "Suggested ") .. lead[4] .. "+"
            if lead[6] then
                local skin = type(scout) == "table" and scout.Recommendations
                local hasSkill = read(type(skin) == "table" and skin.Skinning)
                parts[#parts + 1] = lead[6] .. " required" .. (hasSkill == false and " · Missing" or " · Check rank")
            end
            print("  " .. table.concat(parts, " · "))
            count = count + 1
        end
    end
    if count == 0 then print("  No field guides for this zone yet.") end

    -- The optional Farms DB belongs to the logged-in character. Read only
    -- completed visits, newest first, respecting renames and exclusions.
    if type(db) ~= "table" or type(db.sessions) ~= "table" then return end
    local shown, total = {}, 0
    for i = #db.sessions, 1, -1 do
        local visit = db.sessions[i]
        local location = type(visit) == "table" and visit.location
        local name = type(location) == "table" and reportName(location.zone)
        if name and key(name) == where and not visit.excluded then
            local spot = type(db.spots) == "table" and db.spots[visit.spotID]
            local label = reportName(type(spot) == "table" and spot.name) or reportName(visit.name)
            local id = visit.spotID or label
            if label and not shown[id] then
                shown[id], total = true, total + 1
                if total <= 5 then print("  Your spot · " .. label) end
            end
        end
    end
    if total > 5 then
        local noun = total == 6 and "spot" or "spots"
        print("  " .. (total - 5) .. " more saved " .. noun .. " · /scfarms history")
    end
end

local function legacySummary()
    local data = active and current and current.legacy
    local parts = {}
    if data then
        if data.earned then parts[#parts + 1] = data.earned .. " earned on account" end
        if data.spent then parts[#parts + 1] = data.spent .. " spent" end
        if data.unspent then parts[#parts + 1] = data.unspent .. " unspent" end
        if data.challenges then
            local left = 0
            for _, row in pairs(data.challenges) do
                if not row.done then left = left + 1 end
            end
            parts[#parts + 1] = "Account challenges left " .. left
        end
    end
    print("SunderCore Legacy • " .. (#parts > 0 and table.concat(parts, " · ") or "No progress recorded yet."))
end

local function journalDate(at)
    return at and read(date, "%b %d %Y %H:%M", at) or "Date unknown"
end

-- The entry already groups returns through the portal. The recorded exit
-- gives wall time, while the inside counter skips breaks and corpse runs.
local function foundRun(entry)
    local function duration(seconds)
        local hours = math.floor(seconds / 3600)
        return (hours > 0 and hours .. "h " or "")
            .. string.format("%dm %02ds", math.floor(seconds / 60) % 60, seconds % 60)
    end
    local run = entry.run
    local entered = run.entered or entry.at
    local parts = {journalDate(entered), entry.zone}
    local seconds = entry.seconds
    if entry == report and insideSince then
        seconds = (seconds or 0) + math.max(0, now() - insideSince)
        parts[#parts + 1] = "In progress"
    elseif not run.left then
        parts[#parts + 1] = "Exit not recorded"
    elseif entered and run.left >= entered then
        parts[#parts + 1] = duration(run.left - entered) .. " elapsed"
    else
        parts[#parts + 1] = "Elapsed time unknown"
    end
    parts[#parts + 1] = seconds and duration(seconds) .. " inside" or "Time inside unknown"
    local boss = run.bosses and run.bosses[#run.bosses]
    if boss and reportName(boss.name) then
        parts[#parts + 1] = boss.name .. (boss.won and " defeated" or " attempted")
    end
    if positiveInteger(run.groupSize) then parts[#parts + 1] = "Peak group " .. run.groupSize end
    print("SunderCore • " .. table.concat(parts, " · "))
end

local function findJournal(arg)
    if not active or not current then return print("SunderCore • Waiting for character data") end
    local journal = current.journal
    local kind, query = arg:lower():match("^(%S*)%s*(.-)%s*$")
    if kind == "level" then
        local level = query:match("^%d+$") and positiveInteger(tonumber(query))
        if query ~= "" and not level then
            return print("SunderCore • /sundercore find level for the last level, or /sundercore find level 42.")
        end
        for i = #journal, 1, -1 do
            local e = journal[i]
            if e.kind == "level" and (not level or e.level == level) then
                return print("SunderCore • " .. journalDate(e.at) .. " · Reached level " .. (e.level or "?")
                    .. " · " .. (reportName(e.zone) or "Location unknown"))
            end
        end
        return print("SunderCore • No matching level in this character's saved journal.")
    end
    if kind ~= "run" or not reportName(query) then
        return print("SunderCore • Try /sundercore find level 42 or /sundercore find run Shadowfang.")
    end
    -- Prefer a full name over other partial matches. Never mix different
    -- dungeons in a single list of visit times.
    query = query:gsub("%s+", " ")
    local match, other
    for i = #journal, 1, -1 do
        local e = journal[i]
        local name = e.run and reportName(e.zone)
        if name and name:lower():find(query, 1, true) then
            if name:lower() == query then match, other = name, nil; break end
            if match and match ~= name then other = name else match = name end
        end
    end
    if not match then return print("SunderCore • No matching run in this character's saved journal.") end
    if other then
        return print("SunderCore • Multiple matches include " .. match .. " and " .. other .. ". Try a longer name.")
    end
    local count = 0
    for i = #journal, 1, -1 do
        local e = journal[i]
        if e.run and e.zone == match then
            foundRun(e)
            count = count + 1
            if count == 3 then break end
        end
    end
end

-- Read the character's existing journal in place. Consecutive travel uses
-- one line in the short version so a flight cannot bury a recent milestone.
local function recentJournal(arg)
    if not active or not current then return print("SunderCore • Waiting for character data") end
    local journal = current.journal
    local count = arg:match("^%d%d?$") and tonumber(arg)
    if arg ~= "" and (not count or count < 1 or count > 10) then
        return print("SunderCore • /sundercore recent 1-10 for individual entries. For older records, try /sundercore find level 42 or /sundercore find run Uldaman.")
    end
    if #journal == 0 then return print("SunderCore • No journal entries yet.") end
    local function location(entry)
        return reportName(entry.zone) or "Location unknown"
    end
    local function line(entry)
        if entry.kind == "level" then
            return "Reached level " .. (entry.level or "?") .. " · " .. location(entry)
        elseif entry.kind == "gear" then
            local item = entry.item or entry.previous or {}
            local name = reportName(item.name) or ("Item #" .. (positiveInteger(item.itemID) or "?"))
            return (entry.item and "Equipped " or "Unequipped ") .. name .. " · " .. location(entry)
        elseif entry.run then
            local parts = {location(entry)}
            local seconds = entry.seconds or 0
            if entry == report and insideSince then seconds = seconds + math.max(0, now() - insideSince) end
            parts[#parts + 1] = string.format("%dm %02ds inside", math.floor(seconds / 60), seconds % 60)
            if not entry.run.left then parts[#parts + 1] = "Exit not recorded" end
            local wins = 0
            for _, boss in ipairs(entry.run.bosses or {}) do
                if boss.won then wins = wins + 1 end
            end
            if wins > 0 then parts[#parts + 1] = wins .. (wins == 1 and " boss defeated" or " bosses defeated") end
            if entry.run.deaths then parts[#parts + 1] = "Your deaths " .. entry.run.deaths end
            return table.concat(parts, " · ")
        end
        return (entry.kind == "start" and "Started in " or "Entered ") .. location(entry)
    end
    local function travel(e)
        return e and e.kind == "zone" and not e.run
    end
    local lines, i = {}, #journal
    while i > 0 and #lines < (count or 3) do
        local e, last = journal[i], i
        if not count and travel(e) then
            while travel(journal[i - 1]) do i = i - 1 end
        end
        local text
        if last == i then
            text = line(e)
        else
            local via = last - i - 1
            local middle = via == 0 and "" or (via == 1 and location(journal[i + 1]) or ("+" .. via .. " stops")) .. " → "
            text = "Travel · " .. location(journal[i]) .. " → " .. middle .. location(e)
        end
        local stamp = e.at and read(date, "%b %d %H:%M", e.at)
        if stamp and i ~= last and journal[i].at then
            local first = read(date, "%b %d %H:%M", journal[i].at)
            if first and first ~= stamp then stamp = first .. " – " .. stamp end
        end
        lines[#lines + 1] = (stamp and stamp .. " · " or "") .. text
        i = i - 1
    end
    for n = #lines, 1, -1 do print("SunderCore • " .. lines[n]) end
end

SLASH_SUNDERCORE1 = "/sundercore"
SlashCmdList.SUNDERCORE = function(message)
    local word, rest = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "" then
        if not active or not current then return print("SunderCore • Waiting for character data") end
        local summary = current.name .. " (level " .. current.level .. ")"
        local travel, farm = atlas.state(), farmStatus()
        if travel ~= "on" then summary = summary .. " · Atlas " .. travel end
        if farm == "recording" or farm == "paused" then summary = summary .. " · Farms " .. farm end
        print("SunderCore • " .. summary .. " · /sundercore recent · /sundercore help")
    elseif word == "status" then
        local player = active and current
        local overview = player and (player.name .. " (level " .. player.level .. ") · Journal "
            .. #player.journal .. "/" .. JOURNAL_LIMIT) or "Waiting for character data"
        print("SunderCore • " .. overview .. " · Atlas " .. atlas.status()
            .. " · Farms " .. farmStatus() .. " · /sundercore recent · /sundercore help")
    elseif word == "recent" then
        recentJournal(rest)
    elseif word == "find" then
        findJournal(rest)
    elseif word == "atlas" then
        SlashCmdList.SUNDERCOREATLAS(rest)
    elseif word == "look" then
        SlashCmdList.SUNDERCORELOOK()
    elseif word == "legacy" then
        legacySummary()
    elseif word == "here" or ((word == "farm" or word == "farms") and rest:lower() == "here") then
        farmsHere()
    elseif word == "farms" or word == "farm" then
        local handle = SlashCmdList.FOREVERFARMSCOUT
        if type(handle) == "function" then handle(rest)
        else print("SunderCore • Farms unavailable. Enable SunderCore Farms in AddOns.") end
    elseif word == "help" then
        print("SunderCore • /sundercore recent [1-10] · status · atlas [on|off] · look · legacy")
        print("Journal • /sundercore find level [number] · /sundercore find run Shadowfang")
        print("Farms • /sundercore farms here for local spots · /scfarms for the optional planner")
    else
        print("SunderCore • Unknown command. Type /sundercore help.")
    end
end

local function attackPower(fn)
    local base, positive, negative = read(fn, "player")
    if base then return base + (positive or 0) + (negative or 0) end
end

local attributes = { "strength", "agility", "stamina", "intellect", "spirit" }
local function stats()
    local _, powerType = read(UnitPowerType, "player")
    local _, armor = read(UnitArmor, "player")
    local values = {
        armor = armor,
        health = read(UnitHealthMax, "player"),
        power = read(UnitPowerMax, "player"),
        powerType = powerType,
        attackPower = attackPower(UnitAttackPower),
        rangedAttackPower = attackPower(UnitRangedAttackPower),
        crit = read(GetCritChance),
        rangedCrit = read(GetRangedCritChance),
    }
    for i, key in ipairs(attributes) do
        local _, effective = read(UnitStat, "player", i)
        values[key] = effective
    end
    return values
end

local function gear()
    local equipped = {}
    pendingItems = {}
    for slot = 1, 19 do
        local link = read(GetInventoryItemLink, "player", slot)
        local id = equippedID(slot, link)
        if id and id > 0 then
            local key = link or id
            local name, _, quality, level = read(C_Item and C_Item.GetItemInfo or GetItemInfo, key)
            local icon = read(GetInventoryItemTexture, "player", slot)
            if type(icon) == "string" then
                icon = icon:match("([^/\\]+)$")
                if icon then icon = icon:gsub("%.[%a%d]+$", "") end
            end
            if not name then pendingItems[id] = true end
            equipped[slot] = {
                slot = slot, itemID = id, icon = icon,
                name = (link and link:match("%[(.-)%]")) or name,
                quality = read(GetInventoryItemQuality, "player", slot) or quality,
                itemLevel = read(C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo, key) or level,
            }
        end
    end
    return equipped
end

local function summary(item)
    if item then return { itemID = item.itemID, name = item.name, quality = item.quality } end
end

-- Use the weapon class and fishing pole subclass in every locale. Known
-- Forever pole IDs cover unavailable item data (some regular weapons also
-- have "Fishing Pole" in the name).
local poleIDs = {
    [6256] = true, [6365] = true, [6366] = true, [6367] = true,
    [12225] = true, [19022] = true, [19970] = true, [285094] = true,
}
local function fishingPole(item)
    if not item then return false end
    local lookup = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if lookup then
        local ok, _, _, _, _, _, class, subclass = pcall(lookup, item.itemID)
        if ok and plain(class) and plain(subclass) then return class == 2 and subclass == 20 end
    end
    return poleIDs[item.itemID]
end

-- Keep the last good item and snapshot time during a cache miss. Only a
-- confirmed removal or two blank reads after an ambiguous change can clear
-- an established slot. The initial settled inventory is a fresh baseline.
local function observeGear(player, settled)
    local slots, previous, equipped, complete = gear(), {}, {}, true
    for _, item in ipairs(player.equipment or {}) do previous[item.slot] = item end
    for slot = 1, 19 do
        local old, new, change = worn[slot], slots[slot], slotChanges[slot]
        local weapon = weaponSlot(slot)
        if not gearReady and not old then old = summary(previous[slot]) end
        -- During an armor removal the immediate read can still show the old
        -- item. Accept a replacement already visible, including ring swaps.
        if change == "remove" and not weapon and not settled
            and old and new and old.itemID == new.itemID then new = nil end
        local removed = change == "remove" or (change == "missing" and settled)
        if not new and not removed and (change == "equip" or
                (old and (gearReady or change or not settled))) then
            -- A bare inventory notification can arrive with no ID or link.
            if change == "check" then slotChanges[slot] = "missing" end
            new, complete = previous[slot], false
            if new then new.transmog = nil end
            worn[slot] = old
        elseif old and new and old.itemID == new.itemID then
            -- Fill in the name of a newly equipped item when it becomes cached.
            old.name, old.quality = new.name or old.name, new.quality or old.quality
            worn[slot] = old
            if settled then slotChanges[slot] = nil end
        elseif new or old then
            local item = summary(new)
            -- The baseline, returns, moves between slots and removals update
            -- the armory too. Only a first non-pole equip merits an entry.
            if rememberGear(player, item) and player.zone and (gearReady or change)
                and (not weapon or not fishingPole(item)) then
                visit(player)
                local entry = record(player, "gear")
                entry.slot, entry.item = slot, item
                atlas.sample("gear", item.itemID)
                if not weapon or not fishingPole(old) then entry.previous = summary(old) end
            end
            worn[slot] = item
            if settled or change ~= "remove" then slotChanges[slot] = nil end
        elseif settled then
            slotChanges[slot] = nil
        end
        if new then equipped[#equipped + 1] = new end
    end
    player.equipment = equipped
    gearComplete = complete
    if settled then gearReady = true end
    player.transmogSeen, player.transmogPartial = nil, nil
    if complete then
        player.gearSeen = player.seen
        return captureTransmog(player)
    end
end

-- A final inventory notification can arrive just before camping, with no
-- time for the delayed refresh. A new ID confirms a change. A blank read
-- during logout alone cannot confirm a removal.
local function finishGear(camping)
    if not samePlayer(current) then return end
    local expected, missing = {}, false
    for _, item in ipairs(current.equipment or {}) do expected[item.slot] = item.itemID end
    for slot = 1, 19 do
        local id = positiveInteger(equippedID(slot, read(GetInventoryItemLink, "player", slot)))
        if id ~= expected[slot] then
            if id then
                if camping then observeGear(current) end
                return
            end
            missing = true
        end
    end
    if not missing then captureTransmog(current, true) end
end

-- Legacy is read-only. Each section is built off to the side under read()
-- so missing APIs or restricted values leave the last good section intact.
local function nonnegative(value)
    if visible(value) == 0 then return 0 end
    return positiveInteger(value)
end

local function legacyMode(previous)
    local rules, hardcore = C_GameRules
    if rules and rules.IsHardcoreActive then
        hardcore = visible(rules.IsHardcoreActive())
    elseif rules and rules.IsGameRuleActive and Enum and Enum.GameRule and Enum.GameRule.HardcoreRuleset then
        hardcore = visible(rules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset))
    else
        return previous and previous.mode or "normal"
    end
    if type(hardcore) == "boolean" then return hardcore and "hardcore" or "normal", true end
end

local function legacyLabel(config, node)
    local activeEntry = visible(node.activeEntry)
    local entries = visible(node.entryIDs)
    local entryID = activeEntry and visible(activeEntry.entryID) or (entries and visible(entries[1]))
    local entry = entryID and visible(C_Traits.GetEntryInfo(config, entryID))
    local definition = entry and visible(entry.definitionID)
    local def = definition and visible(C_Traits.GetDefinitionInfo(definition))
    if not def then return end
    local spellID = positiveInteger(visible(def.spellID))
    local name = knownText(visible(def.overrideName))
    if not name and spellID then name = knownText(read(C_Spell and C_Spell.GetSpellName, spellID)) end
    return name, spellID
end

local function legacyPerk(config, tree, id, node, rank, previous)
    local max = positiveInteger(visible(node.maxRanks)) or (previous and previous.max)
    if not max or rank > max then return end
    -- Spell names can arrive later than ranks. Don't reuse another option's
    -- label when a choice node now has a different spell.
    local name, spellID = read(legacyLabel, config, node)
    if previous and (not spellID or spellID == previous.spellID) then
        name, spellID = name or previous.name, spellID or previous.spellID
    end
    return { name = name or ("Perk " .. id), spellID = spellID, tree = tree, rank = rank, max = max }
end

local function legacyBuild(c, old)
    local trees = { c.LEGACY_TREE_PROFESSIONS_ID, c.LEGACY_TREE_ADVENTURE_ID, c.LEGACY_TREE_PROGRESSION_ID }
    local perks, spent, unspent, cap, committed = {}, 0
    for i = 1, 3 do
        local tree = positiveInteger(visible(trees[i]))
        local config = tree and positiveInteger(visible(C_Traits.GetConfigIDByTreeID(tree)))
        if not config then return end
        -- A preview can already affect ranksPurchased. Wait for Apply or Undo.
        if C_Traits.ConfigHasStagedChanges and visible(C_Traits.ConfigHasStagedChanges(config)) ~= false then return end
        if i == 1 then
            -- All three trees share this currency. Count it only once.
            local currencies = visible(C_Traits.GetTreeCurrencyInfo(config, tree, true))
            for _, currency in ipairs(currencies) do
                visible(currency)
                local id = visible(currency.traitCurrencyID)
                if id == c.LEGACY_POINTS_TRAIT_CURRENCY_ID or (not id and #currencies == 1) then
                    unspent, cap = nonnegative(currency.quantity), nonnegative(currency.maxQuantity)
                    committed = nonnegative(currency.spent)
                    break
                end
            end
            if not unspent then return end
        end
        local found = false
        local ids = visible(C_Traits.GetTreeNodes(tree))
        for _, nodeID in ipairs(ids or {}) do
            if not positiveInteger(visible(nodeID)) or perks[nodeID] then return end
            local node = visible(C_Traits.GetNodeInfo(config, nodeID))
            if node and visible(node.isVisible) ~= false then
                local rank = nonnegative(node.ranksPurchased)
                if rank then
                    local oldPerk = old.perks and old.perks[nodeID]
                    local perk = legacyPerk(config, tree, nodeID, node, rank, oldPerk)
                    if not perk and rank > 0 then return end
                    perks[nodeID], spent, found = perk, spent + rank, true
                elseif not committed then return end
            elseif not node and not committed then
                return
            end
        end
        if not found and not committed then return end
    end
    -- The currency's spent total covers all trees. Missing unpurchased
    -- nodes are harmless, but never publish an incomplete allocation.
    if committed then
        if spent ~= committed then return end
    else
        for id, prior in pairs(old.perks or {}) do
            if prior.rank > 0 and not perks[id] then return end
        end
    end
    if spent + unspent == 0 and (old.spent or 0) + (old.unspent or 0) > 0 then return end
    return perks, spent, unspent, cap
end

local function legacySteps(id, measured)
    local count = nonnegative(GetAchievementNumCriteria(id))
    if not count then return end
    local steps = {}
    for i = 1, count do
        local text, kind, done, have, need, _, flags, asset, _, criterion = GetAchievementCriteriaInfo(id, i)
        if type(visible(done)) ~= "boolean" then return end
        local step = { text = knownText(visible(text)) or "", done = done }
        local bar = EVALUATION_TREE_FLAG_PROGRESS_BAR or 1
        if nonnegative(have) and positiveInteger(visible(need)) and
            (not bit or not visible(flags) or bit.band(flags, bar) == bar) then
            step.have, step.need = math.min(have, need), need
        end
        -- Labels may be empty or repeated. Keep the available criterion
        -- identifiers in memory only, separate from both saved tables.
        if measured then
            measured.keys[step] = { kind = plain(kind), asset = plain(asset), id = plain(criterion) }
        end
        steps[i] = step
    end
    return steps
end

local function legacyChallenges(c, old, segment)
    local currency = positiveInteger(visible(c.LEGACY_POINTS_TRAIT_CURRENCY_ID))
    if not currency then return end
    local rows = {}
    local measured = segment and { rows = rows, keys = {}, finished = {} }
    for _, categoryID in ipairs(visible(GetCategoryList())) do
        local category = knownText(visible(GetCategoryInfo(visible(categoryID))))
        local total, complete, remaining = GetCategoryNumAchievements(categoryID)
        local count = nonnegative(total)
        if not count and nonnegative(complete) and nonnegative(remaining) then count = complete + remaining end
        if not count then measured = nil end
        for i = 1, count or 0 do
            local id, name, _, done, _, _, _, description, _, _, _, _, mine = GetAchievementInfo(categoryID, i)
            id = positiveInteger(visible(id))
            -- The ordinary achievement score is unrelated to Legacy currency.
            local points = id and positiveInteger(visible(C_Traits.GetTraitCurrencyForAchievement(currency, id)))
            if points and category and knownText(visible(name)) and type(visible(done)) == "boolean" then
                local row = { name = name, category = category, description = knownText(visible(description)) or "",
                    points = points, done = done }
                -- Account credit can come from another alt. Keep personal credit
                -- separate, and omit criteria once this character finished them.
                if type(visible(mine)) == "boolean" then row.mine = mine end
                if not (done and row.mine) then
                    row.steps = read(legacySteps, id, measured)
                    if not done and (not row.steps or row.mine) then measured = nil end
                elseif measured and segment.first then
                    -- Completion may remove criteria. Only an actual final
                    -- read of the same objectives can supply their counts.
                    local initial = segment.first.rows[id]
                    if initial and not initial.done and #initial.steps > 0 then
                        local steps = read(legacySteps, id, measured)
                        if steps and #steps == #initial.steps then measured.finished[id] = steps end
                    end
                end
                if segment and done and not row.mine then segment.other[id] = true end
                rows[id] = row
            elseif points or not id then
                measured = nil
            end
        end
    end
    if not next(rows) then return end
    for id, previous in pairs(old or {}) do
        local row = rows[id]
        if not row or (previous.done and not row.done) or (previous.mine and not row.mine) then return end
        if not (row.done and row.mine) and previous.steps and
            (not row.steps or #row.steps < #previous.steps) then return end
    end
    return rows, measured
end

-- The account planner retains the latest scan. Atlas compares two fresh
-- reads only, and writes neither scan into its rolling position history.
local function legacyText(text, limit, fallback)
    if #text > limit or text:find("[|<>%c]") or text:find("Player%-") or not text:find("%S") then
        return fallback
    end
    return text
end

local function legacyChanges(first, final, other)
    local changes, count, gains = {}, 0, 0
    for id in pairs(final.rows) do if not first.rows[id] then return end end
    for id, old in pairs(first.rows) do
        local row = final.rows[id]
        if not row or old.name ~= row.name or old.category ~= row.category or old.points ~= row.points
            or (old.done and not row.done) or (old.mine and not row.mine) then return end
        -- A prior account award, or an award earned elsewhere, cannot be
        -- credited here even if the character's criteria subsequently fill in.
        if not old.done and not other[id] and (not row.done or row.mine) then
            local completed = row.done and row.mine or nil
            local steps = {}
            local currentSteps = row.steps or final.finished[id]
            if currentSteps then
                if #old.steps ~= #currentSteps then return end
                for index, step in ipairs(currentSteps) do
                    local previous = old.steps[index]
                    local a, b = first.keys[previous], final.keys[step]
                    if a.id ~= b.id or a.kind ~= b.kind or a.asset ~= b.asset
                        or previous.text ~= step.text or previous.need ~= step.need
                        or (previous.done and not step.done) then return end
                    local before = previous.have or (previous.done and 1 or 0)
                    local after = step.have or (step.done and 1 or 0)
                    if after < before then return end
                    if after > before then
                        gains = gains + 1
                        if gains > 128 or index > 256 then return end
                        steps[index] = { text = legacyText(step.text, 256, "Objective " .. index),
                            before = before, after = after, need = step.need or 1 }
                    end
                end
            end
            if completed or next(steps) then
                count = count + 1
                if count > 64 or row.points > 100 then return end
                changes[id] = { name = legacyText(row.name, 128, "Challenge " .. id),
                    completed = completed, points = row.points, steps = steps }
            end
        end
    end
    return changes
end

local legacyEvents = {
    TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_UPDATED = true, TRAIT_CONFIG_LIST_UPDATED = true,
    TRAIT_TREE_CURRENCY_INFO_UPDATED = true, MAJOR_FACTION_RENOWN_LEVEL_CHANGED = true,
    ACHIEVEMENT_EARNED = true, RECEIVED_ACHIEVEMENT_LIST = true, CRITERIA_UPDATE = true,
}
local legacyOwner, legacyQueued, buildPending, challengesPending, criteriaChanged

local function captureLegacy(ending)
    local segment = legacySegment
    local compare = ending and segment and segment.first and not segment.invalid
    if not (buildPending or challengesPending or criteriaChanged or compare) or not samePlayer(current) then return end
    local c = Constants and Constants.LegacyConsts
    if not c then return end
    local db, at, updated = current.legacy, now(), false
    local mode, measuredMode = read(legacyMode, db)
    if not mode then return end
    if segment and segment.mode and segment.mode ~= mode then segment.invalid = true end
    if not db or db.mode ~= mode then db = { version = 1, mode = mode } end
    local firstScan = legacyOwner ~= current
    if buildPending then
        local earned = read(C_MajorFactions and C_MajorFactions.GetCurrentRenownLevel, c.LEGACY_REWARD_TRACK_FACTION_ID)
        if nonnegative(earned) and earned >= (db.earned or 0) then
            db.earned, db.earnedAt, updated = earned, at, true
        end
        local perks, spent, unspent, cap = read(legacyBuild, c, db)
        if perks then
            db.perks, db.spent, db.unspent, db.cap, db.buildAt = perks, spent, unspent, cap, at
            updated = true
        end
        buildPending = firstScan and not perks
    end
    local progress
    if challengesPending or criteriaChanged or compare then
        local rows, measured = read(legacyChallenges, c, db.challenges, segment)
        if rows then db.challenges, db.challengesAt, updated = rows, at, true end
        if segment and segment.owner == current and not segment.invalid and measuredMode and measured then
            if not segment.first then
                segment.first, segment.mode = measured, mode
            else
                local changes = legacyChanges(segment.last, measured, segment.other)
                if at < segment.at or not changes then
                    -- Do not count a recovery after a reset as new progress.
                    segment.invalid = true
                elseif ending then
                    if segment.first ~= segment.last then
                        changes = legacyChanges(segment.first, measured, segment.other)
                    end
                    if changes then progress = { mode = mode, changes = changes } end
                end
            end
            segment.last, segment.at = measured, at
        end
        challengesPending = firstScan and not rows
    end
    if updated then db.at, current.legacy = at, db end
    legacyOwner, criteriaChanged = current, nil
    return buildPending or challengesPending, progress
end

local function queueLegacy(build, challenges)
    if not (Constants and Constants.LegacyConsts) then return end
    buildPending, challengesPending = buildPending or build, challengesPending or challenges
    if legacyQueued or not (buildPending or challengesPending) or read(InCombatLockdown) then return end
    legacyQueued = true
    C_Timer.After(2, function()
        legacyQueued = nil
        -- Loading screens sometimes leave a section unavailable on the first
        -- read. Retry just that section once, then rely on game events.
        if captureLegacy() then queueLegacy() end
    end)
end

function atlas.beginLegacy()
    legacySegment = { owner = current, other = {} }
    if not (Constants and Constants.LegacyConsts) then return end
    -- Join the login scan. Re-enabling or returning from a loading screen
    -- needs a fresh baseline, even if the account planner is up to date.
    if legacyOwner == current and not read(InCombatLockdown) then
        challengesPending = true
        captureLegacy()
    else
        queueLegacy(false, true)
    end
end

function atlas.finishLegacy()
    local _, progress = captureLegacy(true)
    legacySegment = nil
    return progress
end

capture = function(withGear, withZone, settled)
    if not active then return end
    local player = profile(settled)
    if withZone then saveZone() end
    if settled then
        visit(current)
        trackXP()
        if withZone then atlas.sample() end
    end
    if not player then return end
    if settled and checkLook then
        checkLook = nil
        captureLook(player)
    end
    player.stats = stats()
    if withGear then return observeGear(player, settled) end
end

-- Coalesce bursts of stat events. Equipment changes are also read immediately
-- so an immediate reload after equipping gear keeps the new item.
local queued, refreshGear, refreshZone
local function later(withGear, withZone)
    refreshGear = refreshGear or withGear
    refreshZone = refreshZone or withZone
    if queued then return end
    queued = true
    C_Timer.After(0.5, function()
        queued = false
        local includeGear, includeZone = refreshGear, refreshZone
        refreshGear, refreshZone = false, false
        capture(includeGear, includeZone, true)
        if active and not current and loginRetries > 0 then
            loginRetries = loginRetries - 1
            later(true, true)
        elseif active and includeZone and (staleMapID or pendingInstance) and zoneRetries > 0 then
            zoneRetries = zoneRetries - 1
            later(false, true)
        end
    end)
end

local runEvents = {
    ENCOUNTER_START = true, ENCOUNTER_END = true, QUEST_TURNED_IN = true,
    PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true,
    GROUP_ROSTER_UPDATE = true, CHAT_MSG_LOOT = true, CHAT_MSG_SYSTEM = true,
}
for event in pairs(runEvents) do pcall(frame.RegisterEvent, frame, event) end
for event in pairs(legacyEvents) do pcall(frame.RegisterEvent, frame, event) end
for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "PLAYER_CAMPING", "PLAYER_QUITING", "LOGOUT_CANCEL", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED",
    "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE", "PLAYER_MONEY", "UNIT_NAME_UPDATE",
    "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_UPDATE_RESTING",
    "HEARTHSTONE_BOUND", "UPDATE_EXHAUSTION", "COMBAT_RATING_UPDATE",
    "TRANSMOGRIFY_SUCCESS", "TRANSMOG_DISPLAYED_OUTFIT_CHANGED", "TRANSMOGRIFY_CLOSE",
    "BARBER_SHOP_OPEN", "BARBER_SHOP_CLOSE", "BARBER_SHOP_COST_UPDATE",
    "BARBER_SHOP_FORCE_CUSTOMIZATIONS_UPDATE", "BARBER_SHOP_RESULT", "BARBER_SHOP_APPEARANCE_APPLIED",
}) do
    pcall(frame.RegisterEvent, frame, event)
end
for _, event in ipairs({
    "UNIT_STATS", "UNIT_DEFENSE", "UNIT_MAXHEALTH", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_LEVEL", "UNIT_INVENTORY_CHANGED",
}) do
    pcall(frame.RegisterUnitEvent, frame, event, "player")
end

frame:SetScript("OnEvent", function(_, event, arg, success, difficulty, size, result)
    if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        -- Unit and inventory APIs can already return empty data during teardown.
        if active then
            finishGear(false)
            visit(current)
            pauseRun()
            atlas.leave()
        end
        active, barber = false, nil
        if current then current.seen = now() end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        active, loginRetries = true, 2
        if event == "PLAYER_LOGIN" then checkLook = true end
        capture(true, true)
        if event == "PLAYER_ENTERING_WORLD" then atlas.enter(plain(success)) end
        later(true, true)
        if not current or legacyOwner ~= current then queueLegacy(true, true) end
    elseif not active then
        return
    elseif legacyEvents[event] then
        if event == "CRITERIA_UPDATE" then
            -- This fires on almost every kill. Refresh at the next save or
            -- Legacy update, without scheduling an achievement scan per kill.
            criteriaChanged = true
        elseif event == "RECEIVED_ACHIEVEMENT_LIST" then
            queueLegacy(false, true)
        else
            queueLegacy(true, event == "ACHIEVEMENT_EARNED" or event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
        end
    elseif runEvents[event] then
        if event == "PLAYER_DEAD" then atlas.sample("death") end
        if event == "QUEST_TURNED_IN" and positiveInteger(plain(arg)) then atlas.sample("quest", arg) end
        if event == "GROUP_ROSTER_UPDATE" then atlas.sample(nil, nil, true) end
        runEvent(event, plain(arg), plain(success), plain(result))
    elseif event == "UNIT_NAME_UPDATE" then
        local unit = plain(arg)
        if type(unit) == "string" and (unit:match("^party%d$") or unit:match("^raid%d+$")) then
            atlas.retryParty()
        end
    elseif event:find("^BARBER_SHOP_") then
        barberEvent(event, plain(arg))
    elseif event == "TRANSMOGRIFY_SUCCESS" or event == "TRANSMOG_DISPLAYED_OUTFIT_CHANGED"
        or event == "TRANSMOGRIFY_CLOSE" then
        if samePlayer(current) then capture(true) end
        later(true)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if plain(success) then resolveLoot(positiveInteger(plain(arg))) end
        if plain(success) and pendingItems[plain(arg)] then later(true) end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        if current and event == "PLAYER_EQUIPMENT_CHANGED" then
            local slot, equipped = positiveInteger(plain(arg)), plain(success)
            if slot and slot <= 19 then
                slotChanges[slot] = equipped == false and "remove" or (equipped and "equip" or "check")
            elseif not slot then
                for index in pairs(worn) do slotChanges[index] = slotChanges[index] or "check" end
            end
        end
        capture(true, event == "PLAYER_REGEN_ENABLED")
        later(true, event == "PLAYER_REGEN_ENABLED")
        if event == "PLAYER_REGEN_ENABLED" then
            atlas.retryParty()
            queueLegacy()
        end
    elseif event == "PLAYER_CAMPING" or event == "PLAYER_QUITING" then
        atlas.quitting(true)
        capture(false, true)
        finishGear(true)
        captureLegacy()
    elseif event == "LOGOUT_CANCEL" then
        atlas.quitting(false)
    elseif event == "PLAYER_LEVEL_UP" then
        atlas.xpChanged(true)
        local level = positiveInteger(plain(arg))
        advanceLevel(current, level)
        trackXP(level)
        later(false)
    elseif event == "UNIT_LEVEL" then
        profile()
        trackXP()
        later(false)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
        or event == "PLAYER_UPDATE_RESTING" then
        -- /reload may happen before the timer. Read now and retry after
        -- the map and instance APIs have had time to settle.
        saveZone(event == "ZONE_CHANGED_NEW_AREA")
        later(false, true)
    elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_MONEY"
        or event == "HEARTHSTONE_BOUND" or event == "UPDATE_EXHAUSTION" then
        if event == "PLAYER_XP_UPDATE" then
            atlas.xpChanged()
            trackXP()
        end
        profile()
    else
        later(event == "UNIT_INVENTORY_CHANGED")
    end
end)

-- From the repository root, run lua tests/addon_atlas.lua
local frame, queue, tick = {}, {}
function CreateFrame() return frame end
function frame:RegisterEvent() end
function frame:RegisterUnitEvent() end
function frame:SetScript(key, fn) self[key] = fn end
SlashCmdList = {}
C_Timer = {
    After = function(_, fn) queue[#queue + 1] = fn end,
    NewTicker = function(period, fn) assert(period == 3); tick = fn end,
}
local clock, level, guid = 1798294883, 41, "Player-Test"
local x, y, mode, secret = .3215, .2754, "foot", {}
local zone, id, gear = "Stranglethorn Vale", 1434, 217287
local map = {}
function map:GetXY() return x, y end
function issecretvalue(v) return v == secret end
function GetServerTime() return clock end
function UnitName() return "Rowan", "Tester" end
function UnitClass() return "Warlock", "WARLOCK" end
function UnitRace() return "Undead", "Scourge" end
function UnitLevel() return level end
function UnitXP() return 4006 end
function UnitXPMax() return 101000 end
function UnitGUID() return guid end
function GetRealmName() return "Example" end
function GetRealZoneText() return zone end
function GetSubZoneText() return "Camp" end
function IsInInstance() return mode == "instance" end
local roster, raid, rosterReads = {}, false, 0
local function member(unit)
    return roster[tonumber(unit:match("%d+$"))]
end
function GetNumGroupMembers()
    rosterReads = rosterReads + 1
    return (#roster == 0 or raid) and #roster or #roster + 1
end
function IsInGroup() return #roster > 0 end
function IsInRaid() return raid end
function UnitIsUnit(unit, target) return target == "player" and member(unit) == "self" end
function UnitIsPlayer(unit) return member(unit) ~= "npc" end
function UnitNameUnmodified(unit)
    if member(unit) == "restricted" then error("name unavailable") end
    return member(unit), "PrivateSurname"
end
function UnitIsGhost() return mode == "ghost" end
function UnitOnTaxi() return mode == "flight" end
function IsMounted() return mode == "mounted" end
function IsSwimming() return mode == "swim" end
function GetInventoryItemID(_, slot) if slot == 18 then return gear end end
function GetInstanceInfo() return "Test Instance", "party", 1, "", 5, 0, false, 43 end
C_Map = {
    GetBestMapForUnit = function() return id end,
    GetMapInfo = function(n) assert(n == id); return {mapType = 3, name = zone} end,
    GetPlayerMapPosition = function(n, unit) assert(n == id and unit == "player"); return map end,
}
C_QuestLog = {GetTitleForQuestID = function() return "Speaking with Nezzliok" end}

local function fire(event, ...)
    frame:OnEvent(event, ...)
    while #queue > 0 do table.remove(queue, 1)() end
end
local function login(reload)
    dofile(arg[0]:gsub("[^/\\]+$", "") .. "../SunderCore/SunderCore.lua")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", not reload, reload)
end
local function advance(seconds)
    clock = clock + (seconds or 3)
    tick()
end
local function last()
    local db = SunderCoreAtlasDB
    return db.points[(db.seq - 1) % 8192 + 1]
end

local output, messages = print, {}
function print(text) messages[#messages + 1] = text end
local function command(text)
    local start = #messages + 1
    SlashCmdList.SUNDERCORE(text)
    return table.concat(messages, "\n", start)
end

login(false)
local db = SunderCoreAtlasDB
local player = SunderCoreDB.characters["Rowan Tester"]
local first = last()
assert(db.name == player.name and db.guid == guid and db.realm == "Example" and db.generation == 1)
assert(first.gap and first.kind == "start" and first.x == 32.15 and first.y == 27.54 and first.mapID == id)
assert(first.seq == 1 and first.session == clock and first.level == 41)
assert(type(first.party) == "table" and next(first.party) == nil)
assert(SLASH_SUNDERCORE1 == "/sundercore" and SLASH_SUNDERCOREATLAS1 == "/scatlas")
local summary = command("")
assert(summary == "SunderCore • Rowan Tester (level 41) · /sundercore recent · /sundercore help")
assert(command("   ") == summary)
local status = command("status")
assert(status:find("/sundercore recent") and command("help"):find("recent"))
assert(command("recent"):find("Started in Stranglethorn Vale"))
do
    local original = player.journal
    player.journal = {}
    assert(command("recent"):find("No journal entries"))
    local rows = {
        {kind="level",level=42,zone="Stranglethorn Vale"},
        {kind="gear",item={itemID=277256},zone="Stranglethorn Vale"},
        {kind="zone",zone="Durotar"},{kind="zone",zone="The Barrens"},{kind="zone",zone="Mulgore"}
    }
    player.journal = rows
    local summary = command("  RECENT  ")
    assert(summary:find("level 42.*Item #277256.*Durotar → The Barrens → Mulgore"))
    rows[3].at, rows[5].at = 100, 200
    local previousDate = date
    date = function(_, at) return at == 100 and "Dec 25 22:30" or "Dec 27 08:10" end
    assert(command("recent"):find("Dec 25 22:30 – Dec 27 08:10 · Travel", 1, true))
    date = previousDate
    assert(select(2,summary:gsub("\n","")) == 2)
    assert(not command("recent 3"):find("level 42"))
    assert(command("recent 10"):find("level 42.*Entered Durotar.*Entered The Barrens.*Entered Mulgore"))
    assert(command("recent 1"):find("Mulgore") and not command("recent 1"):find("Durotar"))
    for _, bad in ipairs({"0","11","-1","1.5","10 now"}) do
        assert(command("recent "..bad):find("individual entries"))
    end
    assert(command("recent 11"):find("find level 42.*find run Uldaman"))
    rows[6]={kind="zone",zone="Thunder Bluff"}
    assert(command("recent"):find("+2 stops",1,true))
    rows[7]={kind="zone",zone="Shadowfang Keep",seconds=2279,
        run={left=3000,bosses={{won=false},{won=true}},deaths=2}}
    local run = command("recent")
    assert(run:find("Shadowfang Keep.*37m 59s inside.*1 boss defeated.*Your deaths 2"))
    assert(not run:find("Exit not recorded") and not run:find("level 42"))
    rows[7].run.left=nil
    assert(command("recent"):find("Exit not recorded"))
    assert(#rows==7 and rows[1].level==42 and original[1].kind=="start")
    player.journal = original
end
do
    local original, previousDate = player.journal, date
    local rows = {
        {kind="level",level=42,zone="Stranglethorn Vale",at=100},
        {kind="zone",zone="Uldaman",seconds=40,run={entered=200,left=240,groupSize=2}},
        {kind="zone",zone="Uldaman",seconds=5163,run={entered=300,left=7277,groupSize=5,
            bosses={{name="Ironaya",won=false},{name="Archaedas",won=true}}}},
        {kind="zone",zone="Uldaman",seconds=30,run={entered=8000,left=8040,
            bosses={{name="Ironaya",won=false}}}},
        {kind="zone",zone="Uldaman",seconds=90,run={entered=9000}},
        {kind="zone",zone="Uldaman",level=42}, -- Ordinary map sighting, not a visit.
        {kind="level",level=43,zone="Tanaris",at=9200},
    }
    for i = #rows + 1, 500 do rows[i] = {kind="zone",zone="Stop "..i,level=43} end
    player.journal = rows
    date = function(_, at) return "Date " .. at end
    assert(command("help"):find("/sundercore find level") and command("help"):find("/sundercore find run"))
    assert(not command("recent 10"):find("Uldaman"))
    assert(command("   FIND  Level  42  "):find("Date 100 · Reached level 42 · Stranglethorn Vale"))
    assert(command("find level"):find("Date 9200 · Reached level 43 · Tanaris"))
    assert(command("find level 41"):find("No matching level"))
    for _, bad in ipairs({"0", "42.5", "-1", "42 now"}) do
        assert(command("find level "..bad):find("find level 42"))
    end
    local visits = command("find RUN ULda")
    assert(select(2,visits:gsub("\n","")) == 2 and not visits:find("Date 200"))
    assert(visits:match("^[^\n]+"):find("Date 9000 · Uldaman · Exit not recorded · 1m 30s inside$"))
    assert(visits:find("Date 8000 · Uldaman · 0m 40s elapsed · 0m 30s inside · Ironaya attempted"))
    assert(visits:find("Date 300 · Uldaman · 1h 56m 17s elapsed · 1h 26m 03s inside · Archaedas defeated · Peak group 5"))
    assert(not rows[5].run.left and rows[5].seconds == 90 and #rows == 500)
    assert(command("find run"):find("find run Shadowfang"))
    for _, query in ipairs({"[", ".*", "Uldaman [", "Stop"}) do
        assert(command("find run "..query):find("No matching run"))
    end
    rows[500] = {kind="zone",zone="Uldaman Annex",run={}}
    assert(command("find run Ulda"):find("Multiple matches"))
    assert(command("find run uldaman")==visits)
    assert(command("find run Uldaman    Annex"):find("Time inside unknown"))
    rows[500].zone = "|Hplayer:Hidden|h"
    assert(command("find run Hidden"):find("No matching run"))
    date, player.journal = previousDate, original
    assert(command("find level"):find("No matching level") and command("find run Ulda"):find("No matching run"))
end
assert(command("  STATUS  ") == status)
assert(status:find("Rowan Tester") and status:find("level 41") and status:find("Journal 1/500"))
assert(status:find("Atlas on") and status:find("1/8192") and status:find("Farms unavailable"))
assert(command("farm"):find("Farms unavailable") and command("farms"):find("Enable SunderCore Farms"))
assert(command("legacy"):find("No progress recorded"))
assert(command("help"):find("/sundercore farms") and command("help"):find("/scfarms"))
assert(command("typo") == "SunderCore • Unknown command. Type /sundercore help.")
assert(command("atlas"):find("recording on") and last() == first)

-- Here reads the zone at command time, even with no optional Farms addon.
-- Leave the player's recorded position in Stranglethorn for these checks.
do
    local oldZone, oldID, realZone = zone, id, GetRealZoneText
    zone, id = "The Barrens", 1413
    local guides = command("  FaRmS   HERE  ")
    assert(guides == command("here") and guides:find("The Barrens"))
    assert(guides:find("Linen Cloth") and guides:find("Thorn Hill") and guides:find("Razormane Thornweaver"))
    assert(guides:find("Light Leather") and guides:find("Skinning") and guides:find("Sunscale Scytheclaw"))
    assert(not guides:find("Heavy Leather") and not guides:find("Farms unavailable"))
    level = 13
    local beginner = command("here")
    assert(beginner:find("Linen Cloth") and beginner:find("For later · Suggested 20+",1,true))
    level = 41
    zone, id = "Un’Goro Crater", 1449
    assert(command("here"):find("Rugged Leather") and command("here"):find("Thick Leather"))
    zone, id = "The Barrens", 1413
    assert(command("help"):find("farms here"))
    -- The portal and a border crossing can both leave the previous map readable.
    mode = "instance"
    local dungeon = command("here")
    assert(not dungeon:find("Light Leather") and not dungeon:find("Linen Cloth"))
    mode = "foot"
    GetRealZoneText = function() return "Thunder Bluff" end
    local city = command("here")
    assert(city:find("Thunder Bluff") and city:find("No field guides") and not city:find("Linen Cloth"))
    GetRealZoneText = realZone
    zone, id = secret, secret
    assert(command("farms here"):find("Zone unavailable"))
    zone, id = oldZone, oldID
    assert(player.zone == oldZone and player.mapID == oldID and #player.journal == 1 and last() == first)
end

-- SunderCore Farms can load later. Looking up status
-- must never invoke the handler or change a visit.
local requests = {}
ForeverFarmScout = {db = {}}
assert(command("status"):find("Farms unavailable"))
SlashCmdList.FOREVERFARMSCOUT = function(text) requests[#requests + 1] = text end
assert(command("status"):find("Farms idle"))
assert(command("") == summary and #requests == 0)
ForeverFarmScout.db.active = {}
assert(command(""):find("Farms recording"))
ForeverFarmScout.db.active.paused = true
assert(command(""):find("Farms paused") and #requests == 0)
command("farm")
command("  FaRmS   start Eastwind Shore  ")
command("farm price 123 1g25s")
assert(#requests == 3 and requests[1] == "" and requests[2] == "start Eastwind Shore")
assert(requests[3] == "price 123 1g25s" and ForeverFarmScout.db.active.paused)
do
    local farms = ForeverFarmScout.db
    local here = {zone=zone, mapID=id}
    local away = {zone="The Barrens", mapID=1413}
    farms.spots = {
        a={id="a",name="Renamed clearing",location=here},
        b={id="b",name="Faraway camp",location=away},
        c={id="c",name="Paused route",location=here},
        d={id="d",name="Excluded trail",location=here},
    }
    farms.sessions = {
        {id="1",spotID="a",name="Old clearing",location=here,endedAt=500},
        {id="2",spotID="a",name="Old clearing",location=here,endedAt=1000},
        {id="3",spotID="b",name="Faraway camp",location=away,endedAt=1500},
        {id="4",spotID="d",name="Excluded trail",location=here,endedAt=2000,excluded=true},
    }
    local active = {id="5",spotID="c",name="Paused route",location=here,paused=true,seconds=11}
    farms.active = active
    ForeverFarmScout.Recommendations = {Skinning=function() return false end}
    local result = command("farms here")
    assert(result:find("Heavy Leather") and select(2, result:gsub("Renamed clearing","")) == 1)
    assert(not result:find("Old clearing") and not result:find("Faraway camp") and not result:find("Paused route"))
    assert(not result:find("Excluded trail") and result:find("Skinning required · Missing"))
    assert(#farms.sessions == 4 and farms.sessions[1].name == "Old clearing" and farms.sessions[3].id == "3")
    for i = 6, 10 do
        local key = "spot-"..i
        farms.spots[key] = {id=key,name="Spot "..i,location=here}
        farms.sessions[#farms.sessions+1] = {id=tostring(i),spotID=key,location=here,endedAt=i*500}
    end
    local bounded = command("here")
    assert(bounded:find("Spot 10.*Spot 6") and not bounded:find("Renamed clearing"))
    assert(bounded:find("1 more saved spot · /scfarms history"))
    assert(#requests == 3 and farms.active == active and active.paused and active.seconds == 11)
end
ForeverFarmScout, SlashCmdList.FOREVERFARMSCOUT = nil, nil
advance()
assert(last() == first)
x = x + .005
advance()
assert(not last().gap and last().kind == "move" and last().mode == "foot")
for _, movement in ipairs({"mounted", "flight", "swim", "ghost", "foot"}) do
    mode = movement
    advance()
    assert(last().mode == mode)
end
for _, bad in ipairs({secret, 0/0, -1, 2}) do
    x = bad
    advance()
    assert(last().gap and not last().x and not last().y)
    x = .35
    advance()
    assert(last().gap and last().x == 35)
end
x, y = 0, 0
advance()
assert(last().gap and not last().x)
map = { x = .5, y = .6 }
advance()
assert(last().x == 50 and last().y == 60 and last().gap)
id = secret
advance()
assert(last().gap and last().kind == "move" and not last().x and not last().mapID)
id = 1434
advance()
assert(last().gap and last().kind == "move" and last().mapID == id)
map.x = .505
advance()
assert(not last().gap)
map.x = .9
advance()
assert(last().gap)
map.x = .905
advance(40)
assert(last().gap)
zone, id = "Durotar", 1411
fire("ZONE_CHANGED_NEW_AREA")
assert(last().gap and last().kind == "zone" and last().mapID == id)
assert(#player.journal == 2 and not player.journal[2].x and not player.atlas)
fire("PLAYER_LEVEL_UP", 42)
level = 42
assert(last().level == 42 and last().kind == "level")
gear = 277256
fire("PLAYER_EQUIPMENT_CHANGED", 18, true)
assert(last().kind == "gear" and last().itemID == gear)
assert(command("recent"):find("Entered Durotar.*Reached level 42.*Equipped Item #277256"))
fire("PLAYER_DEAD")
assert(last().kind == "death" and last().mode == "dead")
fire("QUEST_TURNED_IN", 585)
assert(last().questID == 585 and last().questTitle == "Speaking with Nezzliok")
assert(last().xp == 4006 and last().cap == 101000)
do
    -- Group changes are meaningful even while stationary. Ordinary ticks
    -- and a different order of the same membership add no more snapshots.
    roster = {"Zinnia", "Briar", "Briar"}
    fire("GROUP_ROSTER_UPDATE")
    local joined, reads = last(), rosterReads
    assert(joined.kind == "move" and table.concat(joined.party, ",") == "Briar,Zinnia")
    advance()
    assert(rosterReads == reads and last() == joined)
    roster = {"Briar", "Zinnia"}
    fire("GROUP_ROSTER_UPDATE")
    assert(last() == joined)
    for _, bad in ipairs({secret, "restricted", "npc", "|Hplayer:Hidden|h", "Name-Realm",
                          "Player-123-456", "Two Words", string.rep("X", 25)}) do
        roster = {"Aster", bad}
        fire("GROUP_ROSTER_UPDATE")
        assert(last() == joined)
    end
    roster = {"Aster", "Briar"}
    fire("UNIT_NAME_UPDATE", "target")
    assert(last() == joined)
    fire("UNIT_NAME_UPDATE", "party2")
    assert(table.concat(last().party, ",") == "Aster,Briar")
    roster, raid = {"Briar", "self", "Lark"}, true
    fire("GROUP_ROSTER_UPDATE")
    assert(table.concat(last().party, ",") == "Briar,Lark")
    roster, raid = {}, false
    fire("GROUP_ROSTER_UPDATE")
    assert(type(last().party) == "table" and next(last().party) == nil)
    local standard, unmodified = UnitName, UnitNameUnmodified
    UnitName, UnitNameUnmodified = function(unit)
        if unit == "player" then return standard(unit) end
        return member(unit), "PrivateSurname"
    end, nil
    roster = {"Briar"}
    fire("GROUP_ROSTER_UPDATE")
    assert(table.concat(last().party, ",") == "Briar")
    UnitName, UnitNameUnmodified = standard, unmodified
    local function private(value)
        if type(value) ~= "table" then return end
        for key, field in pairs(value) do
            assert(key ~= "party" and field ~= "Briar" and field ~= "PrivateSurname")
            private(field)
        end
    end
    private(SunderCoreDB)
end
fire("PLAYER_LEAVING_WORLD")
local saved = last()
assert(command("") == "SunderCore • Waiting for character data")
assert(saved.kind == "checkpoint")
advance()
fire("PLAYER_LOGOUT")
assert(saved == last())
login(true)
assert(last().kind == "resume" and last().gap and last().session == first.session)
assert(table.concat(last().party, ",") == "Briar")
fire("PLAYER_LEAVING_WORLD")
mode = "instance"
fire("PLAYER_ENTERING_WORLD", false, false)
assert(last().gap and not last().mapID and not last().x and last().session == first.session)
assert(last().instanceID == 43 and last().zone == "Test Instance")
mode = "foot"
fire("PLAYER_ENTERING_WORLD", false, false)
assert(last().mapID == id and last().gap)
fire("PLAYER_CAMPING")
fire("PLAYER_LOGOUT")
assert(last().kind == "stop")
advance()
login(false)
assert(last().session == clock and last().kind == "start")
assert(table.concat(last().party, ",") == "Briar")
SlashCmdList.SUNDERCOREATLAS("off")
local stopped = last()
local beforeDisable = rosterReads
roster = {"Lark"}
fire("GROUP_ROSTER_UPDATE")
advance()
login(true)
fire("PLAYER_DEAD")
assert(rosterReads == beforeDisable)
assert(last() == stopped and db.disabled)
assert(command("status"):find("Atlas off"))
assert(command(""):find("Atlas off") and not command(""):find("/8192"))
SlashCmdList.SUNDERCOREATLAS("on")
assert(last().kind == "start" and not db.disabled)
assert(table.concat(last().party, ",") == "Lark")
roster = {secret}
advance()
assert(command("AtLaS OFF"):find("recording off") and last().kind == "stop" and db.disabled)
advance()
assert(command("atlas on"):find("recording on") and last().kind == "start" and not db.disabled)
assert(last().party == nil)
roster = {"Lark"}
fire("PLAYER_REGEN_ENABLED")
assert(table.concat(last().party, ",") == "Lark")
roster = {}
fire("GROUP_ROSTER_UPDATE")
assert(next(last().party) == nil)
local beforeTicks = rosterReads
for i = 1, 8200 do map.x = .51 + (i % 2)*.003; advance() end
assert(rosterReads == beforeTicks and last().party == nil)
assert(#db.points == 8192 and last().seq == db.seq and db.seq > 8200)
assert(command("status"):find("8192/8192"))
local low = db.seq
for _, p in pairs(db.points) do low = math.min(p.seq, low) end
assert(low == db.seq - 8191)
fire("PLAYER_LOGOUT")
guid = "Player-New"
advance()
login(false)
assert(SunderCoreAtlasDB.guid == guid and SunderCoreAtlasDB.generation == 2 and last().seq == 1)
assert(last().session == clock and last().gap)

-- Forever may clear all three player APIs before /reload or logout.
do
    local oldXP, oldCap, oldLevel, oldCombat = UnitXP, UnitXPMax, UnitLevel, InCombatLockdown
    local xp, cap, shown, combat = 4200, 101000, level, false
    UnitXP = function() return xp end
    UnitXPMax = function() return cap end
    UnitLevel = function() return shown end
    InCombatLockdown = function() return combat end
    local function close(expected, kind)
        xp, cap, shown, combat = nil, nil, nil, false
        fire("PLAYER_LEAVING_WORLD")
        local ending = last()
        fire("PLAYER_LOGOUT")
        assert(last() == ending and ending.kind == (kind or "checkpoint"))
        assert(ending.xp == expected and ending.cap == (expected and 101000 or nil))
    end
    local function open()
        advance()
        xp, cap, shown = 4200, 101000, level
        login(false)
        assert(last().kind == "start" and last().xp == xp and last().cap == cap)
    end

    local still = last()
    combat = true
    fire("PLAYER_XP_UPDATE", "player")
    assert(last() == still)
    close(4200)

    open()
    still, xp = last(), 4500
    advance()
    assert(last() == still)
    close(4500)

    open()
    xp = 4700
    fire("PLAYER_CAMPING")
    close(4700, "stop")

    open()
    xp = 0
    fire("PLAYER_XP_UPDATE", "player")
    close(0)

    -- If only part of the live bar survives and it disagrees, don't guess.
    open()
    xp, cap, shown = 4500, 101000, nil
    fire("PLAYER_LEAVING_WORLD")
    assert(not last().xp and not last().cap)
    fire("PLAYER_LOGOUT")
    open()
    xp, cap, shown = 0, 0, 0
    fire("PLAYER_LEAVING_WORLD")
    assert(last().xp == 4200 and last().cap == 101000)
    fire("PLAYER_LOGOUT")

    -- Unreadable changes invalidate the endpoint, even with a saved profile.
    for _, bad in ipairs({secret, -1, 101001, "4200"}) do
        open()
        xp = bad
        fire("PLAYER_XP_UPDATE", "player")
        close(nil)
    end
    open()
    shown = level + 1
    fire("PLAYER_XP_UPDATE", "player")
    close(nil)
    level = level + 1
    open()
    fire("PLAYER_LEVEL_UP", level + 1)
    close(nil)
    level = level + 1

    open()
    SlashCmdList.SUNDERCOREATLAS("off")
    advance()
    xp, cap = nil, nil
    SlashCmdList.SUNDERCOREATLAS("on")
    assert(last().kind == "start" and not last().xp)
    close(nil)
    UnitXP, UnitXPMax, UnitLevel, InCombatLockdown = oldXP, oldCap, oldLevel, oldCombat
    advance()
    login(false)
end

-- Simulate rolling back from a newer recorder. The account journal still
-- works, while no login, event, slash command or logout can replace the ring.
fire("PLAYER_LOGOUT")
local point = {x = 17, y = 53}
local future = {version = 2, seq = 1, points = {point}, disabled = true}
SunderCoreAtlasDB = future
messages = {}
login(false)
advance()
fire("PLAYER_DEAD")
assert(#messages == 1 and messages[1]:find("Unknown save version"))
assert(command(""):find("Atlas unavailable"))
assert(command("atlas on"):find("unavailable"))
SlashCmdList.SUNDERCOREATLAS("off")
level = level + 1
fire("PLAYER_LEVEL_UP", level)
assert(SunderCoreDB.characters["Rowan Tester"].level == level)
fire("PLAYER_LOGOUT")
assert(SunderCoreAtlasDB == future and future.version == 2 and future.seq == 1 and future.disabled)
assert(future.points[1] == point and #future.points == 1 and not future.guid and not future.realm)

-- Legacy comparisons are local to a measured recording segment. The timer
-- fixture drains the login scan before entering the world on purpose.
do
    SunderCoreAtlasDB, guid = nil, "Player-Recorder"
    local scans, amount, target, label, criterion = 0, 3, 20, "Find relics", 125
    local hardcore, objective, earned, other, already = false, false, false, false, false
    Constants = { LegacyConsts = { LEGACY_POINTS_TRAIT_CURRENCY_ID = 44 } }
    C_GameRules = { IsHardcoreActive = function() return hardcore end }
    C_Traits = { GetTraitCurrencyForAchievement = function(currency, achievement)
        assert(currency == 44)
        return achievement == 705 and 0 or 2
    end }
    function GetCategoryList() scans = scans + 1; return { 1 } end
    function GetCategoryInfo() return "Exploration" end
    function GetCategoryNumAchievements() return 5 end
    function GetAchievementInfo(_, i)
        local mine = (i == 2 and earned) or (i == 3 and already) or (i == 5 and earned)
        local done = i == 3 or (i == 4 and other) or mine
        return 700 + i, "Trial " .. i, 99, done, nil, nil, nil, "Description", nil, nil, nil, nil, mine
    end
    function GetAchievementNumCriteria(n) return n == 701 and 2 or n == 702 and 1 or 0 end
    function GetAchievementCriteriaInfo(n, index)
        if n == 702 then return "Visit the camp", 1, earned end
        if index == 2 then return "", 1, objective end
        return label, 1, false, amount, target, nil, 1, 100, nil, criterion
    end
    advance()
    login(false)
    local start, before = last(), scans
    local account = SunderCoreDB.characters["Rowan Tester"].legacy
    assert(start.kind == "start" and not start.legacy and account.challenges[701].steps[1].have == 3)
    amount, objective, earned, already, other = 5, true, true, true, true
    for i = 1, 50 do fire("CRITERIA_UPDATE") end
    advance()
    assert(scans == before and not last().legacy)
    fire("ACHIEVEMENT_EARNED")
    assert(scans == before + 1 and not account.challenges[702].steps)
    amount = 7 -- Final read is fresh even when no more events arrive.
    fire("PLAYER_LEAVING_WORLD")
    local checkpoint = last()
    local changes = checkpoint.legacy.changes
    assert(checkpoint.kind == "checkpoint" and checkpoint.legacy.mode == "normal")
    local row = changes[701]
    assert(row.name == "Trial 1" and not row.completed and row.points == 2 and not row.description)
    local step = row.steps[1]
    assert(step.before == 3 and step.after == 7 and step.need == 20 and step.text == label)
    assert(row.steps[2].before == 0 and row.steps[2].after == 1 and row.steps[2].need == 1)
    assert(row.steps[2].text == "Objective 2")
    assert(changes[702].completed and changes[702].steps[1].after == 1)
    assert(not changes[703] and not changes[704] and not changes[705])
    assert(account.challenges[701].steps[1].have == 7 and not account.changes and not start.legacy)
    fire("PLAYER_LOGOUT")
    assert(last() == checkpoint)

    -- Do not bill an unobserved increase during reload to the resumed segment.
    advance()
    amount = 8
    login(true)
    assert(last().kind == "resume" and last().session == start.session and not last().legacy)
    advance()
    fire("PLAYER_LEAVING_WORLD")
    assert(next(last().legacy.changes) == nil and changes[701].steps[1].after == 7)
    fire("PLAYER_ENTERING_WORLD", false, false)
    advance()
    amount = 9
    command("atlas off")
    assert(last().kind == "stop" and last().legacy.changes[701].steps[1].before == 8)
    local stopped = last()
    amount = 13
    fire("RECEIVED_ACHIEVEMENT_LIST")
    advance()
    assert(last() == stopped and stopped.legacy.changes[701].steps[1].after == 9)
    command("atlas on")
    advance()
    amount = 15
    fire("CRITERIA_UPDATE")
    fire("PLAYER_CAMPING")
    fire("PLAYER_LOGOUT")
    step = last().legacy.changes[701].steps[1]
    assert(last().kind == "stop" and step.before == 13 and step.after == 15)

    local function unmeasured(change)
        advance()
        login(false)
        advance()
        change()
        fire("CRITERIA_UPDATE")
        fire("PLAYER_LOGOUT")
        assert(last().kind == "checkpoint" and last().legacy == nil)
    end
    amount = secret
    unmeasured(function() amount = 16 end) -- Only one readable endpoint.
    unmeasured(function() amount = secret end) -- Never use the planner's saved counters.
    amount = 16
    unmeasured(function() amount, target = 17, 25 end)
    unmeasured(function() amount, label = 18, "Different objective" end)
    unmeasured(function() amount, criterion = 19, 126 end)
    unmeasured(function()
        amount = 2
        fire("RECEIVED_ACHIEVEMENT_LIST")
        amount = 19 -- A reset followed by recovery must not appear as a gain.
    end)
    unmeasured(function() hardcore = true end)
    unmeasured(function() guid = "Player-Other" end)
    guid = "Player-Recorder"
    advance()
    login(false)
    amount = 20
    fire("PLAYER_LOGOUT")
    assert(last().legacy.mode == "hardcore" and last().legacy.changes[701].steps[1].before == 19)
    C_GameRules = nil
    unmeasured(function() amount = 21 end)
    assert(SunderCoreDB.characters["Rowan Tester"].legacy.mode == "hardcore")

    -- An oversized delta is unavailable rather than a misleading partial count.
    C_GameRules = { IsHardcoreActive = function() return true end }
    objective = false
    function GetAchievementNumCriteria(n) return n == 701 and 129 or 0 end
    function GetAchievementCriteriaInfo(_, i) return "Objective " .. i, 1, objective end
    unmeasured(function() objective = true end)
end
print = output
print("SunderCore Atlas recorder tests passed")

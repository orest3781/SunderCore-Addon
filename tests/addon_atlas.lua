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
assert(SLASH_SUNDERCORE1 == "/sundercore" and SLASH_SUNDERCOREATLAS1 == "/scatlas")
local status = command("")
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
assert(command("  STATUS  ") == status)
assert(status:find("Rowan Tester") and status:find("level 41") and status:find("Journal 1/500"))
assert(status:find("Atlas on") and status:find("1/8192") and status:find("Farms unavailable"))
assert(command("farm"):find("Farms unavailable") and command("farms"):find("Enable SunderCore Farms"))
assert(command("legacy"):find("No progress recorded"))
assert(command("help"):find("/sundercore farms") and command("help"):find("/scfarms"))
assert(command("typo") == command("help"))
assert(command("atlas"):find("recording on") and last() == first)

-- SunderCore Farms can load later. Looking up status
-- must never invoke the handler or change a visit.
local requests = {}
ForeverFarmScout = {db = {}}
assert(command("status"):find("Farms unavailable"))
SlashCmdList.FOREVERFARMSCOUT = function(text) requests[#requests + 1] = text end
assert(command("status"):find("Farms idle"))
ForeverFarmScout.db.active = {}
assert(command(""):find("Farms recording"))
ForeverFarmScout.db.active.paused = true
assert(command(""):find("Farms paused") and #requests == 0)
command("farm")
command("  FaRmS   start Eastwind Shore  ")
command("farm price 123 1g25s")
assert(#requests == 3 and requests[1] == "" and requests[2] == "start Eastwind Shore")
assert(requests[3] == "price 123 1g25s" and ForeverFarmScout.db.active.paused)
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
fire("PLAYER_LEAVING_WORLD")
local saved = last()
assert(saved.kind == "checkpoint")
advance()
fire("PLAYER_LOGOUT")
assert(saved == last())
login(true)
assert(last().kind == "resume" and last().gap and last().session == first.session)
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
SlashCmdList.SUNDERCOREATLAS("off")
local stopped = last()
advance()
login(true)
fire("PLAYER_DEAD")
assert(last() == stopped and db.disabled)
assert(command("status"):find("Atlas off"))
SlashCmdList.SUNDERCOREATLAS("on")
assert(last().kind == "start" and not db.disabled)
advance()
assert(command("AtLaS OFF"):find("recording off") and last().kind == "stop" and db.disabled)
advance()
assert(command("atlas on"):find("recording on") and last().kind == "start" and not db.disabled)
for i = 1, 8200 do map.x = .51 + (i % 2)*.003; advance() end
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
print = output
print("SunderCore Atlas recorder tests passed")

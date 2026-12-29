-- Same base ID, different suffixes. The only saves in this test live in memory.
local path = (arg[0]:match("^(.*[/\\])") or "").."Gold/"
local now,market = 1700000000,"Horde - Normal"
local ns,lines={},{}
GetServerTime=function()return now end
TSM_API={GetItemName=function()return "Base Sword" end,GetCustomPriceValue=function()return 850 end}
assert(loadfile(path.."Market.lua"))("SundercoreGold",ns)
ns.market=function()return market end
ns.say=function(s)lines[#lines+1]=s end
ns.position=function()return {known=true,held=1,listed=2} end
local function reload() assert(loadfile(path.."Watch.lua"))("SundercoreGold",ns) end
reload()
local function run(args,...)
    lines={}
    ns.watch(args)
    local text=table.concat(lines,"\n")
    for _,s in ipairs({...}) do assert(text:find(s,1,true),args.." missing "..s.." in "..text) end
    return text
end
local function sword(suffix,instance,name,bonus)
    return "|cff0070dd|Hitem:123:0:0:0:0:0:"..suffix..":"..instance..":60:0:0:0:"..(bonus or "0").."|h[Sword of "..name.."]|h|r"
end
local owl=sword(-5,11,"the Owl")
local bear=sword(6,22,"the Bear")
run("","No watches")
assert(not SundercoreGoldWatchDB)
local start=now
assert(ns.watchAge(start,start+3599)=="under 1 hour")
assert(ns.watchAge(start,start+3600)=="1 hour")
assert(ns.watchAge(start,start+48*3600)=="2 days")
run(owl,"#1 Sword of the Owl","suffix -5","under 1 hour watched")
now=start-5
run("","under 1 hour watched")
now=start+3599
run("","under 1 hour watched")
now=start+3600
run(owl,"Already watching","|  1 hour watched")
now=start+7199
run("","|  1 hour watched")
now=start+7200
run("add "..bear,"#2 Sword of the Bear","suffix 6","under 1 hour watched")
reload()
run("list","suffix -5)  |  2 hours watched","suffix 6)  |  under 1 hour watched")
now=start+86399
run("","suffix -5)  |  23 hours watched","suffix 6)  |  21 hours watched")
now=start+86400
run("list","suffix -5)  |  1 day watched","suffix 6)  |  22 hours watched")
now=start+2*86400+30
reload()
run(sword(-5,44,"the Owl"),"Already watching","2 days watched")
run("i:123:6","Already watching","#2")
run("123","#3 Base Sword","base ID only")
run("list","ALL variants","base held 1, listed 2, min 850c","suffix -5","suffix 6","base ID only")
run("remove 123","Removed #3")
run("remove 123","No exact watch")
run("remove "..bear,"Removed #2","1 day watched")
assert(not run("","#1"):find("the Bear",1,true))
run("remove #1","Removed #1")
run("","No watches")
run(sword(0,4,"Elements","2:42:16"),"bonus 16/42")
run(sword(0,11,"Elements","2:16:42"),"Already watching")
for i=1,6 do run(tostring(i),"Watching") end
run("","Next /sgold watch list 2")
run("list 2","watches 2/2")
run("list 3","Choose a watch page")
market="Alliance - Normal"
run("","No watches")
run("remove #4","No exact watch")
market="Horde - Normal"
ns.position=function()return {known=false} end
TSM_API.GetCustomPriceValue=function()error("unavailable")end
run("","#4","stock unknown, min n/a")
market=nil
run("remove #4","market unknown")
market="Horde - Normal"
run("","#4")
SundercoreGoldWatchDB={version=2}
run("123","No changes")
assert(SundercoreGoldWatchDB.version==2)
print("Watchlist identity, timing, stock, pagination, scope and removal passed")

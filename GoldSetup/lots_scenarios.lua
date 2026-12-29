-- Run from the setup folder's parent. Simulates reloads with no disk saves.
local root=(arg[1] or (arg[0]:match("^(.*[/\\])") or "").."Gold").."/"
local market,player="Horde - Normal","Rowan"
local count,profile=5,"Sundercore Gold"
local log={}
TSM_API={
    GetActiveProfile=function()return profile end,
    GetAuctionQuantity=function()return count end,
}
local function load()
    local ns={profile="Sundercore Gold"}
    for _,f in ipairs({"Market","Check","Lots"}) do
        assert(loadfile(root..f..".lua"))("SundercoreGold",ns)
    end
    ns.market=function() return market,player end
    ns.say=function(line) log[#log+1]=line end
    ns.closeDashboard=function() log[#log+1]="Closed" end
    return ns
end
local ns=load()
local function state(id)
    return ns.lotState(market,player,id or 2772,count,ns.ownedAuctions())
end
local function command(cmd,args,want)
    log={}
    ns.lotCommand(cmd,args)
    local out=table.concat(log,"\n")
    assert(out:find(want,1,true),out)
    return out
end
local function valid()
    return assert(ns.relist("3","21s","90c",850,700,1300,5))
end
command("lots","","No remembered lots")
local draft=state()
count=2
assert(not ns.saveLot(draft,valid()))
count=5
profile="Default"
assert(not ns.saveLot(draft,valid()))
profile="Sundercore Gold"
player="Pocket"
assert(not ns.saveLot(draft,valid()))
player="Rowan"
assert(SundercoreGoldLots==nil)
assert(ns.saveLot(draft,valid()))
assert(draft.saved.qty==3)
ns=load()
assert(state().saved.cost==2100 and state().saved.lost==90)
assert(ns.money(ns.lotMoney(100000000000))==100000000000)
for _,value in ipairs({0,1,11,99,100,101,123454321,99999999999}) do
    assert(ns.money(ns.lotMoney(value))==value)
end
player="Pocket"
assert(not state().saved)
command("forget","2772","No remembered lot")
player="Rowan"
local original=state()
count=4
assert(not ns.saveLot(original,valid()))
count=5
assert(state().saved.review)
assert(ns.saveLot(state(),valid()))
assert(not state().saved.review)
C_AuctionHouse={GetNumOwnedAuctions=function()return 1 end,
    GetOwnedAuctionInfo=function() return {auctionID=845,quantity=5,status=0,itemKey={itemID=2772}} end}
assert(state().saved.review) -- stronger ID information has become available
assert(ns.saveLot(state(),valid()))
assert(not state().saved.review)
C_AuctionHouse.GetOwnedAuctionInfo=function() error("Unavailable") end
assert(state().saved.review)
C_AuctionHouse=nil
count=0
command("lots","","3 units, cost 2100c, lost deposits 90c")
command("forget","2772 extra","Use /sgold forget")
command("forget","|Hitem:2772|h[Iron Ore]|h","Forgot")
assert(not state().saved)
count=5
for id=1,9 do assert(ns.saveLot(state(id),valid())) end
command("lots","1","1/2")
command("lots","2","(9)")
command("lots","3","Use /sgold lots")
local foreign={version=99}
SundercoreGoldLots=foreign
assert(state().error and not ns.saveLot(state(),valid()))
command("forget","2772","Unrecognized")
assert(SundercoreGoldLots==foreign and foreign.entries==nil)
print("Remembered lot validation, ownership, reload, missing IDs, paging and cleanup passed")

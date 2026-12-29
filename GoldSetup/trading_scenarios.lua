-- Offline command integration. Run from the repository root with lua55 -E GoldSetup/trading_scenarios.lua
-- An optional directory argument runs the same checks against the installed addon.
local root = (arg[1] or (arg[0]:match("^(.*[/\\])") or "").."Gold").."/"
local output,login,lines = print,nil,{}
print=function(s) lines[#lines+1]=s end
SlashCmdList = {}
CreateFrame=function() return {
    SetScript=function(_,event,f) assert(event=="OnEvent") login=f end,
    RegisterEvent=function() end
} end
C_Timer={After=function(_,fn)fn()end}
UnitFactionGroup=function()return "Horde" end
GetServerTime=function()return 1700000000 end
local current = "Seller Tester - Normal"
local target = "Sundercore Gold"
local key = "p@"..target.."@userData@"
local profile = target
local roster={"Seller Tester - Horde - Normal","Pouch - Horde - Normal","Pouch - Alliance - Normal","Pouch - Horde - Hardcore"}
local sources={bank=true,alts=true,auctions=true,guild=false}
local buy={restockQuantity="5",restockSources=sources,maxPrice="ifgte(dbregionsalerate,0.25,9s)"}
local sell={postCap="5",keepQuantity="0",aboveMax="normalPrice"}
local rules={Shopping={buy=buy},Sniper={buy={belowPrice="7s"}},Auctioning={sell=sell}}
local group = "04 Deals"..string.char(96).."Ore"
TradeSkillMasterDB={
    _scopeKeys={sync=roster},_currentProfile={[current]=target},
    ["g@ @internalData@lastCharacter"]=current,
    [key.."items"]={["i:2772"]=group},
    [key.."groups"]={[group]={Shopping={"buy"},Sniper={"buy"},Auctioning={"sell"}}},
    [key.."operations"]=rules,
}
local saved = {version=1,previous={[current]="Default"},enabled=false}
SundercoreGoldDB=saved
local quotes={dbminbuyout=1200,shoppingopmax=900,sniperopmax=700,auctioningopmin=950,
              auctioningopmax=1600,auctioningopnormal=1300,["dbregionsalerate * 1000 + 1"]=251}
local auction,missing,ownListed=0,false,0
TSM_API={
    GetActiveProfile=function() return profile end,
    GetItemName=function(s) return ({["i:2592"]="Wool",["i:2772"]="Iron Ore"})[s] end,
    GetCustomPriceValue=function(s,i) return quotes[s] end,
    FormatMoneyString=function(v) return v.."c" end,
    GetPlayerTotals=function() return 1,2,3,4 end,
    GetBagQuantity=function(i,who) return i=="i:2772" and not who and 1 or 0 end,
    GetBankQuantity=function(i,who,fr)
        if missing and who=="Pouch" then error("data unavailable") end
        if i=="i:2772" and who=="Pouch" and fr=="Horde - Normal" then return 1 end
        return 0
    end,
    GetMailQuantity=function(i,who) return i=="i:2772" and not who and 1 or 0 end,
    GetAuctionQuantity=function(i,who,fr)
        assert(who~="Seller Tester","do not read the current character twice")
        if not who and i=="i:2772" then return ownListed end
        if who=="Pouch" then
            if fr=="Alliance - Normal" then return 7 end
            if fr=="Horde - Hardcore" then return 4 end
            return i=="i:2592" and 20 or auction
        end
        return 0
    end,
}
local ui=dofile((arg[0]:match("^(.*[/\\])") or "").."dashboard_mock.lua")
local ns={}
for name in io.lines(root.."SundercoreGold.toc") do
    if name:match("%.lua$") then assert(loadfile(root..name))("SundercoreGold",ns) end
end
login()
local function run(msg,...)
    lines={}
    SlashCmdList.SUNDERCOREGOLD(msg)
    local text=table.concat(lines,"\n")
    assert(not text:find("Check setup",1,true),text)
    for _,snippet in ipairs({...}) do assert(text:find(snippet,1,true),msg.." missing "..snippet.."\n"..text) end
    return text
end
local link="|cff0070dd|Hitem:2772:0:0:0:0:0:-123:44:0|h[Iron Ore of Testing]|h|r"
local id,rest,raw=ns.parseItem(link.." 20 1g60s")
assert(id==2772 and rest=="20 1g60s" and raw==link)
run("prices "..link,"Base ID 2772","Prices cover all variants")
run("watch "..link,"#1 Iron Ore of Testing","suffix -123")
run("watch","ALL variants","under 1 hour watched")
run("craft 2997 1 2772:1 2320:2@20c","Buy 2 x item 2320","Subtracting 40c","Raw 1140c vs crafted 1100c","Raw ahead by 40c")
run("plan","Horde - Normal","Wool (2592)  Held 0 (0 you + 0 alts), listed 20 (0 you + 20 alts)")
run("stock 2592","Pouch  [Horde - Normal]  0 / 0 / 0 / 20","Other market, excluded  |  Pouch  [Alliance - Normal]  0 / 0 / 0 / 7",
   "Other market, excluded  |  Pouch  [Horde - Hardcore]  0 / 0 / 0 / 4")
run("deals","above Shopping max","held 3","room 2")
quotes.dbminbuyout=800
run("deals ready","1 ready","held 3","room 2","break-even 843c")
local function visible(...)
    local text=ui.text()
    for _,part in ipairs({...}) do assert(text:find(part,1,true),part.." missing from "..text) end
    assert(#lines==0,"Unexpected dashboard chat")
end
UIParent:SetSize(640,400)
assert(run("dashboard")=="")
visible("Horde - Normal","Free 1    Held 3    Listed 0","1 ready",
    "Iron Ore (2772) | 1 | 3 | 0 | 2 | 800c | 843c | Ready")
ui.hover(1)
visible("Shopping","2 you + 1 alts") -- held includes the player's mail
ui.click("Listed")
visible("No matching items")
ui.click("Free")
visible("Iron Ore (2772)")
ui.click("Ready")
visible("843c")
auction=2
ui.click("Refresh")
visible("0 ready","No matching items")
ui.click("Listed")
visible("Iron Ore (2772) | 1 | 3 | 2 | 0 | 800c | 0 | 1s50c below floor")
assert(not pcall(ui.relist,1)) -- two units listed by an alt
sell.keepQuantity="1"
ui.click("Refresh")
visible("Free 0","Iron Ore (2772) | 0 | 3 | 2","Reserved")
sell.keepQuantity="0"
auction=0
do
    local clock=1700000000
    GetServerTime=function()return clock end
    ownListed,quotes.dbminbuyout,quotes.auctioningopmin=5,1350,690
    ui.click("Refresh")
    visible("5/5 listed","Refreshed just now","TSM scan age unknown")
    ui.hover(1)
    visible("Posting cap full")
    ui.relist(1)
    visible("Relist estimate","Enter total cost")
    ui.input("cost","30s")
    ui.input("lost","1s")
    visible("Break-even each  653c","Projected profit  3312c","Within range")
    ui.input("qty","6")
    visible("only 5 listed")
    assert(not ui.text():find("Projected profit",1,true))
    ui.input("qty","5")
    clock,quotes.dbminbuyout=clock+179,540
    ui.tick(179)
    visible("Refreshed 2 min ago","Buyout each  1350c")
    assert(not ui.text():find("Stale",1,true))
    clock=clock+1
    ui.tick(1)
    visible("Stale","Refreshed 3 min ago")
    ui.click("Refresh")
    visible("Refreshed just now","Buyout each  540c","Floor  690c","Below floor","Projected profit  -535c")
    assert(not ui.text():find("Stale",1,true) and not ui.text():find("OVER by",1,true))
    quotes.dbminbuyout=nil
    ui.click("Refresh")
    visible("Break-even each  653c","Projected profit  unknown","No cached buyout")
    quotes.dbminbuyout=710
    ui.click("Refresh")
    visible("Within range","Projected profit  272c")
    ui.click("Back to Listed")
    ui.relist(1)
    visible("Enter total cost")
    ownListed,auction=0,5
    ui.click("Refresh")
    visible("no longer confirmed","5/5 listed")
    assert(not pcall(ui.relist,1))
    ui.click("Free")
    visible("5/5 listed")
    quotes.dbminbuyout,quotes.auctioningopmin,auction=696,731,0
    ui.click("Refresh")
    visible("35c below floor")
    ui.hover(1)
    visible("731c floor")
    quotes.dbminbuyout=885
    ui.click("Refresh")
    visible("885c | 885c | Post 1")
    quotes.dbminbuyout=1700
    ui.click("Refresh")
    visible("1700c | 1300c | Post 1")
    ui.hover(1)
    visible("Above max 1600c. Reset to 1300c")
    quotes.auctioningopmin,quotes.dbminbuyout=950,800
end
ui.click("Close")
assert(not ui.isOpen())
-- Remembered costs are opt-in, scoped to one player's item and market. Drive
-- the actual calculator buttons and fields rather than reading save internals.
do
    local function open()
        assert(run("dashboard listed")=="")
        ui.relist(1)
        visible("Relist estimate")
    end
    local function reopen()
        ui.click("Back to Listed")
        ui.relist(1)
    end
    local function enter(qty,cost,lost)
        ui.input("qty",tostring(qty))
        ui.input("cost",cost)
        ui.input("lost",lost)
    end
    local function fields(qty,cost,lost)
        assert(tonumber(ui.value("qty"))==qty,"Wrong saved lot quantity")
        assert(ns.money(ui.value("cost"))==cost,"Wrong saved lot cost")
        assert(ns.money(ui.value("lost"))==lost,"Wrong saved lost deposits")
    end
    local function noProfit()
        assert(not ui.text():find("Projected profit",1,true),"Unconfirmed profit shown")
    end
    local function blank()
        assert(ui.value("cost")=="","Unexpected remembered cost")
        noProfit()
    end
    local function invalidClick(button)
        -- A hidden or disabled action is fine. Never swallow handler errors.
        local ok,err=pcall(ui.click,button)
        assert(ok or tostring(err):find("Missing button "..button,1,true),err)
        noProfit()
    end

    ownListed,quotes.dbminbuyout=5,1200
    open()
    blank()
    enter(3,"18s","40c")
    visible("Projected profit  1580c")
    reopen()
    blank() -- calculating alone must never opt in
    enter(3,"invalid","40c")
    invalidClick("Remember This Lot")
    reopen()
    blank()
    enter(3,"18s","40c")
    ui.click("Remember This Lot")
    ui.click("Close")
    open()
    fields(3,1800,40)
    visible("Projected profit  1580c")

    -- A quote change affects profit, not the saved inputs. Listings by an
    -- alt must not invalidate the lot when the player's own total is steady.
    quotes.dbminbuyout=1100
    ui.click("Refresh")
    fields(3,1800,40)
    visible("Projected profit  1295c")
    auction=1
    ui.click("Refresh")
    visible("Projected profit  1295c")
    enter(2,"13s","1s")
    ui.click("Refresh")
    reopen()
    fields(3,1800,40)
    enter(2,"13s","bad")
    invalidClick("Update Lot")
    reopen()
    fields(3,1800,40)
    enter(2,"13s","1s")
    ui.click("Update Lot")
    reopen()
    fields(2,1300,100)
    visible("Projected profit  690c")

    -- Keep the market total fixed at six. The player's own total drops
    -- from five to four, even though the two-unit lot would still fit.
    ownListed,auction=4,2
    ui.click("Refresh")
    noProfit()
    reopen()
    fields(2,1300,100)
    noProfit()
    ui.input("qty","5")
    invalidClick("Confirm Lot")
    reopen()
    fields(2,1300,100)
    noProfit()
    ui.click("Confirm Lot")
    visible("Projected profit  690c")
    reopen()
    fields(2,1300,100)
    visible("Projected profit  690c")
    ui.click("Close")

    -- WoW switches per-character saved variables when the player logs in.
    local charKey="g@ @internalData@lastCharacter"
    local sellerLots=SundercoreGoldLots
    assert(sellerLots,"Explicit save did not persist a character lot")
    TradeSkillMasterDB[charKey]="Other Tester - Normal"
    TradeSkillMasterDB._scopeKeys.sync={"Other Tester - Horde - Normal"}
    SundercoreGoldLots=nil
    open()
    blank()
    enter(2,"8s","0")
    ui.click("Remember This Lot")
    reopen()
    fields(2,800,0)
    ui.click("Close")
    SundercoreGoldLots=sellerLots
    TradeSkillMasterDB[charKey]=current
    local faction=UnitFactionGroup
    UnitFactionGroup=function()return "Alliance" end
    TradeSkillMasterDB._scopeKeys.sync={"Seller Tester - Alliance - Normal"}
    open()
    blank()
    ui.click("Close")
    UnitFactionGroup=faction
    TradeSkillMasterDB._scopeKeys.sync=roster

    -- An alt-only listing has no relist button. A different base item
    -- with the same quantity cannot inherit the original item's costs.
    ownListed,auction=0,4
    assert(run("dashboard listed")=="")
    assert(not pcall(ui.relist,1))
    ui.click("Close")
    local getAuctions=TSM_API.GetAuctionQuantity
    auction=0
    TradeSkillMasterDB[key.."items"]["i:3858"]=group
    TSM_API.GetAuctionQuantity=function(i,who,fr)
        if i=="i:3858" and not who then return 4 end
        return getAuctions(i,who,fr)
    end
    open()
    visible("3858")
    blank()
    ui.click("Close")
    TSM_API.GetAuctionQuantity=getAuctions
    TradeSkillMasterDB[key.."items"]["i:3858"]=nil
    ownListed=4
    open()
    fields(2,1300,100)
    noProfit() -- observing zero, then four again, still requires review
    ui.click("Confirm Lot")
    visible("Projected profit  690c")
    ui.click("Forget Lot")
    reopen()
    blank()
    ui.click("Close")

    -- If the owner cache has complete IDs, replacing a stack of the same
    -- size matters. Reordered, completed or unrelated auctions do not.
    local previousAH=C_AuctionHouse
    local function listing(id,item,qty,status)
        return {auctionID=id,itemKey={itemID=item},quantity=qty,status=status}
    end
    local lots={listing(1001,2772,2,0),listing(1002,2772,2,0),
        listing(1003,2772,10,1),listing(1004,3858,3,0)}
    C_AuctionHouse={
        GetNumOwnedAuctions=function() return #lots end,
        GetOwnedAuctionInfo=function(i) return lots[i] end,
    }
    open()
    enter(2,"13s","1s")
    ui.click("Remember This Lot")
    visible("Projected profit  690c")
    lots[1],lots[2]=lots[2],lots[1]
    lots[3],lots[4]=nil,nil
    ui.click("Refresh")
    fields(2,1300,100)
    visible("Projected profit  690c")
    lots[1]=listing(1005,2772,2,0)
    ui.click("Refresh")
    noProfit()
    reopen()
    fields(2,1300,100)
    noProfit()
    ui.click("Confirm Lot")
    visible("Projected profit  690c")
    ui.click("Forget Lot")
    ui.click("Close")
    C_AuctionHouse=previousAH
    ownListed,quotes.dbminbuyout=0,800
end
local second=link:gsub(":%-123:",":12:"):gsub("of Testing","of Trading")
run("watch "..second,"#2")
GetServerTime=function()return 1700007200 end
assert(run("dash watches")=="")
visible("#1 Iron Ore of Testing","#2 Iron Ore of Trading","2 hours","Free 1    Held 3    Listed 0")
ui.hover(2)
visible("suffix 12","all variants")
run("watch remove #2","Removed #2")
for i=1,9 do TradeSkillMasterDB[key.."items"]["i:"..(5000+i)]="Other" end
assert(run("dashboard all")=="")
visible("10 items","1 / 2")
ui.click("Next")
visible("2 / 2","item 5009")
ui.click("Previous")
visible("1 / 2","Iron Ore (2772)")
ui.click("Next")
for i=1,9 do TradeSkillMasterDB[key.."items"]["i:"..(5000+i)]=nil end
ui.click("Refresh")
visible("1 / 1","Iron Ore (2772)")
assert(#UISpecialFrames==1)
run("dashboard typo","Use /sgold dashboard")
quotes.dbminbuyout=1200
run("CHECK "..link.." 20 1g60s","800c each","Shopping max 900c (within)","Sniper max 700c (over)",
    "room 2  |  OVER by 18","Cached minimum 1200c","22800c after 5%","Projected profit 6800c","5 of 20")
run("check 2772 20 1g60s 12s 2s 5% 10s","Projected profit 6600c","profit ceiling 21600c (1080c each)",
    "Shopping stack ceiling 18000c","lower price limit 18000c","stack exceeds target")
run("check 2772 20 18001 9s 1c 10","900c each + 1c","Shopping max 900c (over)","BELOW FLOOR","Projected profit -1802c")
run("check 2772 3 1s 17s","ABOVE MAX","capacity 3 of 3")
run("check 2772 2 0 1g02s03c 0 0","Projected profit 20406c")
run("check 2772 1 ? 1s","unknown cost","Projected profit unknown")
run("check 2772 2","unknown cost","Projected profit unknown")
for _,bad in ipairs({"0 1g","1 2s3g","1 -1","1 1.5g","1 1g auto -5","1 1g auto 0 101","1 1g auto 0 nil","1 2s 0","0.1 1g","1 2s 3x","50001 2c"}) do
    run("check 2772 "..bad,"Example /sgold check")
end
quotes.dbminbuyout=nil
run("check 2772 3 20s","Profit unknown")
quotes.dbminbuyout=1200
auction=5
run("plan","1 posting cap full")
run("deals","stock full")
run("check 2772 1 1s","listed 5","room 0","OVER by 1","0 of 1")
-- Alt auctions count towards the market cap but cannot be relisted by this player.
do
    local pos=ns.position(2772)
    assert(pos.listed==5 and pos.ownListed==0)
    local function reject(qty,cost,lost,listed)
        local result,message=ns.relist(qty,cost,lost,600,575,1200,listed)
        assert(not result and type(message)=="string" and message~="","Expected relist validation")
    end
    reject("1","6s","",pos.ownListed)
    reject("1","6s","",nil)
    reject("6","30s","",5)
    reject("5","30s","",4.5)
    for _,bad in ipairs({"","0","-1","2.5","5x","50001"}) do reject(bad,"30s","",60000) end
    reject("5","  ","",5)
    for _,bad in ipairs({"?","1.5g","2s3g","-1","1c2c","1g junk","100000000001"}) do
        reject("5",bad,"",5)
        reject("5","30s",bad,5)
    end
    -- Five items bought for 6s each, plus 1s in lost deposits.
    local lot=assert(ns.relist(" 5 "," 30S "," 1s ",600,575,1200,5))
    assert(lot.qty==5 and lot.cost==3000 and lot.lost==100)
    assert(lot.breakEven==653 and lot.profit==-250 and lot.range=="within")
    for _,ask in ipairs({574,575,653,1200,1201}) do
        lot=assert(ns.relist("5","30s","1s",ask,575,1200,5))
        assert(lot.range==(ask<575 and "below" or ask>1200 and "above" or "within"))
        assert(lot.profit==ns.net(ask*5)-3100)
    end
    lot=assert(ns.relist("5","30s","1s",nil,575,1200,5))
    assert(lot.profit==nil and lot.breakEven==653 and lot.range=="unknown")
    lot=assert(ns.relist("2","0","  ",600,nil,nil,5))
    assert(lot.breakEven==0 and lot.lost==0 and lot.profit==1140 and lot.range=="unknown")
    assert(ns.relist("1","6s","",600,575,nil,5).range=="unknown")
    assert(ns.relist("1","6s","",600,800,600,5).range=="unknown")
    for _,qty in ipairs({1,2,5,19,20,50,50000}) do
        for _,cost in ipairs({"1","19","100","30s","100000000000"}) do
            lot=assert(ns.relist(tostring(qty),cost,"1c",600,575,1200,qty))
            local total=lot.cost+lot.lost
            assert(ns.net(lot.breakEven*qty)>=total and ns.net((lot.breakEven-1)*qty)<total)
        end
    end
end
sources.alts=false
assert(ns.restock(2772,ns.position(2772))==0)
sources.auctions=false
assert(ns.restock(2772,ns.position(2772))==3)
sources.guild=true
assert(ns.restock(2772,ns.position(2772))==nil)
TSM_API.GetGuildQuantity=function()return 2 end
assert(ns.restock(2772,ns.position(2772))==1)
sources.guild,sources.auctions,sources.alts=false,true,true
buy.restockQuantity="0"
run("check 2772 1 1s","No Shopping restock limit")
buy.restockQuantity="5"
auction=0
missing=true
assert(run("dashboard")=="")
visible("unknown stock","Iron Ore (2772) | ? | ? | ? | ? | 1200c | - | Blocked")
run("plan","1 unknown stock")
run("check 2772 2 1s","Stock unknown","available room unknown")
run("deals","0 ready")
missing=false
TradeSkillMasterDB._scopeKeys.sync={}
assert(run("dashboard")=="")
visible("Unknown market","unknown stock")
run("stock 2592","scope unverified","held 1 + 2 alts, listed 3 + 4 alts")
run("deals","0 ready","unknown market")
TradeSkillMasterDB._scopeKeys.sync=roster
TradeSkillMasterDB["g@ @coreOptions@globalOperations"]=true
TradeSkillMasterDB["g@ @userData@sharedOperations"]={Shopping={buy={restockQuantity="10",restockSources=sources}}}
run("check 2772 2 1s","Shopping target 10, room 7")
assert(run("dashboard free")=="")
profile="Default"
ui.tick(1)
assert(not ui.isOpen(),"A manual profile switch must close old market data")
run("dashboard","needs the Sundercore Gold profile")
assert(not ui.isOpen())
run("check 2772 1 1s","needs the Sundercore Gold profile")
run("stock 2592","listed 20")
run("watch remove #1","Removed #1 Iron Ore of Testing")
run("watch","No watches")
assert(saved==SundercoreGoldDB and not saved.enabled and saved.previous[current]=="Default")
output("Stock, stack, Deals and command integration passed for "..root)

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
local auction,missing=0,false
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
        if who=="Pouch" then
            if fr=="Alliance - Normal" then return 7 end
            if fr=="Horde - Hardcore" then return 4 end
            return i=="i:2592" and 20 or auction
        end
        return 0
    end,
}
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
run("watch","ALL variants","0 days watched")
run("craft 2997 1 2772:1 2320:2@20c","Buy 2 x item 2320","Subtracting 40c","Raw 1140c vs crafted 1100c","Raw ahead by 40c")
run("plan","Horde - Normal","Wool (2592)  Held 0 (0 you + 0 alts), listed 20 (0 you + 20 alts)")
run("stock 2592","Pouch  [Horde - Normal]  0 / 0 / 0 / 20","Other market, excluded  |  Pouch  [Alliance - Normal]  0 / 0 / 0 / 7",
   "Other market, excluded  |  Pouch  [Horde - Hardcore]  0 / 0 / 0 / 4")
run("deals","above Shopping max","held 3","room 2")
quotes.dbminbuyout=800
run("deals ready","1 ready","held 3","room 2")
quotes.dbminbuyout=1200
run("CHECK "..link.." 20 1g60s","800c each","Shopping max 900c (within)","Sniper max 700c (over)",
    "room 2  |  OVER by 18","Cached minimum 1200c","22800c after 5%","Projected profit 6800c","5 of 20")
run("check 2772 20 1g60s 12s 2s 5% 10s","Projected profit 6600c","profit ceiling 21600c (1080c each)",
    "Shopping stack ceiling 18000c","lower price limit 18000c","stack exceeds target")
run("check 2772 20 18001 9s 1c 10","900c each + 1c","Shopping max 900c (over)","BELOW FLOOR","Projected profit -1802c")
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
run("plan","1 unknown stock")
run("check 2772 2 1s","Stock unknown","available room unknown")
run("deals","0 ready")
missing=false
TradeSkillMasterDB._scopeKeys.sync={}
run("stock 2592","scope unverified","held 1 + 2 alts, listed 3 + 4 alts")
run("deals","0 ready","unknown market")
TradeSkillMasterDB._scopeKeys.sync=roster
TradeSkillMasterDB["g@ @coreOptions@globalOperations"]=true
TradeSkillMasterDB["g@ @userData@sharedOperations"]={Shopping={buy={restockQuantity="10",restockSources=sources}}}
run("check 2772 2 1s","Shopping target 10, room 7")
profile="Default"
run("check 2772 1 1s","needs the Sundercore Gold profile")
run("stock 2592","listed 20")
run("watch remove #1","Removed #1 Iron Ore of Testing")
run("watch","No watches")
assert(saved==SundercoreGoldDB and not saved.enabled and saved.previous[current]=="Default")
output("Stock, stack, Deals and command integration passed for "..root)

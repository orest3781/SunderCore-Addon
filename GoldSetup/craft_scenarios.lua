-- Synthetic only. Run with lua55 -E GoldSetup/craft_scenarios.lua.
local path = (arg[0]:match("^(.*[/\\])") or "").."Gold/Craft.lua"
local messages = {}
local ns = {
    say = function(msg) messages[#messages+1] = msg end,
    coins = function(copper) return string.format("%dc",copper) end,
    net = function(total) return math.floor(total*95/100) end,
    quantity = function(value) return tonumber(value) end,
    name = function(id) return ({[2592]="Wool",[2997]="Bolt",[2320]="Thread"})[id] end,
    parseItem = function(args)
        local item, rest = args:match("^(%S+)%s*(.*)$")
        if item then return tonumber(item:match("item:(%d+)") or item), rest end
    end,
}
local quotes = {
    [2592]={dbminbuyout=200},
    [2320]={dbminbuyout=20},
    [2997]={dbminbuyout=580,auctioningopmin=575,auctioningopmax=1200,auctioningopnormal=875},
}
local ops = {[2997]={postCap="5",keepQuantity="0",aboveMax="normalPrice"}}
local stock = {
    [2592]={known=true,ownBag=15,listed=0}, [2320]={known=true,ownBag=10,listed=0},
    [2997]={known=true,ownBag=0,listed=0},
}
function ns.price(source,id) return quotes[id][source] end
function ns.operation(kind,id) assert(kind=="Auctioning") return ops[id] end
function ns.position(id) return stock[id] end
assert(loadfile((path:gsub("Craft.lua$","Check.lua"))))("SundercoreGold",ns)
assert(loadfile(path))("SundercoreGold",ns)

local function check(args, expected, forbidden)
    messages = {}
    ns.craft(args)
    local chat = table.concat(messages,"\n")
    for _, value in ipairs(expected) do
        assert(chat:find(value,1,true),"Expected "..value.." in "..chat)
    end
    if forbidden then assert(not chat:find(forbidden,1,true),chat) end
end

local manual = "2997 5 2592:15"
check(manual,{"Manual totals","15 x Wool","manual listing","Raw 2850c vs crafted 2755c","Raw ahead by 95c"})
check("2997",{"No matching recipe","Manual totals"},"ahead")
for _, malformed in ipairs({"","2997 0","2997 5 2592:-15","2997 5 2997:15","2997 5 2592:15 typo"}) do
    check(malformed,{"include every input"},"ahead")
end

local function slot(id,n) return {quantityRequired=n,reagents={{itemID=id}},required=true} end
local data = {quantityMin=1,quantityMax=1,reagentSlotSchematics={slot(2592,3)}}
local ids, learned, linked = {1}, true, false
C_TradeSkillUI = {
    IsTradeSkillReady=function() return true end,
    IsTradeSkillLinked=function() return linked end,
    GetFilteredRecipeIDs=function() return ids end,
    GetRecipeInfo=function(id) return {learned=learned,recipeID=id} end,
    GetRecipeItemLink=function() return "|Hitem:2997:0|h[Bolt]|h" end,
    GetRecipeSchematic=function(id,recraft) assert(id==1 and recraft==false) return data end,
}
check("2997",{"1 craft.","3 x Wool","Raw ahead by 19c"})
check("item:2997 5",{"5 crafts.","15 x Wool","Raw ahead by 95c"})
linked = true
check("2997",{"No matching recipe"},"ahead")
linked, learned = false, false
check("2997",{"No matching recipe"},"ahead")
learned, ids = true, {1,2}
check("2997",{"Several recipes"},"ahead")
ids, data.quantityMax = {1}, 2
check("2997",{"Variable or unknown yield"},"ahead")
data.quantityMin = 2
data.reagentSlotSchematics = {slot(2592,2),slot(2592,1),slot(2320,2)}
check("2997 2",{"6 x Wool","4 x Thread","4 x Bolt","Raw 1216c vs crafted 2204c","Crafted ahead by 988c"})
data.reagentSlotSchematics[3].reagents[2] = {itemID=1}
check("2997 2",{"interchangeable"},"ahead")
data.reagentSlotSchematics[3] = {required=false}
check("2997",{"Optional"},"ahead")
quotes[2320].dbminbuyout = nil
check(manual.." 2320:4",{"Thread has no AH minimum","No comparison"},"ahead")
check(manual.." 2320:4@20c",{"Buy 4 x Thread","Subtracting 80c","Raw 2850c vs crafted 2675c","Raw ahead by 175c"})
data.reagentSlotSchematics[3]=slot(2320,2)
check("2997 2 2320@20c",{"Buy 4 x Thread","Raw 1140c vs crafted 2124c","Crafted ahead by 984c"})
check("2997 2 9999@20c",{"is not in this recipe"},"ahead")
check("2997 2 2320@-1",{"include every input"},"ahead")
quotes[2997].dbminbuyout = nil
check(manual,{"Bolt has no AH minimum","No comparison"},"ahead")

quotes[2997].dbminbuyout = 574
check(manual,{"HOLD, below floor 575c","Estimates only"},"ahead")
quotes[2997].dbminbuyout = 1201
check(manual,{"above max, using normalPrice","Crafted ahead by 1306c"})
quotes[2997].dbminbuyout = 600
check(manual,{"Equal proceeds"})
stock[2997].listed = 2
check(manual,{"HOLD, room 3","listed 2"},"ahead")
stock[2997].listed, ops[2997].keepQuantity = 0, "1"
check(manual,{"HOLD, room 4","keep 1"},"ahead")
stock[2997].ownBag = 1
check(manual,{"Equal proceeds"})
stock[2592].known = false
check(manual,{"HOLD, unknown inventory"},"Equal proceeds")
stock[2592].known, stock[2592].ownBag = true, 14
check(manual,{"HOLD, only 14 in bags"},"Equal proceeds")
stock[2592].ownBag = 15
ops[2592] = {postCap="15",keepQuantity="0"}
quotes[2592].auctioningopmin = 210
check(manual,{"Wool at 200c","HOLD, below floor 210c"},"Equal proceeds")
print("Sundercore Gold craft scenarios passed")

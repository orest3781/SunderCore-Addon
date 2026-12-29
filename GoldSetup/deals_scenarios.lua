-- Standalone Lua scenarios. Exercise the production restock calculation.
local root = (arg[0]:match("^(.*[/\\])") or "").."Gold/"
local ns = {}
assert(loadfile(root.."Catalog.lua"))("SundercoreGold",ns)
assert(loadfile(root.."Market.lua"))("SundercoreGold",ns)
assert(loadfile(root.."Deals.lua"))("SundercoreGold",ns)
TSM_API={}

local messages, items, rules, quotes, stock = {}, {}, {}, {}, {}
local rateKey = "dbregionsalerate * 1000 + 1"
function ns.say(text) messages[#messages+1] = text end
function ns.market() return "Alliance - Test" end
function ns.name(id) return "["..id.."]" end
function ns.coins(copper) return copper and copper.."c" or "n/a" end
function ns.items() return items end
function ns.operation(kind,id) return rules[id][kind] end
function ns.position(id) return stock[id] end
function ns.price(source,id) return quotes[id][source] end

local function run(args)
    messages = {}
    ns.deals(args)
    return table.concat(messages,"\n"):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
end
local function expect(args,...)
    local text = run(args)
    for _, part in ipairs({...}) do assert(text:find(part,1,true),part.." missing in "..text) end
    return text
end

for id, group in pairs(ns.ids) do
    items["i:"..id] = table.concat(group.parts,"`")
    if group.parts[1]=="04 Deals" then
        rules[id] = {Shopping=ns.rules.Shopping[group.ops.Shopping], Sniper=ns.rules.Sniper[group.ops.Sniper]}
        stock[id] = {held=1,listed=0,known=true,ownBag=1,ownBank=0,ownMail=0,altHeld=0}
        quotes[id] = {[rateKey]=251, dbmarket=100, dbminbuyout=55, shoppingopmax=60, sniperopmax=55}
    end
end
expect("", "04 Deals (26)", "26 ready", "page 1/6", "Next /sgold deals 2", "Cached per item")
expect("READY 2", "Next /sgold deals ready 3")
expect("7", "Choose a Deals page from 1 to 6")
expect("0", "Use /sgold deals")
expect("ready word", "Use /sgold deals")
local seen = {}
for page=1,6 do
    for id in run(tostring(page)):gmatch("%[(%d+)%]") do
        assert(not seen[id],"repeated item "..id)
        seen[id] = true
    end
end
for id in pairs(stock) do assert(seen[tostring(id)]) end

-- Moving old items out and adding an item under an edited subgroup changes
-- the next scan immediately. A similarly named group isn't the Deals tree.
items = {["i:2772"]="01 Supplies", ["i:1234"]="04 Deals backup", ["i:777"]="04 Deals`New"}
local rule, q, p = rules[2772], quotes[2772], stock[2772]
rules[777],quotes[777],stock[777] = rule,q,p
p.listed=1
expect(nil, "04 Deals (1)", "Ready (Shopping + Sniper) [777] (777)", "min 55c  Shopping 60c  Sniper 55c",
    "rate 25% (need 25%)", "held 1  listed 1  room 3")
q.dbminbuyout=60
expect("", "Ready (Shopping)")
q.dbminbuyout=61
expect("", "Blocked (above Shopping max)")
assert(not expect("ready","0 ready, 1 blocked", "why nothing qualifies"):find("[777]",1,true))
q.dbminbuyout=nil
expect("", "Unknown (no buyout)")
q.dbminbuyout=40
p.held,p.ownBag=5,5
expect("", "Blocked (stock full)", "room 0")
p.known=false
expect("", "Unknown (stock or target)", "held ?  listed ?  room ?")
p.held,p.ownBag,p.known=1,1,true
q.shoppingopmax,q.sniperopmax,q[rateKey]=nil,nil,250
expect("", "Blocked (low sale rate)", "rate 24.9% (need 25%)")
q[rateKey]=1
expect("", "Blocked (low sale rate)", "rate 0% (need 25%)")
q[rateKey]=nil
expect("", "Unknown (missing sale rate)", "rate ? (need 25%)")
q[rateKey],q.dbmarket=251,nil
expect("", "Unknown (missing DBMarket)")

-- Respect the player's operation even if it changes or removes a gate.
rule.Shopping={maxPrice="IfGTE(DBRegionSaleRate, 0.40, 1s)", restockQuantity="3",restockSources={auctions=false}}
expect("", "Blocked (low sale rate)", "need 40%", "Sniper needs 25%", "room 2")
rule.Shopping.maxPrice="ifgte(dbregionsalerate,0.4,1s,80c)"
q.shoppingopmax=80
assert(not expect("", "Ready (Shopping)", "Shopping 80c"):find("need 40%",1,true))
rule.Shopping.maxPrice,rule.Sniper,q[rateKey]="80c",nil,nil
expect("", "Ready (Shopping)", "Sniper off")
rule.Shopping.restockQuantity="unknown"
expect("", "Unknown (stock or target)")
rule.Shopping.restockQuantity="0"
expect("", "Unknown (no restock target)")
function ns.market() return nil end
expect("", "unknown market")
rule.Shopping=nil
expect("", "Blocked (no Shopping rule)")
items={}
expect("", "No items under 04 Deals")
print("Deals scenarios passed")

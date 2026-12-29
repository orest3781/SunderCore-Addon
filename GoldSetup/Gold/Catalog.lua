-- Sundercore Gold. Blueprint used once, never reapplied over in-game edits.
local _, ns = ...
ns.profile = "Sundercore Gold"
ns.rules = {Shopping={}, Sniper={}, Auctioning={}, Crafting={}, Warehousing={}}
ns.groups, ns.ids, ns.count = {}, {}, 0
local rules = ns.rules
local SUPPLY, CRAFT, SPARE, FLIP = "01 Supplies", "02 Crafted sales", "03 Surplus", "04 Deals"

local function group(root, branch, label, ids, ops)
    local g = {parts={root, branch, label}, ids=ids, ops=ops}
    for _, id in ipairs(ids) do
        assert(not ns.ids[id], "Duplicate market item "..id)
        ns.ids[id] = g
        ns.count = ns.count + 1
    end
    ns.groups[#ns.groups+1] = g
end

local function buy(name, ceiling, sniper, qty)
    rules.Shopping[name] = {
        maxPrice=ceiling, showAboveMaxPrice=false, restockQuantity=tostring(qty),
        restockSources={bank=true, auctions=true, alts=true, guild=false},
    }
    if sniper then rules.Sniper[name] = {belowPrice=sniper} end
    return {Shopping=name, Sniper=sniper and name or nil}
end

local function warehouse(qty)
    local name = "Carry "..qty
    rules.Warehousing[name] = {moveQuantity=tostring(qty), keepBagQuantity=tostring(qty),
        keepBankQuantity="0", restockQuantity=tostring(qty), restockKeepBankQuantity="0"}
    return name
end

-- TSM price strings are per item. Hard buying limits remain valid without App data.
local function supply(branch, id, label, sniper, shopping, target)
    local name = "Buy - "..label
    local ops = buy(name, "min("..shopping..",1.08*dbmarket,vendorbuy)",
        sniper and ("min("..sniper..",0.90*dbmarket,vendorbuy)"), target)
    ops.Warehousing = warehouse(target)
    group(SUPPLY, branch, label, {id}, ops)
end

local START = "01 Starter supplies"
supply(START,2592,"Wool Cloth","1s45c","1s45c",15)
supply(START,1015,"Lean Wolf Flank","1s30c","1s30c",5)
supply(START,11174,"Lesser Nether Essence","50s","59s",1)
supply(START,11176,"Dream Dust","21s","22s",1)
supply(START,11291,"Star Wood","38s","40s",1)
supply("Tailoring",4306,"Silk Cloth","1s50c","1s60c",20)
supply("Tailoring",4338,"Mageweave Cloth","3s20c","3s20c",25)
supply("Tailoring",14047,"Runecloth","4s20c","4s20c",25)
supply("Tailoring",814,"Flask of Oil","25c","25c",2)
supply("Tailoring",8153,"Wildvine","30c","45c",4)
supply("Tailoring",10286,"Heart of the Wild","3s50c","4s",2)
supply("Tailoring",4304,"Thick Leather","4s","5s",2)
supply("Tailoring",6037,"Truesilver Bar","20s","24s",1)
supply("Tailoring",1529,"Jade","9s","12s",1)
supply("Cooking",3404,"Buzzard Wing","2s50c","2s50c",5)
supply("Cooking",3731,"Lion Meat","80c","80c",5)
supply("Engineering",2841,"Bronze Bar","1s60c","1s95c",10)
supply("Engineering",2842,"Silver Bar","3s50c","4s",2)
supply("Engineering",2836,"Coarse Stone","55c","70c",10)
supply("Alchemy",6358,"Oily Blackmouth","1s","1s25c",10)
supply("Alchemy",6359,"Firefin Snapper","35c","45c",10)
supply("Leatherworking",2318,"Light Leather","23c","28c",20)
supply("Leatherworking",2319,"Medium Leather","60c","75c",10)
supply("Later",14256,"Felcloth",false,"1g60s",2)

-- Dynamic inputs require local pricing. The vendor price can only lower a ceiling.
local function inputs(branch, label, ids, cap, qty)
    local function limit(f)
        return "check(dbmarket,min("..cap..","..f.."*dbmarket,0.92*dbrecent,vendorbuy))"
    end
    local ops = buy("Buy - "..label,limit("0.85"),limit("0.65"),qty)
    ops.Warehousing = warehouse(qty)
    group(SUPPLY,branch,label,ids,ops)
end
inputs("Enchanting","Dust",{10940,11083,11137},"6s",10)
inputs("Enchanting","Essences",{10938,10939,10998,11082,11134,11135},"20s",3)
inputs("Enchanting","Shards",{10978,11084,11138,11139},"15s",2)
inputs("Alchemy","Basic herbs",{2447,765,2449,785,2450,2453},"75c",10)
inputs("Alchemy","Potion herbs",{3357,3356,3820,3358,3818},"2s",10)
inputs("Engineering","Base metals",{2770,2771,2840},"2s",10)
inputs("Engineering","Rough Stone",{2835},"7c",10)
inputs("Leatherworking","Hides",{783,4232,4235},"2s",5)

-- Explicit minimum, normal and maximum prices all rise with cost.
-- For items without a fixed floor, require a local market price.
local function sell(name, post, keep, crafted, hard)
    local function price(market, paid, vendor, cost, i)
        local base = "max("..market.."*dbmarket,"..paid.."*smartavgbuy,"..vendor.."*vendorsell"
        if crafted then base = base..","..cost.."*crafting" end
        if hard then return base..","..hard[i]..")" end
        return "check(dbmarket,"..base.."))"
    end
    rules.Auctioning[name] = {
        minPrice=price("0.85","1.15","1.15","1.20",1),
        normalPrice=price("1.10","1.25","1.25","1.30",2),
        maxPrice=price("1.65","1.55","1.50","1.60",3),
        postCap=tostring(post), keepQuantity=tostring(keep), duration=2,
        undercut="0c", bidPercent=1, priceReset="none", aboveMax="normalPrice",
        cancelUndercut=false, cancelRepost=false,
    }
    return name
end

local function craft(branch, label, ids, post, keep, tier, hard)
    local name = "Sell - "..label
    local run = hard and ("Make - "..label) or (tier.." - stock "..(post+keep))
    local profit = ({Gear="max(10s,0.15*crafting)", Batch="max(25c,0.14*crafting)",
        Basic="max(5c,0.14*crafting)"})[tier]
    -- Do not queue a batch if there is no AH listing or if the current
    -- low price is below the listing floor. Craft cost is checked by minProfit.
    local minimum = "max(0.85*dbmarket,1.15*smartavgbuy,1.15*vendorsell"..(hard and ","..hard[1] or "")..")"
    local method = "ifgte(dbminbuyout,"..minimum..",0.95*min(dbminbuyout,dbmarket,dbrecent))"
    if not hard then method = "check(dbmarket,"..method..")" end
    rules.Crafting[run] = {minRestock="1", maxRestock=tostring(post+keep), minProfit=profit,
        craftPriceMethod=method}
    group(CRAFT,branch,label,ids,{Auctioning=sell(name,post,keep,true,hard),Crafting=run})
end

craft("Tailoring","Linen bolts",{2996},5,5,"Basic")
craft("Tailoring","Wool bolts",{2997},5,0,"Batch",{"5s75c","8s75c","12s"})
craft("Tailoring","Silk bolts",{4305},5,0,"Batch",{"8s25c","9s","12s"})
craft("Tailoring","Mageweave bolts",{4339},5,0,"Batch",{"25s50c","27s","34s"})
craft("Tailoring","Runecloth bolts",{14048},5,0,"Batch",{"26s","29s","36s"})
craft("Tailoring","Starter bags",{4238,4240,4245},1,0,"Basic")
craft("Tailoring","Mageweave Bag",{10050},1,0,"Gear",{"1g18s","1g25s","1g55s"})
craft("Tailoring","Red Mageweave Bag",{10051},1,0,"Gear",{"1g75s","1g85s","2g50s"})
craft("Tailoring","Phoenix Bindings",{210781},1,0,"Gear",{"65s","90s","1g25s"})
craft("Tailoring","Dreamweave Gloves",{10019},1,0,"Gear",{"2g10s","2g40s","3g50s"})
craft("Tailoring","Black Mageweave Boots",{10026},1,0,"Gear",{"1g40s","1g80s","2g50s"})
craft("Tailoring","Dreamweave Circlet",{10041},1,0,"Gear",{"6g","8g40s","11g"})
craft("Enchanting","Twisted Nether Wand",{249144},1,0,"Gear",{"1g50s","2g","2g75s"})
craft("Enchanting","Leveling wands",{11287,11288,11289},1,0,"Batch")
craft("Enchanting","Weapon oils",{20744,20745,20746,20747,20750},2,0,"Batch")
craft("Cooking","Lean Wolf Steak",{12209},5,0,"Batch",{"2s25c","5s50c","8s"})
craft("Cooking","Barbecued Buzzard Wing",{4457},5,0,"Batch",{"3s65c","5s","8s"})
craft("Cooking","Hot Lion Chops",{3727},5,0,"Batch",{"1s55c","2s25c","4s"})
craft("Cooking","Fish dinners",{6887,21217,21072,13931},5,0,"Basic")
craft("Alchemy","Oils",{6370,6371},5,5,"Basic")
craft("Alchemy","Health and mana",{858,929,1710,3928,3385,3827},5,5,"Basic")
craft("Alchemy","Utility potions",{2459,5634,3823},5,2,"Batch")
craft("Alchemy","Elixirs",{2454,6373,3388,8949},5,2,"Basic")
craft("Engineering","Tubes and parts",{4371,4361,4363,4375,4382},5,5,"Batch")
craft("Engineering","Contacts and powder",{4404,4364,4377},5,5,"Basic")
craft("Engineering","Fishing lures",{6533},5,5,"Basic")
craft("Engineering","Bombs",{4365,4380,4390},5,5,"Basic")
craft("Leatherworking","Armor kits",{2304,2313,4265},5,0,"Basic")
craft("Leatherworking","Cured hides",{4231,4233,4236},5,2,"Basic")
craft("Leatherworking","Starter gear",{4237,2309,2311},1,0,"Batch")
-- A cooldown should not be queued by a general restock.
group(CRAFT,"Tailoring","Mooncloth",{14342},
    {Auctioning=sell("Sell - Mooncloth",1,0,true,{"34g","40g","50g"})})

local function surplus(branch,label,ids,post,keep)
    local op = "Surplus - "..post.." keep "..keep
    group(SPARE,branch,label,ids,{Auctioning=sell(op,post,keep,false)})
end
surplus("Gathering","Linen",{2589},20,40)
surplus("Gathering","Herbs",{3355,3821,3819},10,20)
surplus("Gathering","Stone and leather",{2838,7912,4234,8170},10,10)
surplus("Gathering","Pearls and salt",{7971,8150},5,2)
surplus("Fishing","Sagefish and eels",{21153,21071,13422},5,2)
surplus("Fishing","Rumsey Rum Black Label",{21151},5,0)
surplus("Cooking","Meat and eggs",{3712,12203,12206,7974,6889,12037,3667},5,5)
surplus("Elementals","Elements",{7067,7068,7069,7070},2,1)

-- Only a limited list of trade goods qualifies for buying to resell.
local function deals(label, ids, hard, qty)
    local name = "Deals - "..label
    local function price(p)
        return "ifgte(dbregionsalerate,0.25,check(dbmarket,min("..hard..","..p..
            "*dbmarket,0.65*dbhistorical,0.70*dbrecent,0.80*vendorbuy)))"
    end
    local ops = buy(name,price("0.60"),price("0.55"),qty)
    ops.Auctioning = sell(name,qty,0,false)
    group(FLIP,"Trade goods",label,ids,ops)
end
deals("Fish",{4603,6361,6362,13754,13758,13759,13760},"1s",5)
deals("Ores and bars",{2772,3858,10620,3575,3860,3859},"12s",5)
deals("Gems",{1705,1206,1210,3864,7909,7910},"10s",2)
deals("Reagents",{4625,8831,8836,8838,8846,13463,13464},"10s",5)

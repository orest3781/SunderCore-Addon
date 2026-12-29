-- Read-only market snapshot. A failed query must never look like empty bags.
local _, ns = ...
function ns.say(s) print("|cff68dbadSundercore Gold|r  "..s) end

local function call(fn,...)
    if not fn then return nil end
    local ok,a,b,c,d = pcall(fn,...)
    if ok then return a,b,c,d end
end
local function valid(n)
    return type(n)=="number" and n>=0 and n<math.huge
end
function ns.coins(n)
    if not n or not valid(math.abs(n)) then return "n/a" end
    local amount = math.floor(math.abs(n))
    return (n<0 and "-" or "")..(call(TSM_API.FormatMoneyString,amount) or (amount.."c"))
end
function ns.net(gross,fee)
    fee = fee or 5
    if not valid(gross) or not valid(fee) or fee>100 then return nil end
    -- Split before multiplication to stay exact for large stacks.
    return math.floor(gross/100)*(100-fee) + math.floor((gross%100)*(100-fee)/100)
end
function ns.name(id)
    return call(TSM_API.GetItemName,"i:"..id) or ("item "..id)
end
function ns.price(source,id)
    local n = call(TSM_API.GetCustomPriceValue,source,"i:"..id)
    if valid(n) and (n>0 or source=="dbregionsalerate") then return n end
    return nil
end
function ns.quantity(raw,id)
    local n = tonumber(raw)
    if not n and type(raw)=="string" and raw~="" then n=ns.price(raw,id) end
    if valid(n) and n==math.floor(n) then return n end
    return nil
end

-- Keep the whole WoW link (including spaces, color and suffix) for watch entries.
function ns.parseItem(args)
    args = args:match("^%s*(.-)%s*$")
    local link = args:match("^(|c%x%x%x%x%x%x%x%x|Hitem:%d+[^|]*|h.-|h|r)")
        or args:match("^(|Hitem:%d+[^|]*|h.-|h)")
    local token = link or args:match("^(%S+)")
    if not token then return nil,args end
    local rest = args:sub(#token+1)
    if rest~="" and not rest:find("^%s") then return nil,args end
    local raw = token:match("^item:(%d+)[%d:%-]*$") or token:match("^i:(%d+)[%d:%-]*$")
    local id = tonumber(link and link:match("Hitem:(%d+)") or raw or token:match("^%d+$"))
    if not id or id<1 or id>2147483647 then return nil,args end
    return id,rest:match("^%s*(.*)$"),link or (raw and token)
end

-- Forever uses TSM's ruleset name (e.g. Normal), not the login realm name.
local function scopes()
    local keys = TradeSkillMasterDB._scopeKeys
    return keys and keys.sync or {}
end
local function split(scope)
    return scope:match("^(.-) %- (.-) %- (.+)$")
end
function ns.market()
    local current = TradeSkillMasterDB["g@ @internalData@lastCharacter"]
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local market,player
    for _,scope in ipairs(scopes()) do
        local who,side,realm = split(scope)
        if who and who.." - "..realm==current and (not faction or faction==side) then
            if player and player~=who or market and market~=side.." - "..realm then return nil end
            market,player = side.." - "..realm,who
        end
    end
    return market,player
end
local function userData(field)
    return TradeSkillMasterDB["p@"..TSM_API.GetActiveProfile().."@userData@"..field]
end
function ns.items() return userData("items") or {} end
function ns.operation(kind,id)
    local group = (userData("groups") or {})[ns.items()["i:"..id]]
    local ops
    if TradeSkillMasterDB["g@ @coreOptions@globalOperations"] then
        ops = TradeSkillMasterDB["g@ @userData@sharedOperations"]
    else
        ops = userData("operations")
    end
    if not (group and group[kind] and ops and ops[kind]) then return nil end
    local market,player = ns.market()
    for _,name in ipairs(group[kind]) do
        local op = ops[kind][name]
        if op and not (op.ignoreFactionrealm and op.ignoreFactionrealm[market])
            and not (player and op.ignorePlayer and op.ignorePlayer[player.." - "..market]) then
            return op,name
        end
    end
    return nil
end

local function counts(key,...)
    local bags = call(TSM_API.GetBagQuantity,key,...)
    local bank = call(TSM_API.GetBankQuantity,key,...)
    local mail = call(TSM_API.GetMailQuantity,key,...)
    local listed = call(TSM_API.GetAuctionQuantity,key,...)
    if valid(bags) and valid(bank) and valid(mail) and valid(listed) then
        return {bags=bags,bank=bank,mail=mail,held=bags+bank+mail,listed=listed}
    end
end
function ns.position(id,includeOther)
    local key = "i:"..id
    local market,player = ns.market()
    local p = {market=market,known=false,rows={}}
    local own = counts(key)
    if not market or not own then
        local a,b,c,d = call(TSM_API.GetPlayerTotals,key)
        if valid(a) and valid(b) and valid(c) and valid(d) then
            p.fallback = ("TSM totals (scope unverified) held %d + %d alts, listed %d + %d alts"):format(a,b,c,d)
        end
        return p
    end
    p.ownBag,p.ownBank,p.ownMail = own.bags,own.bank,own.mail
    p.ownHeld,p.ownListed = own.held,own.listed
    local seen,alts,auctions,complete = {},0,0,true
    for _,scope in ipairs(scopes()) do
        local who,side,realm = split(scope)
        local fr = who and side.." - "..realm
        if fr and (fr==market or includeOther) and not seen[scope] then
            seen[scope]=true
            local row
            if who==player and fr==market then row=own else row=counts(key,who,fr) end
            if fr==market and row~=own then
                if row then
                    alts,auctions = alts+row.held,auctions+row.listed
                else
                    complete=false
                end
            end
            if includeOther and (not row or row.held+row.listed>0) then
                p.rows[#p.rows+1]={who=who,market=fr,counts=row}
            end
        end
    end
    if complete then
        p.known,p.altHeld,p.altListed=true,alts,auctions
        p.held,p.listed = own.held+alts,own.listed+auctions
    end
    return p
end
function ns.summary(p)
    if not p.known then return p.fallback or "Stock unknown. Check TSM inventory." end
    return ("Held %d (%d you + %d alts), listed %d (%d you + %d alts)"):format(
        p.held,p.ownHeld,p.altHeld,p.listed,p.ownListed,p.altListed)
end
function ns.stock(id)
    if not id then return ns.say("Use /sgold stock 2592 or shift-click an item after /sgold stock.") end
    local p = ns.position(id,true)
    ns.say(ns.name(id).." (base ID "..id..")  |  "..(p.market or "Market unknown"))
    ns.say(ns.summary(p))
    if #p.rows>0 then ns.say("Recorded bags / bank / mail / auctions by character") end
    for _,r in ipairs(p.rows) do
        local c = r.counts
        local figures = c and ("%d / %d / %d / %d"):format(c.bags,c.bank,c.mail,c.listed) or "unknown"
        ns.say((r.market~=p.market and "Other market, excluded  |  " or "")..r.who.."  ["..r.market.."]  "..figures)
    end
end

-- Short, uncolored text for the dashboard. The hover detail always shows
-- the full TSM amounts, even if the difference will not fit the column.
local function belowFloor(gap)
    local amount = (gap>=10000 and math.floor(gap/10000).."g" or "")
        ..(gap%10000>=100 and (math.floor(gap/100)%100).."s" or "")
        ..(gap%100>0 and (gap%100).."c" or "")
    return #amount<=10 and amount.." below floor" or "Below floor"
end

-- The dashboard already has stock and a cached minimum. Plan starts with
-- neither and only queries the full roster for bags that clear the reserve.
local function posting(id,p,low,plan)
    if not plan and p.known and p.ownBag==0 and p.listed==0 then
        return {free=0,label="No bag stock",detail="No units in your bags or listed on this market."}
    end
    local op = ns.operation("Auctioning",id)
    if plan and not op then return end
    local bag
    if plan then
        bag=call(TSM_API.GetBagQuantity,"i:"..id)
        if bag==0 then return end
    elseif p.known then bag=p.ownBag end
    local row={}
    local function stop(label,detail,skip)
        row.label,row.detail,row.skip=label,detail,skip
        return row
    end
    local function unknown()
        row.free=nil
        return stop("Stock unknown","Refresh TSM inventory for this market, including alts.","unknown stock")
    end
    if not valid(bag) then return unknown() end
    if not op then
        row.free=bag
        return stop("No rule","No Auctioning operation applies. Check any manual posting price.")
    end
    if not plan then
        if not valid(p.listed) then return unknown() end
        -- The relist view needs the range even at the posting cap.
        row.floor,row.high=ns.price("auctioningopmin",id),ns.price("auctioningopmax",id)
    end
    local cap,keep=ns.quantity(op.postCap,id),ns.quantity(op.keepQuantity,id)
    if bag==0 then row.free=0
    elseif keep and keep<=50000 then row.free=math.max(0,bag-keep) end
    if not cap or cap>50000 or not keep or keep>50000 then
        return stop("Limits unknown","Check the Auctioning posting cap and reserve in TSM.","unknown limits")
    end
    if bag>0 and row.free==0 then
        return stop("Reserved","Your reserve of "..keep.." covers all "..bag.." units in your bags.","reserved")
    end
    if plan then
        p=ns.position(id)
        if not p.known then return unknown() end
    end
    if cap==0 then
        return stop("Posting off","The Auctioning posting cap is zero.","posting cap full")
    end
    if p.listed>=cap then
        return stop(p.listed.."/"..cap.." listed","Posting cap full. Your listings and your alts' listings count.","posting cap full")
    end
    if bag==0 then
        return stop("No bag stock","No units in your bags. "..p.listed.." of "..cap.." already listed.")
    end
    if plan then
        low=ns.price("dbminbuyout",id)
        row.floor,row.high=ns.price("auctioningopmin",id),ns.price("auctioningopmax",id)
    end
    local missing="price or range unavailable"
    if not valid(low) or low==0 then
        return stop("No buyout","No cached minimum buyout. Check the Auction House.",missing)
    end
    local floor,high=row.floor,row.high
    if not floor or not high or high<floor then
        return stop("Range unknown","Check the Auctioning minimum and maximum prices.",missing)
    end
    if low<floor then
        return stop(belowFloor(floor-low),not plan and ("Cached "..ns.coins(low).." is below your "..ns.coins(floor).." floor."),"below floor")
    end
    local price,reset=low,""
    if low>high then
        if op.aboveMax=="normalPrice" then price=ns.price("auctioningopnormal",id)
        elseif op.aboveMax=="minPrice" then price=floor
        elseif op.aboveMax=="maxPrice" then price=high
        else price=nil end
        if not price or price<floor or price>high then
            return stop("Above max","The minimum exceeds your maximum. No valid reset price.",missing)
        end
        if not plan then reset="Above max "..ns.coins(high)..". Reset to "..ns.coins(price)..". " end
    end
    row.qty,row.price=math.min(row.free,cap-p.listed),price
    if plan then return row end
    row.label="Post "..row.qty
    row.detail=reset..row.label.." at "..ns.coins(price).." each. Keep "..keep..", cap "..cap.."."
    return row
end
function ns.posting(id,p,low) return posting(id,p,low,false) end
function ns.planPosting(id) return posting(id,nil,nil,true) end

-- Mirror Shopping's source switches, restricted to this market. Mail always
-- counts. The auctions switch includes alt auctions independently of 'alts'.
function ns.restock(id,p)
    local op = ns.operation("Shopping",id)
    if not op then return nil end
    local target = ns.quantity(op.restockQuantity,id)
    if not target or target>50000 then return nil end
    if target==0 or not p.known or not op.restockSources then return nil,target end
    local src,key = op.restockSources,"i:"..id
    local have = p.ownBag+p.ownMail
    if src.bank then
        have=have+p.ownBank
        if TSM_API.GetWarbankQuantity then
            local n = call(TSM_API.GetWarbankQuantity,key)
            if not valid(n) then return nil,target end
            have=have+n
        end
    end
    if src.alts then have=have+p.altHeld end
    if src.auctions then have=have+p.listed end
    if src.guild then
        local n = call(TSM_API.GetGuildQuantity,key)
        if not valid(n) then return nil,target end
        have=have+n
    end
    return math.max(0,target-have),target
end

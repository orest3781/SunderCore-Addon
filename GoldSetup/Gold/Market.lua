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

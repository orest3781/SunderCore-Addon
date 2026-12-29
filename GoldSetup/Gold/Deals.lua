-- A read-only screen of cached TSM prices. The Shopping restock room limits
-- candidates even when the Sniper operation would also flag the price.
local _, ns = ...
local pageSize = 5

local function percent(value)
    if not value then return "?" end
    return (("%.3f"):format(value*100):gsub("0+$",""):gsub("%.$","")).."%"
end

-- Recognize only a direct, one-sided rate guard. A custom fallback, nested
-- condition or unrelated number must not be mistaken for a required rate.
-- TSM itself evaluates the actual ceilings, including edits and custom sources.
local function gates(formula)
    local s = tostring(formula):lower():gsub("%s+","")
    local floor, body = s:match("^ifgte%(dbregionsalerate,(%d*%.?%d+),(.+)%)$")
    if not body or not (body:match("^[%a_]+%b()$") or body:match("^[%w_.]+$")) then return end
    return tonumber(floor), body:match("^check%(dbmarket,[%a_]+%b()%)$")
end

local function inspect(id)
    local position = ns.position(id)
    local room, target = ns.restock(id,position)
    local shopping = ns.operation("Shopping",id)
    local sniper = ns.operation("Sniper",id)
    local low = ns.price("dbminbuyout",id)
    local shop = shopping and ns.price("shoppingopmax",id)
    local snipe = sniper and ns.price("sniperopmax",id)
    -- Custom prices are rounded to integers and zero is normally discarded.
    -- TSM stores sale rates in thousandths. Keep a real zero distinct from nil.
    local scaled = ns.price("dbregionsalerate * 1000 + 1",id)
    local rate = scaled and (scaled-1)/1000
    local floor, needsMarket = gates(shopping and shopping.maxPrice)
    local sniperFloor = gates(sniper and sniper.belowPrice)

    local state, reason
    if not shopping then
        state, reason = "blocked", "no Shopping rule"
    elseif target==0 then
        state, reason = "unknown", "no restock target"
    elseif position.known and room and room<=0 then
        state, reason = "blocked", "stock full"
    elseif not shop and floor and not rate then
        state, reason = "unknown", "missing sale rate"
    elseif not shop and floor and rate<floor then
        state, reason = "blocked", "low sale rate"
    elseif not shop and needsMarket and not ns.price("dbmarket",id) then
        state, reason = "unknown", "missing DBMarket"
    elseif not shop or shop<=0 then
        state, reason = "unknown", "no Shopping price"
    elseif not low or low<=0 then
        state, reason = "unknown", "no buyout"
    elseif low>shop then
        state, reason = "blocked", "above Shopping max"
    elseif not position.known or not room then
        state, reason = "unknown", "stock or target"
    else
        state, reason = "ready", snipe and low<=snipe and "Shopping + Sniper" or "Shopping"
    end
    local rates = "rate "..percent(rate)
    if floor then rates = rates.." (need "..percent(floor)..")" end
    if sniperFloor and sniperFloor~=floor then rates = rates.." (Sniper needs "..percent(sniperFloor)..")" end
    -- A 5% cut leaves 19 of every 20 copper. Round the extra copper up
    -- so that even a single sale at this price covers the cached buyout.
    local breakEven
    if state=="ready" then breakEven = low + math.ceil(low/19) end
    return {id=id, state=state, reason=reason, low=low, shop=shop, snipe=snipe,
        hasSniper=sniper~=nil, rates=rates, position=position, room=room, breakEven=breakEven}
end

local order = {ready=1, blocked=2, unknown=3}
local badge = {ready="|cff68dbadReady|r", blocked="|cffffbd73Blocked|r", unknown="|cffb9c8ddUnknown|r"}
local function show(row)
    local p = row.position
    local resale = row.breakEven and "  break-even "..ns.coins(row.breakEven) or ""
    ns.say(("%s (%s) %s (%d)  min %s  Shopping %s  Sniper %s%s  %s  held %s  listed %s  room %s"):format(
        badge[row.state],row.reason,ns.name(row.id),row.id,ns.coins(row.low),ns.coins(row.shop),
        row.hasSniper and ns.coins(row.snipe) or "off",resale,row.rates,
        p.known and p.held or "?",p.known and p.listed or "?",p.known and row.room or "?"))
end

-- The dashboard and the paged list use the same scan and ordering.
function ns.dealRows()
    local rows, counts = {}, {ready=0, blocked=0, unknown=0}
    for item, path in pairs(ns.items()) do
        -- The backtick separates TSM group names. Include user-added items
        -- and skip anything moved out of the Deals tree.
        if path=="04 Deals" or path:match("^04 Deals`") then
            local id = tonumber(item:match("^i:(%d+)$"))
            if id and id>0 then
                local row = inspect(id)
                counts[row.state] = counts[row.state]+1
                rows[#rows+1] = row
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.state~=b.state then return order[a.state]<order[b.state] end
        if a.state=="ready" and a.low/a.shop~=b.low/b.shop then return a.low/a.shop<b.low/b.shop end
        return a.id<b.id
    end)
    return rows,counts
end

function ns.deals(args)
    args = (args or ""):lower():match("^%s*(.-)%s*$")
    local onlyReady = args=="ready" or args:match("^ready%s+")
    if onlyReady then args = args:gsub("^ready%s*","") end
    local page = args=="" and 1 or tonumber(args:match("^(%d+)$"))
    if not page or page<1 then return ns.say("Use /sgold deals [ready] [page]") end
    local rows, counts = ns.dealRows()
    if #rows==0 then return ns.say("No items under 04 Deals in this profile.") end
    local visible = onlyReady and counts.ready or #rows
    local pages = math.max(1,math.ceil(visible/pageSize))
    if page>pages then return ns.say("Choose a Deals page from 1 to "..pages..".") end
    ns.say(("04 Deals (%d)  %d ready, %d blocked, %d unknown  %s  page %d/%d"):format(
        #rows,counts.ready,counts.blocked,counts.unknown,ns.market() or "unknown market",page,pages))
    if visible==0 then return ns.say("Use /sgold deals to see why nothing qualifies.") end
    local first = (page-1)*pageSize+1
    for i=first,math.min(page*pageSize,visible) do show(rows[i]) end
    local nextPage = page<pages and ("  Next /sgold deals "..(onlyReady and "ready " or "")..(page+1)) or ""
    local fee = rows[first].breakEven and " Break-even resale assumes 5% cut and no lost deposits." or ""
    ns.say("Cached per item."..fee.." Verify price and quantity in a Shopping scan."..nextPage)
end

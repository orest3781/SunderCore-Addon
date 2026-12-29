-- Compare a whole purchase with per-unit TSM rules, without placing an order.
local _, ns = ...
local say,coins = ns.say,ns.coins
local function help()
    say("/sgold check <ID or link> <count> <stack cost> [resale each or auto] [lost deposits] [cut %] [profit goal]")
    say("Example /sgold check 2772 20 1g60s 12s 2s 5 10s  |  Use ? for unknown cost. Bare amounts are copper.")
end

-- Whole copper only. Reject duplicate, out-of-order or partly parsed units.
local function money(s)
    if not s or s=="" or #s>20 then return nil end
    local amount = 0
    if s:match("^%d+$") then amount=tonumber(s)
    else
        for _,unit in ipairs({"g","s","c"}) do
            local part,rest = s:match("^(%d+)"..unit.."(.*)$")
            if part then
                if tonumber(part)>100000000000 then return nil end
                amount=amount+tonumber(part)*(unit=="g" and 10000 or unit=="s" and 100 or 1)
                s=rest
            end
        end
        if s~="" then return nil end
    end
    if amount<=100000000000 then return amount end
    return nil
end
ns.money = money

local function postingRange(ask,low,high)
    if not ask or not low or not high or low<=0 or high<low then return "unknown" end
    if ask<low then return "below" end
    if ask>high then return "above" end
    return "within"
end

local function clean(text)
    return type(text)=="string" and text:match("^%s*(.-)%s*$"):lower() or ""
end

-- Work from this character's existing listings. Cost and lost deposits are
-- whole-lot totals. Compare the cached price against per-item posting rules.
function ns.relist(qtyText,costText,lostText,ask,floor,high,listed)
    if type(listed)~="number" or listed<0 or listed>=math.huge or listed%1~=0 then
        return nil,"Your listed quantity is unknown. Refresh stock."
    end
    if listed==0 then return nil,"This character has no listings for this item." end
    local qty = tonumber(clean(qtyText):match("^%d+$"))
    if not qty or qty<1 or qty>50000 then return nil,"Enter a quantity from 1 to 50000." end
    if qty>listed then return nil,"This character has only "..listed.." listed." end
    local cost = money(clean(costText))
    if not cost then return nil,"Enter total cost, e.g. 30s or 0." end
    local deposits = clean(lostText)
    local lost = deposits=="" and 0 or money(deposits)
    if not lost then return nil,"Enter lost deposits, e.g. 1s or 0." end
    if ask and ask<=0 then ask=nil end
    if ask and ask>9007199254740991/qty then return nil,"Lot value too large for an exact estimate." end
    local total = cost+lost
    -- The cut is applied once to the entire lot. Only the resale price per
    -- unit rounds up, so one copper less would fail to cover the total.
    local breakEven = math.ceil(total*100/(95*qty))
    return {qty=qty,cost=cost,lost=lost,breakEven=breakEven,
        profit=ask and ns.net(ask*qty,5)-total,range=postingRange(ask,floor,high)}
end

local function compare(kind,id,price,cost,qty)
    if not ns.operation(kind,id) then return kind.." off" end
    local result = kind.." max "..coins(price)
    if price and cost then
        if cost>price*qty then return result.." (over)" end
        return result.." (within)"
    end
    return result
end
local function posting(id,qty,ask,pos)
    local op = ns.operation("Auctioning",id)
    if not op then return say("No Auctioning rule. Check resale manually.") end
    local low,high = ns.price("auctioningopmin",id),ns.price("auctioningopmax",id)
    local cap,keep = ns.quantity(op.postCap,id),ns.quantity(op.keepQuantity,id)
    local note = "Posting floor "..coins(low)
    local range = postingRange(ask,low,high)
    if range=="unknown" then note=note..", range unknown"
    elseif range=="below" then note=note..", BELOW FLOOR"
    elseif range=="above" then note=note..", ABOVE MAX "..coins(high)..". Verify TSM reset price" end
    if not pos.known or not cap or not keep then return say(note.."  |  post room unknown") end
    local room = math.max(0,math.min(cap-pos.listed,pos.ownBag+qty-keep))
    say(note.."  |  capacity "..math.min(room,qty).." of "..qty.." after purchase (market cap "..cap..", keep "..keep..")")
end

function ns.check(args)
    local id,rest = ns.parseItem(args)
    if not id then return help() end
    local t={}
    for word in rest:lower():gmatch("%S+") do t[#t+1]=word end
    local qty = t[1] and tonumber(t[1]:match("^%d+$"))
    local cost = money(t[2])
    local auto = not t[3] or t[3]=="auto"
    local ask = money(t[3])
    local lost = money(t[4] or "0")
    local fee = tonumber((t[5] or "5"):match("^(%d+)%%?$"))
    local goal = money(t[6] or "0")
    if #t>6 or not qty or qty<1 or qty>50000 or (not cost and t[2]~="?" and t[2]~=nil)
        or (not auto and (not ask or ask==0)) or not lost or not fee or fee>100 or not goal then
        return help()
    end
    if auto then ask=ns.price("dbminbuyout",id) end
    local unit = cost and coins(math.floor(cost/qty)).." each" or "unknown cost"
    if cost and cost%qty~=0 then unit=unit.." + "..coins(cost%qty).." across stack" end
    say(qty.." x "..ns.name(id).." (base "..id..")  |  stack "..coins(cost).."  |  "..unit)
    local shopping = ns.operation("Shopping",id) and ns.price("shoppingopmax",id)
    say(compare("Shopping",id,shopping,cost,qty).."  |  "
        ..compare("Sniper",id,ns.price("sniperopmax",id),cost,qty))
    local p = ns.position(id)
    local room,target = ns.restock(id,p)
    say((p.market or "Unknown market").."  |  "..ns.summary(p))
    if room then
        local extra = qty-room
        say("Shopping target "..target..", room "..room..(extra>0 and "  |  OVER by "..extra or "  |  fits"))
    elseif target==0 then say("No Shopping restock limit.")
    else say("Shopping target or available room unknown.") end
    if not ask then return say("No cached AH minimum. Profit unknown. Add a resale price per item.") end
    if ask*qty>9007199254740991 then return say("Stack value too large for an exact comparison.") end
    posting(id,qty,ask,p)
    local proceeds = ns.net(ask*qty,fee)
    local available = proceeds-lost
    say((auto and "Cached minimum " or "Manual resale ")..coins(ask).." each  |  if all sell, "
        ..coins(proceeds).." after "..fee.."% cut, less "..coins(lost).." lost deposits.")
    local profit = cost and available-cost
    local limit = available-goal
    local budget = limit>=0 and ("profit ceiling "..coins(limit).." ("..coins(math.floor(limit/qty)).." each)")
        or "unreachable even at zero cost"
    say("Projected profit "..(profit and coins(profit) or "unknown").."  |  goal "..coins(goal)..", "..budget)
    if shopping and limit>=0 then
        say("Shopping stack ceiling "..coins(shopping*qty).."  |  lower price limit "..coins(math.min(limit,shopping*qty))
            ..(room and room<qty and "  |  stack exceeds target" or ""))
    end
end

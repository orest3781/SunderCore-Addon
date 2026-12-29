-- One optional cost record per character, market and base item. WoW owns
-- persistence via SavedVariablesPerCharacter. Nothing is saved on a preview.
local _,ns=...
local function integer(n,max)
    return type(n)=="number" and n>=0 and n<=max and n==math.floor(n)
end
local function valid(lot)
    return type(lot)=="table" and integer(lot.qty,50000) and lot.qty>0
        and integer(lot.cost,100000000000) and integer(lot.lost,100000000000)
        and integer(lot.listed,9007199254740991) and lot.listed>=lot.qty
        and (lot.key==nil or type(lot.key)=="string")
end
local function book(market,player,create)
    if not market or not player then return nil,"Character or market unknown." end
    local db=SundercoreGoldLots
    if db==nil then
        if not create then return {} end
        db={version=1,entries={}}
        SundercoreGoldLots=db
    end
    local key=market.."\031"..player
    if type(db)~="table" or db.version~=1 or type(db.entries)~="table"
        or (db.entries[key]~=nil and type(db.entries[key])~="table") then
        return nil,"Unrecognized lot data. No changes."
    end
    if create and not db.entries[key] then db.entries[key]={} end
    return db.entries[key] or {}
end

-- Read only the client's existing owner cache. Aggregate *all* active IDs
-- for a base item, since TSM does not identify which stack the player meant.
-- A failed or partial lookup cannot establish that the auctions are the same.
local function owned()
    local ah=C_AuctionHouse
    local rows={}
    for i=1,ah.GetNumOwnedAuctions() do
        local a=ah.GetOwnedAuctionInfo(i)
        if a and a.status==0 then
            local id=a.itemKey and a.itemKey.itemID
            if id and integer(a.quantity,50000) and a.quantity>0
                and integer(a.auctionID,9007199254740991) and a.auctionID>0 then
                local row=rows[id] or {count=0}
                row.count=row.count+a.quantity
                row[#row+1]=("%.0f/%d"):format(a.auctionID,a.quantity)
                rows[id]=row
            end
        end
    end
    return rows
end
function ns.ownedAuctions()
    if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions and C_AuctionHouse.GetOwnedAuctionInfo then
        local ok,rows=pcall(owned)
        if ok then return rows end
    end
    return {}
end
local function identity(auctions,id,listed)
    local row=auctions[id]
    if not row or row.count~=listed then return end
    table.sort(row)
    return table.concat(row,",")
end

-- Observe even zero stock. If a sale is seen, returning to the original
-- count later must not silently re-enable the old cost basis.
function ns.lotState(market,player,id,listed,auctions)
    local state={market=market,player=player,id=id,listed=listed,key=identity(auctions,id,listed)}
    local entries,err=book(market,player)
    local lot=entries and entries[id]
    if not entries then state.error=err
    elseif lot~=nil then
        if valid(lot) then
            if lot.listed~=listed or lot.key~=state.key then lot.review=true end
            state.saved=lot
        else state.error="Invalid lot record. Use /sgold forget "..id.." to remove it." end
    end
    return state
end

-- Recheck the owner and count on explicit writes in case the player sold
-- something or changed profiles while the calculator was open.
function ns.saveLot(state,value)
    local market,player=ns.market()
    if market~=state.market or player~=state.player or TSM_API.GetActiveProfile()~=ns.profile then
        return nil,"Character, market or profile changed. Reopen the dashboard."
    end
    local ok,n=pcall(TSM_API.GetAuctionQuantity,"i:"..state.id)
    if not ok or n~=state.listed or identity(ns.ownedAuctions(),state.id,n)~=state.key then
        if state.saved then state.saved.review=true end
        return nil,"Listings changed or unavailable. Refresh before saving."
    end
    local lot={qty=value.qty,cost=value.cost,lost=value.lost,listed=n,key=state.key}
    if not valid(lot) or state.error then return nil,"Check the lot and refresh." end
    local entries,err=book(market,player,true)
    if not entries then return nil,err end
    entries[state.id],state.saved=lot,lot
    return true
end

-- Plain edit-box text, independent of TSM's display icons and color codes.
function ns.lotMoney(n)
    if n==0 then return "0" end
    return (n>=10000 and math.floor(n/10000).."g" or "")
        ..(n%10000>=100 and (math.floor(n/100)%100).."s" or "")
        ..(n%100>0 and math.floor(n%100).."c" or "")
end

function ns.forgetLot(state)
    local market,player=ns.market()
    if market~=state.market or player~=state.player then return nil,"Reopen on the original character." end
    local entries,err=book(market,player)
    if not entries then return nil,err end
    entries[state.id],state.saved=nil,nil
    return true
end

-- Also allow cleanup after the last listing sells and leaves Listed.
function ns.lotCommand(cmd,args)
    local market,player=ns.market()
    local entries,err=book(market,player)
    if not entries then return ns.say(err) end
    if cmd=="forget" then
        local id,rest=ns.parseItem(args)
        if not id or rest~="" then return ns.say("Use /sgold forget <item ID or link>.") end
        if entries[id]==nil then return ns.say("No remembered lot for this item.") end
        entries[id]=nil
        ns.closeDashboard()
        return ns.say("Forgot "..ns.name(id).." ("..id..") for "..player..".")
    end
    local ids={}
    for id in pairs(entries) do
        if integer(id,2147483647) and id>0 then ids[#ids+1]=id end
    end
    local page=args=="" and 1 or tonumber(args:match("^%d+$"))
    if not page or page<1 or page>math.max(1,math.ceil(#ids/8)) then
        return ns.say("Use /sgold lots [page].")
    end
    if #ids==0 then return ns.say("No remembered lots. Use Relist on /sgold dash listed.") end
    table.sort(ids)
    ns.say(player.."  |  "..market.."  |  Remembered lots  "..page.."/"..math.ceil(#ids/8))
    for i=(page-1)*8+1,math.min(#ids,page*8) do
        local id=ids[i]
        local lot=entries[id]
        local detail=valid(lot) and (lot.qty.." units, cost "..ns.coins(lot.cost)..", lost deposits "..ns.coins(lot.lost)
            ..(lot.review and "  |  Review" or "")) or "Invalid record"
        ns.say(ns.name(id).." ("..id..")  |  "..detail)
    end
    ns.say("Use /sgold forget <item ID> to remove one remembered lot.")
end

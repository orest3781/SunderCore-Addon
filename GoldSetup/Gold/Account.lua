-- Sundercore Gold. The TSM builder is required only for first installation.
local _, ns = ...
local install, target = SundercoreGoldInstallV1, ns.profile
SundercoreGoldInstallV1 = nil
local say,coins,itemName,value = ns.say,ns.coins,ns.name,ns.price
local function profileSet()
    local t = {}
    for _, name in ipairs(TSM_API.GetProfiles({})) do t[name]=true end
    return t
end
local function mappings()
    local map = TradeSkillMasterDB._currentProfile
    local current = TradeSkillMasterDB["g@ @internalData@lastCharacter"]
    assert(type(map)=="table" and current and map[current]==TSM_API.GetActiveProfile(),
        "TSM character data is not ready. Try /sgold use after login.")
    return map,current
end
local function status()
    local map = mappings()
    local total, shared = 0, 0
    for _, name in pairs(map) do
        total = total + 1
        if name==target then shared = shared+1 end
    end
    say(TSM_API.GetActiveProfile().."  |  "..shared.."/"..total.." characters on the shared profile.")
    say("/sgold plan, prices [item], stock <item>, deals [ready] [page], watch [item], craft <output>, check <item> <count> <stack cost>")
    say("Use IDs or shift-click links. Try /sgold check 2772 20 1g60s. Profile controls /sgold restore and /sgold use.")
end
local function switch(name)
    if TSM_API.GetActiveProfile()~=name then TSM_API.SetActiveProfile(name) end
    assert(TSM_API.GetActiveProfile()==name,"TSM could not change profiles.")
end
local function apply(enable, quiet)
    local map, current = mappings()
    local state, profiles = SundercoreGoldDB, profileSet()
    assert(not state or (state.version==1 and type(state.previous)=="table"),"Unrecognized backup. No changes.")
    if not enable and not state then return say("There is no saved profile mapping to restore.") end
    if enable and not state then
        assert(not profiles[target],"A profile already uses that name. Nothing was overwritten.")
        assert(install,"The setup file is missing. Run the Sundercore Gold installer, then restart WoW.")
    elseif enable then
        assert(profiles[target],"Shared profile missing or renamed. Use /sgold restore to stop sharing.")
    end
    local before, previous, changed = CopyTable(map), state and CopyTable(state.previous) or {}, 0
    local nextMap = {}
    for key, name in pairs(before) do
        local dest = name
        if enable then
            if name~=target then previous[key]=name end
            dest=target
        elseif name==target then
            dest=previous[key] or "Default"
            assert(profiles[dest],"Missing original profile "..dest..". Restore cancelled.")
        end
        nextMap[key]=dest
        if dest~=name then changed=changed+1 end
    end
    if changed==0 and state and state.enabled==enable then
        if not quiet then status() end
        return
    end
    local ok, err = pcall(function()
        if enable and not profiles[target] then install(ns) end
        -- The active character needs the native UI callbacks. TSM has no public
        -- inactive-character setter. Update only its existing profile-name entries.
        switch(nextMap[current])
        for key, dest in pairs(nextMap) do if key~=current then map[key]=dest end end
        for key, dest in pairs(nextMap) do assert(map[key]==dest,"Profile mapping failed") end
    end)
    if not ok then
        for key, name in pairs(before) do if key~=current then map[key]=name end end
        switch(before[current])
        error(err,0)
    end
    SundercoreGoldDB = {version=1, previous=previous, enabled=enable}
    if enable then
        say("Shared profile ready. Use /sgold plan to check stock before buying.")
    else
        say("Previous profiles restored. Automatic sharing is off. Use /sgold use to rejoin.")
    end
    status()
end
local function prices(id)
    if id then say("Base ID "..id..". Prices cover all variants, including different suffixes.")
    else say("Supplies. For resale items use /sgold deals.") end
    say("Per item  |  Sniper / Shopping / posting floor / last AH minimum")
    for _, i in ipairs(id and {id} or {2592,4306,4338,14047,1015,11176,11174,11291,2841,6358,2318}) do
        say(itemName(i).."  "..coins(value("sniperopmax",i)).." / "..coins(value("shoppingopmax",i))
            .." / "..coins(value("auctioningopmin",i)).." / "..coins(value("dbminbuyout",i)))
    end
end
local function plan()
    local list,skipped = {},{}
    local function skip(reason) skipped[reason]=(skipped[reason] or 0)+1 end
    for str in pairs(ns.items()) do
        local id = tonumber(str:match("^i:(%d+)$"))
        local op = id and ns.operation("Auctioning",id)
        if op then
            local cap,keep = ns.quantity(op.postCap,id),ns.quantity(op.keepQuantity,id)
            local ok,bag = pcall(TSM_API.GetBagQuantity,str)
            if not ok or not bag then skip("unknown stock")
            elseif bag>0 and (not cap or not keep) then skip("unknown limits")
            elseif bag>0 and bag<=keep then skip("reserved")
            elseif bag>0 then
                local p = ns.position(id)
                if not p.known then skip("unknown stock")
                elseif cap<=p.listed then skip("posting cap full")
                else
                    local qty = math.min(bag-keep,cap-p.listed)
                    local price = value("dbminbuyout",id)
                    local floor,high = value("auctioningopmin",id),value("auctioningopmax",id)
                    if price and high and price>high then
                        price=({minPrice=floor,maxPrice=high,normalPrice=value("auctioningopnormal",id)})[op.aboveMax]
                    end
                    if price and floor and high and price>=floor and price<=high then
                        list[#list+1]={id=id,qty=qty,price=price,net=ns.net(qty*price)}
                    elseif price and floor and price<floor then skip("below floor")
                    else skip("price or range unavailable")
                    end
                end
            end
        end
    end
    table.sort(list,function(a,b)return a.net>b.net end)
    if #list>0 then
        say("In bags, estimated proceeds after 5% if sold. Check a Post Scan before listing.")
        for i=1,math.min(5,#list) do
            local v=list[i]
            say(v.qty.." x "..itemName(v.id).." at "..coins(v.price).." each, about "..coins(v.net).." back.")
        end
    else
        say("No eligible listings in these bags.")
    end
    if next(skipped) then
        local notes={}
        for reason,total in pairs(skipped) do notes[#notes+1]=total.." "..reason end
        table.sort(notes)
        say("Items skipped  |  "..table.concat(notes,", "))
    end
    say("Starter supplies  |  "..(ns.market() or "Market unknown").."  |  held includes bank and mail")
    for _, id in ipairs({2592,1015,11174,11176,11291}) do
        local p = ns.position(id)
        say(itemName(id).." ("..id..")  "..ns.summary(p).."  |  Shopping up to "..coins(value("shoppingopmax",id)))
    end
    say("Use /sgold stock 2592 to locate wool, /sgold deals for resale and /sgold check for stack profit.")
end

local function busy()
    return InCombatLockdown() or (AuctionHouseFrame and AuctionHouseFrame:IsShown())
        or (AuctionFrame and AuctionFrame:IsShown())
end
local function command(msg)
    local cmd,arg = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd=="use" or cmd=="setup" or cmd=="restore" then
        if busy() then return say("Close the AH and leave combat before switching profiles.") end
        return apply(cmd~="restore",false)
    end
    if cmd=="watch" then return ns.watch(arg) end
    if cmd=="stock" or cmd=="prices" then
        local id,rest = ns.parseItem(arg)
        if cmd=="stock" then return ns.stock(rest=="" and id or nil) end
        if arg~="" and (not id or rest~="") then return say("Use /sgold prices [item ID or link].") end
        if TSM_API.GetActiveProfile()==target then return prices(id) end
    end
    local action = ({plan=plan,check=ns.check,deals=ns.deals,craft=ns.craft})[cmd]
    if action or cmd=="prices" then
        if TSM_API.GetActiveProfile()~=target then
            return say("This command needs the Sundercore Gold profile. /sgold use enables account sharing.")
        end
        return action(arg)
    end
    status()
end
local function safe(fn,...)
    local ok, err = pcall(fn,...)
    if not ok then say("Check setup. "..tostring(err)) end
end

local frame = CreateFrame("Frame")
local function login()
    SLASH_SUNDERCOREGOLD1 = "/sgold"
    SLASH_SUNDERCOREGOLD2 = "/scathegold"
    SlashCmdList.SUNDERCOREGOLD = function(msg) safe(command,msg) end
    if SundercoreGoldDB and not SundercoreGoldDB.enabled then return end
    if busy() then
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
        return
    end
    frame:UnregisterAllEvents()
    apply(true,true)
end
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent",function() C_Timer.After(1,function()safe(login)end) end)

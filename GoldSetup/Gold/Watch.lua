-- Account-wide watch entries, partitioned by TSM faction + ruleset.
local _,ns = ...
local function help()
    ns.say("Use /sgold watch <ID or link>, /sgold watch list [page] or /sgold watch remove <ID, link or #number>.")
end

-- Match the random property in field 7 and explicit bonus IDs after field 13.
-- Ignore the unique item instance, durability, link level and socket contents.
local function variant(id,link)
    local payload = link and link:match("item:([%d:%-]+)")
    local compact = link and link:match("^i:([%d:%-]+)$")
    local fields = {}
    for part in ((payload or compact or "")..":"):gmatch("([^:]*):") do
        fields[#fields+1]=part
    end
    local suffix = tonumber(fields[compact and 2 or 7]) or 0
    local offset = compact and 3 or 13
    local count = tonumber(fields[offset]) or 0
    local bonuses = {}
    if count>0 and count<=#fields-offset then
        for i=1,count do
            local bonus = tonumber(fields[offset+i])
            if bonus and bonus>0 then bonuses[#bonuses+1]=bonus end
        end
    end
    table.sort(bonuses)
    local detail = {}
    if suffix~=0 then detail[#detail+1]="suffix "..suffix end
    if #bonuses>0 then detail[#detail+1]="bonus "..table.concat(bonuses,"/") end
    local label = #detail>0 and table.concat(detail,", ") or "base ID only"
    return id.." "..label,label
end

function ns.watchAge(start,now)
    local seconds = now-start
    if seconds<3600 then return "under 1 hour" end
    local count,unit = math.floor(seconds/3600),"hour"
    if count>=24 then count,unit=math.floor(count/24),"day" end
    return count.." "..unit..(count==1 and "" or "s")
end

local function describe(row,now)
    local label = row.name or ns.name(row.id)
    return ("#%d %s (%d, %s)  |  %s watched"):format(
        row.number,label,row.id,row.detail,ns.watchAge(row.start,now))
end

function ns.watch(args)
    local market = ns.market()
    if not market then return ns.say("TSM market unknown. Try /sgold watch after login.") end
    local now = GetServerTime and GetServerTime() or time()
    local db = SundercoreGoldWatchDB
    if db and (type(db)~="table" or db.version~=1 or type(db.markets)~="table") then
        return ns.say("Unrecognized watchlist. No changes.")
    end
    local data = db and db.markets[market] or {entries={},nextNumber=1}
    local cmd,rest = args:match("^(%S*)%s*(.-)%s*$")
    cmd=cmd:lower()
    if cmd=="" or cmd=="list" then
        local page = rest=="" and 1 or tonumber(rest:match("^%d+$"))
        local rows={}
        for _,row in pairs(data.entries) do rows[#rows+1]=row end
        if #rows==0 then
            ns.say("No watches on "..market..". Shift-click a rare item after /sgold watch.")
            return help()
        end
        table.sort(rows,function(a,b) return a.number<b.number end)
        local pages = math.ceil(#rows/5)
        if not page or page<1 or page>pages then return ns.say("Choose a watch page from 1 to "..pages..".") end
        ns.say(market.."  |  watches "..page.."/"..pages.."  |  Stock and cached minimum cover ALL variants of each base ID.")
        for i=5*(page-1)+1,math.min(#rows,5*page) do
            local row = rows[i]
            local pos = ns.position(row.id)
            local stock = pos.known and ("held "..pos.held..", listed "..pos.listed) or "stock unknown"
            ns.say(describe(row,now).."  |  base "..stock..", min "..ns.coins(ns.price("dbminbuyout",row.id)))
        end
        ns.say("Remove one with /sgold watch remove #number."..(page<pages and " Next /sgold watch list "..(page+1) or ""))
        return
    end
    local remove = cmd=="remove"
    local ref = (remove or cmd=="add") and rest or args
    local number = remove and tonumber(ref:match("^#(%d+)$"))
    local id,tail,link = ns.parseItem(ref)
    local key,detail
    if number then
        for k,row in pairs(data.entries) do if row.number==number then key=k break end end
    elseif id and tail=="" then key,detail=variant(id,link)
    else return help() end
    local row=data.entries[key]
    if remove then
        if not row then return ns.say("No exact watch on "..market..". Use /sgold watch to find its #number.") end
        data.entries[key]=nil
        return ns.say("Removed "..describe(row,now).." from "..market..".")
    end
    if row then return ns.say("Already watching "..describe(row,now).." on "..market..".") end
    local name = link and link:match("|h%[([^%]|]+)%]|h")
    row = {number=data.nextNumber,start=now,id=id,detail=detail,name=name}
    data.entries[key]=row
    data.nextNumber=data.nextNumber+1
    if not db then db={version=1,markets={}} SundercoreGoldWatchDB=db end
    db.markets[market]=data
    ns.say("Watching "..describe(row,now).." on "..market..". /sgold watch lists all entries.")
end

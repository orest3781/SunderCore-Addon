-- Opening and Refresh read market data. Saving a lot also checks ownership.
local _,ns=...
local window
local pageSize=8
local width,height=827,446
local staleAfter=180
local function now() return GetServerTime and GetServerTime() or time() end
local filters={"Overview","Ready","Listed","Free","Watches","All"}
local states={ready="Ready",blocked="Blocked",unknown="Unknown"}
local function snapshot()
    local market,player=ns.market()
    local result={market=market,player=player,held=0,listed=0,free=0,unknown=0,reserves=0,at=now()}
    for _,key in ipairs(filters) do result[key]={} end
    local deals,counts=ns.dealRows()
    local rows,byId={},{}
    local auctions
    local function add(id,deal)
        if byId[id] then return byId[id] end
        local p=deal and deal.position or ns.position(id)
        local row={id=id,p=p,deal=deal,rank=#rows+1}
        row.name=ns.name(id).." ("..id..")"
        if deal then row.low=deal.low else row.low=ns.price("dbminbuyout",id) end
        row.post=ns.posting(id,p,row.low)
        if p.ownListed and p.ownListed>0 and not auctions then auctions=ns.ownedAuctions() end
        if SundercoreGoldLots~=nil or (p.ownListed and p.ownListed>0) then
            row.lot=ns.lotState(market,player,id,p.ownListed,auctions or {})
        end
        if p.known then
            result.held=result.held+p.held
            result.listed=result.listed+p.listed
            row.free=row.post.free
            if row.free then result.free=result.free+row.free
            else result.reserves=result.reserves+1 end
            if deal then row.room=deal.room
            else row.room=ns.restock(id,p) end
        else result.unknown=result.unknown+1 end
        row.status=deal and states[deal.state] or (p.known and "Stock" or "Unknown")
        row.priority=row.status=="Ready" and 1 or (not p.known and row.low and 2)
            or (p.known and p.listed>0 and 3) or (p.known and p.held>0 and 4) or 5
        byId[id]=row
        rows[#rows+1]=row
        return row
    end
    for _,deal in ipairs(deals) do add(deal.id,deal) end
    for item in pairs(ns.items()) do
        local id=tonumber(item:match("^i:(%d+)$"))
        if id and id>0 then add(id) end
    end
    -- Only the Watches tab has a row per suffix. Totals count a base ID once.
    local db=SundercoreGoldWatchDB
    local watches=type(db)=="table" and db.version==1 and db.markets and db.markets[market]
    if watches then
        local sorted={}
        for _,watch in pairs(watches.entries) do sorted[#sorted+1]=watch end
        table.sort(sorted,function(a,b) return a.number<b.number end)
        for _,watch in ipairs(sorted) do
            local row=add(watch.id)
            result.Watches[#result.Watches+1]={row=row,watch=watch,age=ns.watchAge(watch.start,result.at)}
        end
    end
    table.sort(rows,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.priority==1 then return a.rank<b.rank end
        if (a.p.listed or 0)~=(b.p.listed or 0) then return (a.p.listed or 0)>(b.p.listed or 0) end
        return a.id<b.id
    end)
    for _,row in ipairs(rows) do
        local entry={row=row}
        local function insert(key) local list=result[key] list[#list+1]=entry end
        insert("All")
        if row.priority<5 then insert("Overview") end
        if row.status=="Ready" then insert("Ready") end
        if row.p.known and row.p.listed>0 then insert("Listed") end
        if row.free and row.free>0 then insert("Free") end
    end
    result.ready=counts.ready
    return result
end

local function values(entry,filter)
    local r,w=entry.row,entry.watch
    local p,d=r.p,r.deal
    local name=w and ("#"..w.number.." "..(w.name or ns.name(r.id))) or r.name
    local room=p.known and (r.room or "-") or "?"
    local extra=d and d.breakEven and ns.coins(d.breakEven) or "-"
    local status=entry.age or r.status
    if filter=="Listed" then
        extra,status=p.ownListed,r.post.label
    elseif filter=="Free" then
        extra,status=r.post.price and ns.coins(r.post.price) or "-",r.post.label
    end
    return {name,r.free or "?",p.held or "?",p.listed or "?",room,
        r.low and ns.coins(r.low) or "-",extra,status}
end

local function summary(data)
    if data.unknown>0 and data.unknown==#data.All then
        return "All items have unknown stock. Check TSM, then refresh. No restock suggestions."
    end
    local note=""
    if data.unknown>0 then note="  |  "..data.unknown.." unknown stock" end
    if data.reserves>0 then note=note.."  |  "..data.reserves.." unknown reserves" end
    return ("Profile + watches    Free %d    Held %d    Listed %d    |    %d ready"):format(
        data.free,data.held,data.listed,data.ready)..note
end

local function background(parent,r,g,b,a)
    local tex=parent:CreateTexture(nil,"BACKGROUND")
    tex:SetAllPoints()
    tex:SetColorTexture(r,g,b,a)
end
local function label(parent,x,y,width,height,font,align)
    local f=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    f:SetSize(width,height)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end
local function button(parent,text,x,y,width,action)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,24)
    b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    b:SetText(text)
    b:SetScript("OnClick",action)
    return b
end
local function enable(button,active)
    if active then button:Enable() else button:Disable() end
end
local headings={"Item","Free","Held","Listed","Room","Buyout","Break-even","Buying"}
local widths={186,51,51,51,51,115,116,174}
local function cells(parent,font)
    local result,x={},0
    for i,width in ipairs(widths) do
        result[i]=label(parent,x+4,0,width-8,26,font,(i==1 or i==8) and "LEFT" or "RIGHT")
        x=x+width
    end
    return result
end
local function hint(ui,entry)
    if not entry then
        ui.hint:SetText(ui.filter=="Listed" and "Listed includes alts. Relist estimates your own lot only. Bag posting applies to spare units in your bags."
            or ui.filter=="Free" and "Free = bags less reserves. Hover for details. Check custom undercuts and resets in a TSM Post Scan."
            or ui.filter=="Watches" and "Base stock and prices cover all variants. Hover for the exact watch."
            or "Free = your bags less reserves. Held includes alts, bank and mail. Room = Shopping units left.")
        return
    end
    local r,w=entry.row,entry.watch
    local note=ns.summary(r.p)
    if w then note=w.detail.."  |  "..entry.age.." watched  |  base values for all variants"
    elseif ui.filter=="Free" or ui.filter=="Listed" then note=r.post.detail
    else
        if r.deal then note=r.deal.reason.."  |  "..note end
        note=note.."  |  "..r.post.label
    end
    ui.hint:SetText(r.name.."  |  "..note)
end
-- This age measures our snapshot, never the underlying AuctionDB scan.
local function updateAge(ui)
    local elapsed=now()-ui.data.at
    local minute=math.floor(elapsed/60)
    if ui.minute==minute then return end
    ui.minute=minute
    if elapsed<0 then
        ui.age:SetText("Age unknown - refresh")
    else
        local when=minute==0 and "just now" or minute.." min ago"
        ui.age:SetText((elapsed>=staleAfter and "Stale  |  " or "").."Refreshed "..when)
    end
    if elapsed<0 or elapsed>=staleAfter then ui.age:SetTextColor(1,.69,.33)
    else ui.age:SetTextColor(.80,.88,.94) end
end

local ranges={below="Below floor",above="Above max",unknown="Range unknown",within="Within range"}
local function calculate(panel)
    local r=panel.row
    if not r then return end
    local v,err=ns.relist(panel.qty:GetText(),panel.cost:GetText(),panel.lost:GetText(),
        r.low,r.post.floor,r.post.high,r.p.ownListed)
    local state=r.lot
    local saved=state.saved
    local review=saved and saved.review
    local edited=saved and (not v or v.qty~=saved.qty or v.cost~=saved.cost or v.lost~=saved.lost)
    panel.save:SetText(review and "Confirm Lot" or saved and "Update Lot" or "Remember This Lot")
    panel.value=v
    enable(panel.save,v and not state.error and not panel.problem and (not saved or review or edited))
    if saved then panel.forget:Show() else panel.forget:Hide() end
    local info=state.error or ("Save these totals for "..state.player.." only.")
    if review then
        local why="Listing history changed"
        if saved.listed~=state.listed then
            why="Listed "..saved.listed.." then, "..state.listed.." now"
        elseif saved.key~=state.key then
            why=not state.key and "Auction IDs unavailable" or (saved.key and "Auction IDs changed" or "Auction IDs now available")
        end
        info="Review "..state.player.."'s lot  |  "..why
    elseif saved then
        info=(edited and "Unsaved edits" or "Remembered").." for "..state.player
            ..(state.key and "  |  Auction IDs checked" or "  |  Count only, verify the lot")
    end
    panel.memory:SetText(info)
    if panel.problem or review then
        v=nil
        err=panel.problem or err or "Listings changed. Check the character, quantity, total cost and lost deposits, then confirm."
    end
    panel.breakEven:SetText(v and "Break-even each  "..ns.coins(v.breakEven) or "")
    panel.range:SetText(v and ranges[v.range] or "")
    panel.profit:SetText(v and "Projected profit  "..(v.profit and ns.coins(v.profit) or "unknown") or "")
    if v and v.profit and v.profit>=0 then panel.profit:SetTextColor(.47,.94,.78)
    else panel.profit:SetTextColor(1,.69,.33) end
    if v and v.range=="within" then panel.range:SetTextColor(.47,.94,.78)
    else panel.range:SetTextColor(1,.69,.33) end
    panel.message:SetText(err or (not r.low and "No cached buyout. Update TSM, then refresh to see profit."
        or v.range=="above" and "This estimate uses the buyout. Check the TSM reset price before cancelling."
        or v.range=="below" and "The cached buyout is below your posting floor. Check your Auctioning rule."
        or v.range=="unknown" and "No verified posting range. Check your Auctioning rule."
        or "Verify the price, quantity and deposit before cancelling. This estimate never changes an auction."))
end

local function closeLot(ui)
    local panel=ui.panel
    panel.row,panel.value,panel.problem=nil,nil,nil
    panel:Hide()
    ui.list:Show()
end
local function openLot(ui,r)
    local panel=ui.panel
    -- Preserve inputs only when refreshing the same item on this character.
    if not panel.row or panel.row.id~=r.id then
        panel.row=nil
        local saved=r.lot.saved
        panel.qty:SetText(tostring(saved and saved.qty or r.p.ownListed))
        panel.cost:SetText(saved and ns.lotMoney(saved.cost) or "")
        panel.lost:SetText(saved and ns.lotMoney(saved.lost) or "0")
    end
    panel.problem=nil
    panel.row=r
    panel.title:SetText("Relist estimate  |  "..r.name)
    panel.stock:SetText(r.lot.player.."  |  "..r.p.ownListed.." listed. Enter one lot's totals, e.g. 30s or 1g20s. Bare numbers are copper.")
    panel.ask:SetText("Buyout each  "..ns.coins(r.low))
    panel.floor:SetText("Floor  "..ns.coins(r.post.floor))
    panel.high:SetText("Maximum  "..ns.coins(r.post.high))
    ui.list:Hide()
    panel:Show()
    calculate(panel)
end

local function createCalculator(ui)
    local panel=CreateFrame("Frame",nil,ui)
    panel:SetSize(width-32,340)
    panel:SetPoint("TOPLEFT",ui,"TOPLEFT",16,-100)
    panel:Hide()
    panel.title=label(panel,4,4,620,26,"GameFontNormalLarge")
    button(panel,"Back to Listed",657,4,138,function() closeLot(ui) end)
    panel.stock=label(panel,4,38,785,22,"GameFontHighlightSmall")
    local fields={}
    local function input(key,caption,x)
        label(panel,x,70,240,20,"GameFontNormal"):SetText(caption)
        local box=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
        box:SetAutoFocus(false)
        box:SetSize(214,26)
        box:SetPoint("TOPLEFT",panel,"TOPLEFT",x+6,-94)
        box:SetScript("OnTextChanged",function() calculate(panel) end)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        box:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
        local index=#fields+1
        box:SetScript("OnTabPressed",function()
            local nextBox=fields[index%#fields+1]
            nextBox:SetFocus()
            nextBox:HighlightText()
        end)
        fields[index],panel[key]=box,box
    end
    input("qty","Lot quantity",8)
    input("cost","Original lot cost",272)
    input("lost","Lost deposits incl. cancellation",536)
    panel:SetScript("OnHide",function()
        for _,box in ipairs(fields) do box:ClearFocus() end
    end)
    local function metric(x,y) return label(panel,x,y,253,26,"GameFontHighlight") end
    panel.save=button(panel,"Remember This Lot",8,136,162,function()
        if not panel.value then return end
        local _,err=ns.saveLot(panel.row.lot,panel.value)
        panel.problem=err
        calculate(panel)
    end)
    panel.forget=button(panel,"Forget Lot",178,136,105,function()
        local _,err=ns.forgetLot(panel.row.lot)
        if err then panel.problem=err
        else
            panel.cost:SetText("")
            panel.lost:SetText("0")
            panel.qty:SetText(tostring(panel.row.p.ownListed))
        end
        calculate(panel)
    end)
    panel.memory=label(panel,293,136,494,24,"GameFontNormal")
    panel.ask,panel.floor,panel.high=metric(8,172),metric(272,172),metric(536,172)
    panel.breakEven,panel.profit,panel.range=metric(8,205),metric(272,205),metric(536,205)
    panel.message=label(panel,8,239,778,24,"GameFontNormal")
    label(panel,8,272,778,21,"GameFontHighlightSmall"):SetText(
        "Profit assumes a full sale at the cached buyout less 5%, lot cost and lost deposits. TSM scan age unknown.")
    label(panel,8,298,778,21,"GameFontHighlightSmall"):SetText(
        "One remembered lot per base item in this market, across variants. Use /sgold lots to review saved costs after a sale.")
    return panel
end

local function render(ui)
    local list=ui.data[ui.filter]
    local pages=math.max(1,math.ceil(#list/pageSize))
    ui.page=math.max(1,math.min(ui.page,pages))
    ui.market:SetText(ui.data.market or "Unknown market")
    ui.summary:SetText(summary(ui.data))
    ui.pageText:SetText(("%d items   |   %d / %d"):format(#list,ui.page,pages))
    enable(ui.previous,ui.page>1)
    enable(ui.next,ui.page<pages)
    for name,tab in pairs(ui.tabs) do enable(tab,ui.filter~=name) end
    local listed,free=ui.filter=="Listed",ui.filter=="Free"
    ui.head[7]:SetText(listed and "Yours" or free and "Est. each" or headings[7])
    ui.head[8]:SetText((listed or free) and "Bag posting" or ui.filter=="Watches" and "Watched" or headings[8])
    ui.empty:SetText(#list>0 and "" or (ui.filter=="Watches" and "Add a watch with /sgold watch and an item link."
        or "No matching items. Try All or refresh after updating TSM."))
    for i,slot in ipairs(ui.slots) do
        local entry=list[(ui.page-1)*pageSize+i]
        slot.entry=entry
        if entry then
            local v=values(entry,ui.filter)
            for j,cell in ipairs(slot.cells) do cell:SetText(tostring(v[j])) end
            if listed and entry.row.p.ownListed>0 then slot.relist:Show() else slot.relist:Hide() end
            local status=slot.cells[8]
            if v[8]=="Ready" or ((free or listed) and entry.row.post.qty) then status:SetTextColor(.47,.94,.78)
            elseif v[8]=="Blocked" or free or listed then status:SetTextColor(1,.76,.45)
            else status:SetTextColor(.83,.88,.94) end
            slot:Show()
        else slot:Hide() end
    end
    hint(ui)
end
local function refresh(ui)
    if TSM_API.GetActiveProfile()~=ns.profile then
        ui:Hide()
        return ns.say("The dashboard needs the Sundercore Gold profile.")
    end
    local selected=ui.panel.row
    local prior=ui.data
    ui.data=snapshot()
    ui.minute=nil
    updateAge(ui)
    render(ui)
    if selected then
        for _,entry in ipairs(ui.data.Listed) do
            local r=entry.row
            if prior.market==ui.data.market and prior.player==ui.data.player and r.id==selected.id and r.p.ownListed>0 then
                return openLot(ui,r)
            end
        end
        closeLot(ui)
        ui.hint:SetText("Your listing is no longer confirmed. Check stock and refresh before relisting.")
    end
    return true
end

local function createWindow()
    local ui=CreateFrame("Frame","SundercoreGoldDashboard",UIParent)
    ui:Hide()
    ui:SetSize(width,height)
    ui:SetPoint("CENTER")
    ui:SetFrameStrata("DIALOG")
    ui:SetClampedToScreen(true)
    ui:SetMovable(true)
    ui:EnableMouse(true)
    ui:RegisterForDrag("LeftButton")
    ui:SetScript("OnDragStart",function(self) self:StartMoving() end)
    ui:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="SundercoreGoldDashboard" end
    background(ui,.045,.072,.107,.98)
    label(ui,20,10,180,24,"GameFontNormalLarge"):SetText("Sundercore Gold")
    ui.market=label(ui,204,10,187,24,"GameFontHighlight")
    ui.age=label(ui,394,10,245,24,"GameFontHighlight","RIGHT")
    button(ui,"Refresh",651,10,86,function() refresh(ui) end)
    button(ui,"Close",743,10,68,function() ui:Hide() end)
    ui.summary=label(ui,20,39,787,22)
    local elapsed=0
    ui:SetScript("OnUpdate",function(self,delta)
        elapsed=elapsed+delta
        if elapsed>=1 then
            elapsed=0
            if TSM_API.GetActiveProfile()~=ns.profile then
                self:Hide()
                return
            end
            updateAge(self)
        end
    end)
    ui.list=CreateFrame("Frame",nil,ui)
    ui.list:SetSize(width,height-100)
    ui.list:SetPoint("TOPLEFT",ui,"TOPLEFT",0,-100)
    ui.panel=createCalculator(ui)
    ui:SetScript("OnHide",function(self) closeLot(self) end)
    ui.tabs,ui.slots={},{}
    for i,key in ipairs(filters) do
        ui.tabs[key]=button(ui,key,16+(i-1)*133,68,130,function()
            closeLot(ui)
            ui.filter,ui.page=key,1
            render(ui)
        end)
    end
    local function line(y)
        local frame=CreateFrame("Frame",nil,ui.list)
        frame:SetPoint("TOPLEFT",ui.list,"TOPLEFT",16,-y)
        frame:SetSize(width-32,26)
        return frame
    end
    local header=line(0)
    ui.head=cells(header,"GameFontNormal")
    for i,s in ipairs(headings) do ui.head[i]:SetText(s) end
    ui.empty=label(ui.list,20,61,787,24,nil,"CENTER")
    for i=1,pageSize do
        local slot=line(26+(i-1)*27)
        if i%2==1 then background(slot,.14,.21,.28,.68) end
        slot.cells=cells(slot)
        slot.relist=button(slot,"Relist",509,1,62,function()
            openLot(ui,slot.entry.row)
        end)
        slot:EnableMouse(true)
        slot:SetScript("OnEnter",function(self) hint(ui,self.entry) end)
        slot:SetScript("OnLeave",function() hint(ui) end)
        ui.slots[i]=slot
    end
    ui.hint=label(ui.list,20,247,787,21,"GameFontHighlightSmall")
    label(ui.list,20,270,787,22,"GameFontHighlightSmall"):SetText(
        "TSM scan age unknown. Refresh reads cached prices only. Ready break-even covers the 5% cut with no lost deposits.")
    ui.pageText=label(ui.list,20,304,300,24,"GameFontNormal")
    ui.previous=button(ui.list,"Previous",617,304,94,function() ui.page=ui.page-1 render(ui) end)
    ui.next=button(ui.list,"Next",717,304,94,function() ui.page=ui.page+1 render(ui) end)
    ui.filter,ui.page="Overview",1
    return ui
end

function ns.closeDashboard()
    if window then window:Hide() end
end
function ns.dashboard(args)
    local filter
    if args~="" then
        for _,key in ipairs(filters) do if key:lower()==args:lower() then filter=key break end end
        if not filter then return ns.say("Use /sgold dashboard [overview, ready, listed, free, watches, all].") end
    end
    if not window then window=createWindow() end
    if UIParent:GetWidth()>0 and UIParent:GetHeight()>0 then
        window:SetScale(math.min(1,(UIParent:GetWidth()-12)/width,(UIParent:GetHeight()-12)/height))
    end
    window.filter,window.page=filter or "Overview",1
    closeLot(window)
    if refresh(window) then window:Show() end
end

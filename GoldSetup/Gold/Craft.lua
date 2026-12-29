-- Compare two uses of the same materials. No queue changes, scans or trades.
local _, ns = ...

local function positive(n)
    return type(n) == "number" and n > 0 and n <= 9007199254740991 and n == math.floor(n)
end

local function addInput(inputs, output, id, count)
    if not positive(id) or id == output or not positive(count) then return false end
    inputs[id] = (inputs[id] or 0) + count
    return positive(inputs[id])
end

-- Forever exposes an open profession through C_TradeSkillUI. Never change the
-- player's filters or infer a yield from the TSM crafting cost.
local function recipe(output, crafts)
    local ui = C_TradeSkillUI
    if not ui or (ui.IsTradeSkillReady and not ui.IsTradeSkillReady()) then return end
    for _, key in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsTradeSkillGuildMember","IsNPCCrafting"}) do
        if ui[key] and ui[key]() then return end
    end
    local match
    for _, spell in ipairs(ui.GetFilteredRecipeIDs({})) do
        local info = ui.GetRecipeInfo(spell)
        if info and info.learned and info.recipeID == spell then
            local link = ui.GetRecipeItemLink(spell)
            if link and tonumber(link:match("item:(%d+)")) == output then
                if match then return nil, "Several recipes match. Filter to one recipe." end
                match = spell
            end
        end
    end
    if not match then return end
    local data = ui.GetRecipeSchematic(match, false)
    if not data or not positive(data.quantityMin) or data.quantityMin ~= data.quantityMax then
        return nil, "Variable or unknown yield."
    end
    local inputs = {}
    for _, slot in ipairs(data.reagentSlotSchematics or {}) do
        local choices = slot.reagents
        if slot.required == false or not choices or #choices ~= 1 or not positive(slot.quantityRequired)
            or not addInput(inputs,output,choices[1].itemID,slot.quantityRequired*crafts) then
            return nil, "Optional, interchangeable or unknown reagents."
        end
    end
    local made = data.quantityMin*crafts
    if next(inputs) and positive(made) then return inputs, made end
end

local function help()
    ns.say("Open your profession. /sgold craft <output ID or link> [crafts] uses one visible learned recipe.")
    ns.say("Manual totals, include every input. /sgold craft <output ID> <units made> <input ID>:<units used> ...")
    ns.say("Buying a reagent? Add ID@price for an open recipe or ID:count@price in manual totals. Price is per unit.")
end

local function batch(output, args)
    if args == "" then args = "1" end
    local quantity, rest = args:match("^(%d+)%s+(.*)$")
    if not quantity then quantity,rest=args:match("^(%d+)$"),"" end
    quantity = tonumber(quantity)
    if not positive(quantity) or quantity>50000 then return end
    local inputs, purchases = {}, {}
    local manual = rest:match("^%d+:")
    for pair in rest:lower():gmatch("%S+") do
        local part, cost = pair:match("^([^@]+)@([^@]+)$")
        part = part or pair
        local id, count = part:match("^(%d+):(%d+)$")
        if manual then
            id = tonumber(id)
            if not addInput(inputs,output,id,tonumber(count)) then return end
        else
            id = tonumber(part:match("^%d+$"))
            if not positive(id) or not cost then return end
        end
        if cost then
            local unit = ns.money(cost)
            if not positive(unit) or purchases[id] then return end
            purchases[id]=unit
        end
    end
    if not manual then
        local ok, inputs, made = pcall(recipe,output,quantity)
        if ok and inputs then
            for id in pairs(purchases) do
                if not inputs[id] then ns.say("Purchased reagent "..id.." is not in this recipe.") return end
            end
            return inputs, made, quantity..(quantity == 1 and " craft" or " crafts"), purchases
        end
        ns.say(ok and made or "No matching recipe available. Check your profession and filters.")
        return
    end
    if next(inputs) then return inputs, quantity, "Manual totals", purchases end
end

-- A full batch must fit. Comparing a partial craft sale to all the materials
-- would make stock held back by a keep quantity look worthless.
local function listing(id, count, crafted, price)
    local op = ns.operation("Auctioning",id)
    local note = "manual listing, no Auctioning rule"
    if op then
        local floor, high = ns.price("auctioningopmin",id), ns.price("auctioningopmax",id)
        if not floor or floor <= 0 then return nil, "unknown posting floor" end
        if price < floor then return nil, "below floor "..ns.coins(floor) end
        if not high or high < floor then return nil, "unknown posting range" end
        note = "floor "..ns.coins(floor)
        if price > high then
            local reset = ({minPrice=floor,maxPrice=high,normalPrice=ns.price("auctioningopnormal",id)})[op.aboveMax]
            if not reset or reset < floor or reset > high then return nil, "above max "..ns.coins(high) end
            price, note = reset, "above max, using "..op.aboveMax
        end
    end
    local pos = ns.position(id)
    if not pos.known then return nil, "unknown inventory" end
    if not crafted and pos.ownBag < count then return nil, "only "..pos.ownBag.." in bags" end
    if op then
        local cap, keep = ns.quantity(op.postCap,id), ns.quantity(op.keepQuantity,id)
        if not cap or not keep then return nil, "unknown cap or reserve" end
        local room = math.max(0,math.min(cap-pos.listed,pos.ownBag+(crafted and count or 0)-keep))
        if room < count then
            return nil, "room "..room.." (cap "..cap..", listed "..pos.listed..", keep "..keep..")"
        end
        note = note..", room "..room
    end
    return price, note
end

local function quote(id, count, crafted)
    local label = (crafted and "Crafted " or "Raw ")..count.." x "..ns.name(id)
    local low = ns.price("dbminbuyout",id)
    if not low or low <= 0 then
        ns.say(label.." has no AH minimum.")
        return
    end
    local price, note = listing(id,count,crafted,low)
    local unit = price or low
    if count*unit > 9007199254740991 then return ns.say("Batch too large.") end
    local net = ns.net(count*unit)
    ns.say(label.." at "..ns.coins(unit).." each, "..ns.coins(net).." net ("..(price and "" or "HOLD, ")..note..").")
    return net, price ~= nil
end

function ns.craft(args)
    local output, rest = ns.parseItem(args)
    if not positive(output) then return help() end
    local inputs, made, source, purchases = batch(output,rest or "")
    if not inputs then return help() end
    ns.say(source..". Last AH minimum, less 5% if sold. Excludes lost deposits.")
    local raw, ready, spend = 0, true, 0
    for id, count in pairs(inputs) do
        if purchases[id] then
            if count>(9007199254740991-spend)/purchases[id] then return ns.say("Batch too large.") end
            spend=spend+count*purchases[id]
            ns.say("Buy "..count.." x "..ns.name(id).." at "..ns.coins(purchases[id]).." each for crafting only.")
        else
            local value, allowed = quote(id,count,false)
            if not value then return ns.say("No comparison without all input prices. For a purchase, enter ID@price per unit.") end
            if raw+value>9007199254740991 then return ns.say("Batch too large.") end
            raw, ready = raw+value, ready and allowed
        end
    end
    local crafted, allowed = quote(output,made,true)
    if not crafted then return ns.say("No comparison without an output price.") end
    if spend>0 then
        crafted=crafted-spend
        ns.say("Subtracting "..ns.coins(spend).." in purchased reagents from crafted proceeds.")
    end
    local totals = "Raw "..ns.coins(raw).." vs crafted "..ns.coins(crafted)..". "
    if not ready or not allowed then return ns.say(totals.."Estimates only. Check HOLD before selling.") end
    local delta = crafted-raw
    local result = delta == 0 and "Equal proceeds." or
        ((delta > 0 and "Crafted" or "Raw").." ahead by "..ns.coins(math.abs(delta))..".")
    ns.say(totals..result)
end

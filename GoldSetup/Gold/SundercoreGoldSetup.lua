-- Personal WoW Forever extension. One-time profile builder in TSM's namespace.
-- The companion owns login, account opt-in and restore. No auction actions.
local _, addon = ...
local target = "Sundercore Gold"
local expressions = {belowPrice=true,maxPrice=true,minPrice=true,normalPrice=true,
    minProfit=true, craftPriceMethod=true}
local function install(plan)
    local db = addon.LibTSMApp:Include("Service.AddonSettings").GetDB()
    local config = addon.LibTSMApp:Include("Config.GroupOperationConfig")
    local G = addon.LibTSMTypes:Include("Group")
    local GO = addon.LibTSMTypes:Include("GroupOperation")
    local O = addon.LibTSMTypes:Include("Operation")
    local source = db:GetCurrentProfile()
    assert(plan.profile == target and db:IsValidProfileName(target) and not db:ProfileExists(target),
        "Shared profile already exists or invalid name.")
    assert(db:Get("global", nil, "coreOptions", "globalOperations") == false,
        "Disable global operations before creating this profile.")
    local checked = {}
    for kind, definitions in pairs(plan.rules) do
        assert(O.TypeExists(kind), kind)
        for name, values in pairs(definitions) do
            assert(O.IsValidName(name), name)
            for key, v in pairs(values) do
                if expressions[key] and not checked[v] then
                    assert(TSM_API.IsCustomPriceValid(v), "Invalid "..name.." "..key.." "..v)
                    checked[v] = true
                end
            end
        end
    end
    local function path(group) return G.JoinPath(unpack(group.parts)) end
    local function populate()
        for kind, definitions in pairs(plan.rules) do
            for name, values in pairs(definitions) do
                O.Create(kind,name)
                local settings = O.GetSettings(kind,name)
                for key, v in pairs(values) do
                    assert(type(settings[key]) == type(v), "Changed setting "..kind.." "..key)
                    settings[key] = type(v) == "table" and CopyTable(v) or v
                end
            end
        end
        for _, group in ipairs(plan.groups) do
            local p = path(group)
            assert(G.IsValidPath(p) and not G.Exists(p),p)
            GO.CreateGroup(p)
            for kind, op in pairs(group.ops) do
                assert(O.Exists(kind,op),op)
                GO.Add(p,kind,op)
            end
            for _, id in ipairs(group.ids) do G.SetItemGroup("i:"..id,p) end
        end
    end
    local function verify()
        for _, kind in O.TypeIterator() do
            assert(GO.NumOperations(G.GetRootPath(),kind) == 0, "Unexpected Base Group rule")
        end
        for _, group in ipairs(plan.groups) do
            local p = path(group)
            for _, id in ipairs(group.ids) do assert(G.GetPathByItem("i:"..id) == p,p) end
            for _, kind in O.TypeIterator() do
                local op = group.ops[kind]
                if op then
                    assert(GO.NumOperations(p,kind)==1 and GO.HasOperation(p,kind,op),p)
                    local settings = O.GetSettings(kind,op)
                    for key, value in pairs(plan.rules[kind][op]) do
                        if type(value)=="table" then
                            for k,v in pairs(value) do assert(settings[key][k]==v,op.." "..k) end
                        else
                            assert(settings[key]==value,op.." "..key)
                        end
                    end
                else
                    assert(GO.NumOperations(p,kind)==0,p.." inherited "..kind)
                end
            end
        end
    end
    local function build()
        -- Create on the inactive scope so all tables exist when callbacks fire.
        db:CreateProfile(target)
        local groups = db:Get("profile",target,"userData","groups")
        local root = {}
        for _, kind in O.TypeIterator() do root[kind]={override=true} end
        groups[G.GetRootPath()]=root
        db:SetProfile(target)
        config.Reload()
        assert(db:GetCurrentProfile() == target)
        for _, key in ipairs({"groups","items","operations"}) do
            assert(db:Get("profile",target,"userData",key) ~= db:Get("profile",source,"userData",key))
        end
        assert(not next(db:Get("profile",target,"userData","items")), "New profile has existing items")
        local ok, err
        -- Complete TSM's iterator on failure to release its rebuild lock.
        for _ in GO.WithDBRebuildPaused() do ok, err = pcall(populate) end
        if not ok then error(err,0) end
        config.Reload()
        verify()
        db:Set("profile",target,"internalData","createdDefaultOperations",true)
    end
    local ok, err = pcall(build)
    if not ok then
        if db:GetCurrentProfile()==target then db:SetProfile(source) end
        config.Reload()
        -- Only the just-created, uncommitted profile can reach this cleanup.
        if db:GetCurrentProfile()==source and db:ProfileExists(target) then db:DeleteProfile(target,source) end
        error(err,0)
    end
end
SundercoreGoldInstallV1 = install

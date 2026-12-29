-- Offline frame adapter for command tests. Read the strings rendered by the
-- addon, including only visible rows. Leave the login frame with the host.
local host=CreateFrame
local root
local methods={}
local function node(kind,parent)
    local n=setmetatable({kind=kind,children={},scripts={},visible=true,enabled=true},{__index=methods})
    if parent then parent.children[#parent.children+1]=n end
    return n
end
UIParent=node("Frame")
UISpecialFrames={}
function methods:SetSize(w,h) self.width,self.height=w,h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(scale) self.scale=scale end
function methods:SetPoint(anchor,parent,other,x,y) self.x,self.y=x or 0,y or 0 end
function methods:SetText(text)
    self.text=text
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:ClearFocus() self.focused=false end
function methods:SetFocus() self.focused=true end
function methods:SetScript(name,fn) self.scripts[name]=fn end
function methods:Enable() self.enabled=true end
function methods:Disable() self.enabled=false end
function methods:Show() self.visible=true end
function methods:Hide()
    local wasVisible=self.visible
    self.visible=false
    if wasVisible and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:CreateTexture() return node("Texture",self) end
function methods:CreateFontString() return node("Text",self) end
for _,method in ipairs({"SetFrameStrata","SetClampedToScreen","SetMovable","EnableMouse",
    "RegisterForDrag","StartMoving","StopMovingOrSizing","SetAllPoints","SetColorTexture",
    "SetJustifyH","SetWordWrap","SetTextColor","SetAutoFocus","HighlightText"}) do methods[method]=function() end end
UIParent:SetSize(1024,768)
function CreateFrame(kind,name,parent,template)
    if not parent then return host(kind,name,parent,template) end
    local n=node(kind,parent)
    if name=="SundercoreGoldDashboard" then root=n end
    return n
end
local ui={}
function ui.isOpen() return root and root.visible or false end
function ui.text()
    assert(ui.isOpen(),"Dashboard closed")
    local lines={}
    local function visit(n)
        if not n.visible then return end
        local cells={}
        for _,child in ipairs(n.children) do
            if child.visible and child.x then
                assert(child.x>=0 and child.y<=0 and child.x+child.width<=n.width and -child.y+child.height<=n.height,
                    child.kind.." outside parent: "..(child.text or ""))
            end
            if child.visible and child.kind=="Text" and child.text and child.text~="" then
                cells[#cells+1]=child.text
            end
        end
        if #cells>0 then lines[#lines+1]=table.concat(cells," | ") end
        for _,child in ipairs(n.children) do
            if child.kind=="Frame" then visit(child) end
        end
    end
    assert(root.width*root.scale<=UIParent.width and root.height*root.scale<=UIParent.height)
    visit(root)
    return table.concat(lines,"\n")
end
local function find(parent,kind,text)
    for _,child in ipairs(parent.children) do
        if child.visible then
            if child.kind==kind and child.text==text then return child end
            local match=find(child,kind,text)
            if match then return match end
        end
    end
end
function ui.click(text)
    assert(ui.isOpen(),"Dashboard closed")
    local child=assert(find(root,"Button",text),"Missing button "..text)
    if child.enabled then child.scripts.OnClick(child) end
end
local function row(index)
    assert(ui.isOpen() and root.list.visible,"List closed")
    local slot=root.slots[index]
    assert(slot and slot.visible,"Missing visible row")
    return slot
end
function ui.hover(index)
    local slot=row(index)
    slot.scripts.OnEnter(slot)
end
function ui.relist(index)
    local btn=assert(find(row(index),"Button","Relist"),"No Relist button for this row")
    assert(btn.enabled)
    btn.scripts.OnClick(btn)
end
function ui.input(name,text)
    assert(ui.isOpen() and root.panel.visible,"Calculator closed")
    local field=root.panel[name]
    assert(field and field.kind=="EditBox","Missing field "..name)
    field:SetText(text)
end
function ui.value(name)
    assert(ui.isOpen() and root.panel.visible,"Calculator closed")
    local field=root.panel[name]
    assert(field and field.kind=="EditBox","Missing field "..name)
    return field:GetText()
end
function ui.tick(elapsed)
    if ui.isOpen() then root.scripts.OnUpdate(root,elapsed) end
end
return ui

print = function() end
local function noop() end
include = noop
local function control()
    return setmetatable({
        RegisterCallback = function(c, kind, fn) c[kind] = fn end,
        SetText = function(c, t) c.text = t end,
        SetHide = function(c, b) c.hidden = b end,
        IsHidden = function(c) return c.hidden end,
        IsReversing = function(c) return false end,
        SetUpdate = function(c, fn) c.tick = fn end,
        ClearUpdate = function(c) c.tick = false end,
        SetInitHandler = function(c, fn) c.start = fn end,
        SetInputHandler = function(c, fn) c.input = fn end,
    },{__index=function() return noop end})
end
ContextPtr = control()
ContextPtr:SetHide(true)
Controls = setmetatable({}, {__index=function(t,k) t[k]=control() return t[k] end})
InstanceManager = {new=function() return {ResetInstances=noop,GetInstance=function() return Controls end} end}
LuaEvents = setmetatable({}, {__index=function() return setmetatable({Add=noop},{__call=noop}) end})
Locale = {Lookup=function(key,v) return key..tostring(v) end, ToUpper=tostring}
IconManager = {FindIconAtlas=function() return 0,0,"icon" end}
Mouse = {eLClick="left",eRClick="right",eMouseEnter="hover"}
Keys = {VK_ESCAPE=27}
KeyEvents = {KeyDown=1,KeyUp=2}
local religion = {pantheon=-1,ready=true,GetPantheon=function(r)return r.pantheon end,
                  CanCreatePantheon=function(r)return r.ready end}
local props, granted = {}, {}
local player = {
    IsAlive=function() return true end, IsHuman=function() return true end,
    GetReligion=function()return religion end, GetProperty=function(_,k)return props[k]end,
    SetProperty=function(_,k,v)props[k]=v end,
    AttachModifierByID=function(_,m)granted[m]=(granted[m] or 0)+1 end
}
Players={[0]=player}
local world = {IsInSomePantheon=function(w,i) return i==w.taken end,IsInSomeReligion=function()return false end}
Game={GetLocalPlayer=function()return 0 end, GetCurrentGameTurn=function()return 6 end, GetReligion=function()return world end}
local rows={{BeliefType="A",ModifierId="settler"},{BeliefType="A",ModifierId="borders"},{BeliefType="B",ModifierId="builder"}}
local beliefs={}
for i=0,3 do
    local name=string.char(65+i)
    beliefs[i]={Index=i,Name=name,Hash=i+110,BeliefType=name,BeliefClassType=i==3 and "FOUNDER" or "BELIEF_CLASS_PANTHEON"}
end
GameInfo={Beliefs=setmetatable(beliefs,{__call=function()return function()end end}),
          AWIP_Rewards=function()local i=0 return function() i=i+1 return rows[i] end end}
local award
GameEvents={AWIP_TakeBonus={Add=function(f)award=f end}}
PlayerOperations={EXECUTE_SCRIPT=1,FOUND_PANTHEON=2,PARAM_BELIEF_TYPE="id",PARAM_INSERT_MODE="mode",VALUE_EXCLUSIVE=8}
local confirmed=0
UI={PlaySound=noop,RequestPlayerOperation=function(id,op,args)
    assert(id==0)
    if op==1 then assert(args.OnStart=="AWIP_TakeBonus") award(id,args)
    else assert(op==2 and args.mode==8) confirmed=confirmed+1 religion.pantheon=args.id-110 end
end}
local function escape(message)
    return ContextPtr.input({GetMessageType=function()return message end,GetKey=function()return 27 end})
end
local function choose(i)
    OnBeliefSelected({DataField_BeliefIndex=i,BeliefButton=control()})
end
function checkChooser()
    ContextPtr.start(false)
    Open()
    local button=Controls.ConfirmPantheonButton
    choose(0)
    button.left()
    ContextPtr.tick(0.35)
    assert(escape(1) and escape(2))
    ContextPtr.tick(0.16)
    assert(granted.settler==1 and granted.borders==1 and confirmed==0)
    assert(Controls.CancelButton.text=="LOC_AWIP_PICK1")
    button.right()
    Controls.CancelButton.left()
    assert(granted.settler==3 and granted.borders==3)
    button.left()
    choose(1)
    ContextPtr.tick(0.55)
    assert(confirmed==0)
    button.left()
    escape(2)
    assert(granted.builder==1)
    world.taken=1
    award(0,{Turn=6,Pick=1})
    world.taken=nil
    religion.ready=false
    award(0,{Turn=6,Pick=1})
    religion.ready=true
    award(0,{Turn=5,Pick=1})
    award(0,{Turn=6,Pick=3})
    award(0,{Turn=6,Pick=0.25})
    assert(granted.builder==1)
    button.left()
    Controls.SelectedBeliefGrid.left()
    assert(ContextPtr.tick==false)
    choose(0)
    for n=1,100 do button.right() end
    assert(granted.settler==103 and props.AWIP_Count_A==103)
    choose(1)
    button.left()
    ContextPtr.tick(0.51)
    assert(confirmed==1 and religion.pantheon==1 and ContextPtr.tick==false)
    award(0,{Turn=6,Pick=0})
    assert(granted.settler==103)
    religion.pantheon=-1
    ContextPtr:SetHide(true)
    Open()
    choose(2)
    button.left()
    assert(confirmed==2 and religion.pantheon==2)
end

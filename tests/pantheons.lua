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
Keys = {VK_ESCAPE=27,VK_CONTROL=17}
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
local award, turn, combat
GameEvents={AWIP_TakeBonus={Add=function(f)award=f end},
    PlayerTurnStarted={Add=function(f)turn=f end},
    OnCombatOccurred={Add=function(f)combat=f end}}
local bronze=false
player.GetTechs=function() return {HasTech=function()return bronze end} end
GameInfo.Technologies={BRONZE={Index=1,Name="Bronze"},FIRE={Index=2,Name="Fire"}}
GameInfo.Units={UNIT_BUILDER={PrereqTech="BRONZE",Name="Builder"},UNIT_SETTLER={PrereqTech="FIRE",Name="Settler"},
    UNIT_PR_TRIBESPERSON={Name="Tribesperson"},[7]={Combat=21,FormationClass="FORMATION_CLASS_LAND_COMBAT"}}
local function extra(i,key,mod)
    beliefs[i]={Index=i,BeliefType=key,Name=key,BeliefClassType="BELIEF_CLASS_PANTHEON",Hash=110+i}
    rows[#rows+1]={BeliefType=key,ModifierId=mod}
end
extra(4,"BELIEF_FERTILITY_RITES","AWIP_UNIT_PR_TRIBESPERSON")
extra(4,"BELIEF_FERTILITY_RITES","AWIP_UNIT_BUILDER")
extra(5,"BELIEF_PR_THUNDER","AWIP_PR_THUNDER_DATA_ANCHOR")
extra(6,"BELIEF_PR_PSYCHOPOMP","AWIP_PR_PSYCHOPOMP_DATA_ANCHOR")
extra(7,"BELIEF_RELIGIOUS_SETTLEMENTS","PR_RS_SETTLER_GRANT")
local faith=0
religion.ChangeFaithBalance=function(_,amt)faith=faith+amt end
local function newUnit()
    return {GetType=function()return 7 end,GetProperty=function(self,k)return self[k] end,
        SetProperty=function(self,k,v)self[k]=v end,IsDead=function()return false end,
        IsDelayedDeath=function(self)return self.dying end}
end
local army={newUnit()}
player.GetUnits=function()return {Members=function()return ipairs(army)end}end
UnitManager={GetUnit=function(_,id)return army[id]end}
PlayerOperations={EXECUTE_SCRIPT=1,FOUND_PANTHEON=2,PARAM_BELIEF_TYPE="id",PARAM_INSERT_MODE="mode",VALUE_EXCLUSIVE=8}
local confirmed=0
UI={PlaySound=noop,RequestPlayerOperation=function(id,op,args)
    assert(id==0)
    if op==1 then assert(args.OnStart=="AWIP_TakeBonus") award(id,args)
    else assert(op==2 and args.mode==8) confirmed=confirmed+1 religion.pantheon=args.id-110 end
end}
local function input(message,key,flag)
    return ContextPtr.input({GetMessageType=function()return message end,GetKey=function()return key end,
        IsControlDown=function()return flag end})
end
local function choose(i)
    OnBeliefSelected({DataField_BeliefIndex=i,BeliefButton=control()})
end
function checkChooser()
    ContextPtr.start(false)
    Open()
    local button=Controls.ConfirmPantheonButton
    assert(not rawget(button,"right"))
    choose(0)
    local originalTitle=Controls.ReligionOrPatheonTitle.text
    input(1,17,true)
    assert(Controls.ReligionOrPatheonTitle.text==originalTitle)
    for n=1,100 do button.left() end
    assert(granted.settler==100 and granted.borders==100 and confirmed==0)
    assert(Controls.ReligionOrPatheonTitle.text==originalTitle and props.AWIP_Count_A==100)
    assert(not rawget(Controls.CancelButton,"text") and not rawget(ContextPtr,"tick"))
    choose(1)
    button.left()
    Controls.CancelButton.left()
    assert(granted.builder==1 and not rawget(ContextPtr,"tick"))
    choose(1)
    world.taken=1
    button.left()
    award(0,{Turn=6,Pick=1})
    world.taken=nil
    religion.ready=false
    award(0,{Turn=6,Pick=1})
    religion.ready=true
    award(0,{Turn=5,Pick=1})
    award(0,{Turn=6,Pick=3})
    award(0,{Turn=6,Pick=0.25})
    assert(granted.builder==1)
    choose(4)
    button.left()
    assert(granted.AWIP_UNIT_PR_TRIBESPERSON==1 and not granted.AWIP_UNIT_BUILDER)
    bronze=true
    button.left()
    assert(granted.AWIP_UNIT_PR_TRIBESPERSON==1 and granted.AWIP_UNIT_BUILDER==1)
    bronze=false
    choose(7)
    button.left()
    assert(granted.PR_RS_SETTLER_GRANT==1)
    choose(5)
    button.left()
    button.left()
    turn(0)
    assert(faith==0)
    army[2]=newUnit()
    turn(0)
    turn(0)
    assert(faith==20)
    choose(6)
    button.left()
    button.left()
    army[2].dying=true
    combat(0,1,0,2)
    combat(0,1,0,2)
    assert(faith==62)
    choose(2)
    button.left()
    assert(confirmed==0)
    assert(input(2,27,false))
    assert(confirmed==0 and not rawget(ContextPtr,"tick"))
    ContextPtr:SetHide(true)
    Open()
    choose(1)
    input(9,0,true)
    button.left()
    assert(granted.builder==2)
    input(2,17,false)
    assert(confirmed==0)
    button.left()
    assert(confirmed==1 and religion.pantheon==1 and not rawget(ContextPtr,"tick"))
    award(0,{Turn=6,Pick=0})
    assert(granted.settler==100)
    religion.pantheon=-1
    ContextPtr:SetHide(true)
    Open()
    choose(2)
    button.left()
    assert(confirmed==2 and religion.pantheon==2)
end

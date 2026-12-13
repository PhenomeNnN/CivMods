-- Runs with the exact game and UI scripts, each loaded in two independent
-- Lua environments. Commands are the only objects passed between peers.
local function rows(list)
  return function()
    local i = 0
    return function() i = i + 1; return list[i] end
  end
end

local function world(p, env)
  p.env, p.writes, p.propertyWrites, p.snapshots = env, 0, 0, 0
  p.trace = {}
  local log = env.print
  env.print = function(line) p.trace[#p.trace+1] = line; log(line) end
  p.plots = {}
  env.GlobalParameters = {}
  local info = env.GameInfo
  info.Resources = rows({
    {Index=0, ResourceType="RESOURCE_IRON", ResourceClassType="RESOURCECLASS_STRATEGIC"},
    {Index=1, ResourceType="RESOURCE_JADE", ResourceClassType="RESOURCECLASS_LUXURY"},
    {Index=2, ResourceType="RESOURCE_CUSTOM", ResourceClassType="RESOURCECLASS_TEMPORARY"},
    {Index=3, ResourceType="RESOURCE_WHEAT", ResourceClassType="RESOURCECLASS_BONUS"}
  })
  info.Districts = rows({{Index=3,DistrictType="DISTRICT_CAMPUS"},
    {Index=4,DistrictType="DISTRICT_CITY_CENTER",CityCenter=true}})
  info.Features = rows({{Index=7,FeatureType="FEATURE_JNR_SWAMP"},
    {Index=8,FeatureType="FEATURE_FLOODPLAINS_GRASSLAND"}, {Index=9,FeatureType="FEATURE_FOREST"}})
  info.Terrains = rows({{Index=2,TerrainType="TERRAIN_GRASS"}})
  info.Feature_ValidTerrains = rows({{FeatureType="FEATURE_FLOODPLAINS_GRASSLAND",TerrainType="TERRAIN_GRASS"}})
  local city
  for _,item in env.Players[0]:GetCities():Members() do city=item end
  city.GetOwner = value(0)
  local function district(t)
    return {GetID=function() return t.districtID end, GetType=function() return t.district end,
      GetX=function() return t.x end, GetY=value(2), GetCity=value(city), GetOwner=value(0),
      IsComplete=value(false), IsPillaged=value(false)}
  end
  local holder = {FindID=function(_, id)
    for _,t in ipairs(p.plots) do
      if not p.noDistrict and t.districtID == id and t.district >= 0 then return district(t) end
    end
  end}
  env.Players[0].GetDistricts = value(holder)
  city.GetDistricts = function()
    local list = {}
    for _, t in ipairs(p.plots) do if t.district >= 0 then list[#list+1] = district(t) end end
    return {GetNumDistricts=value(#list), GetDistrictByIndex=function(_,i) return list[i+1] end}
  end
  for x=1,2 do
    local t = {x=x,owner=0,terrain=2,feature=-1,resource=0,count=3,district=-1,districtID=100+x,
      improvement=-1,river=true,marker=-1}
    local function get(key) return function() return t[key] end end
    t.GetX,t.GetY,t.GetIndex = get("x"),value(2),value(x-1)
    t.GetOwner,t.GetTerrainType,t.GetFeatureType = get("owner"),get("terrain"),get("feature")
    t.GetDistrictType,t.GetDistrictID = get("district"),get("districtID")
    t.GetResourceType,t.GetResourceCount = get("resource"),get("count")
    t.GetImprovementType,t.GetRouteType,t.GetWonderType = get("improvement"),value(-1),value(-1)
    t.IsCity,t.IsRiver = value(false),get("river")
    t.GetProperty=function(_,name) if name=="DWRMP_RestoredDistrictV1" then return t.stamp end; assert(name=="IsSwamp"); return t.marker end
    t.SetProperty=function(_,name,v)
      p.propertyWrites = p.propertyWrites+1
      if name=="DWRMP_RestoredDistrictV1" then t.stamp=v; return end
      assert(name=="IsSwamp" and t.feature==8 and v==0)
      t.marker=v
    end
    p.plots[x]=t
  end
  env.Map.GetPlotCount=value(2)
  env.Map.GetPlotByIndex=function(i) return p.plots[i+1] end
  env.ResourceBuilder={SetResourceType=function(plot,kind,amount)
    p.writes = p.writes+1
    assert(p.id ~= p.host and plot.resource==-1 and plot.district==3)
    if p.throw then error("unsupported") end
    if p.ignore then return end
    plot.resource,plot.count=kind,amount
    if p.sideEffect then p.stock=22 end
  end}
  env.ResourceBuilder.SetResourceCount=function(plot,amount)
    p.writes=p.writes+1
    assert(p.id ~= p.host and plot.resource==0 and plot.count==1)
    plot.count=amount
  end
  env.TerrainBuilder={SetFeatureType=function(plot,feature)
    p.writes=p.writes+1
    assert(p.id ~= p.host and plot.feature==-1 and feature==8)
    if not p.ignore then plot.feature=feature end
  end}
end

local h,g,a,b
local function start(options,prepare)
  options=options or {}
  options.setup=world
  h,g=peer(0,{setup=world}),peer(1,options)
  a,b=h.plots[1],g.plots[1]
  g.network.RequestSnapshot=function() g.snapshots=g.snapshots+1 end
  if prepare then prepare() end
  checkpoint(h,g,nil,true)
  assert(g.writes+h.writes==0,"the first checkpoint cannot grant a correction")
end
local function change()
  a.district,b.district=3,3
  b.resource,b.count=-1,0
  h.events.DistrictAddedToMap.fire()
  h.events.ResourceRemovedFromMap.fire()
end
local function refuse(reason,between)
  checkpoint(h,g,between)
  assert(g.writes==0 and h.writes==0 and g.propertyWrites==0,reason)
end
local function verified(field)
  local result=g.shared.MPG_Checkpoints[0]
  assert(result.repaired==field and #result.differences==0 and #result.signals==0,field.." "..table.concat(g.trace," | "))
  assert(g.writes==1 and h.writes==0 and g.snapshots==0 and g.recoveries==0)
  assert(g.shared.MPG_Checkpoints[0].map==nil,"private ledger")
end

start(); change(); checkpoint(h,g)
verified("Deposits")
assert(b.resource==0 and b.count==3 and g.propertyWrites==0,"preserve quantity and index zero")
advance(h,g); checkpoint(h,g)
assert(g.writes==1 and g.snapshots==0 and g.recoveries==0)
start(); change(); advance(h,g); checkpoint(h,g); verified("Deposits")
local function coexist()
  h.env.GlobalParameters.MPG_DWR_PROFILE,g.env.GlobalParameters.MPG_DWR_PROFILE=1,1
end
start(nil,coexist); change(); b.resource,b.count=0,1
checkpoint(h,g); verified("Deposits"); assert(b.count==3)
start(); change(); b.resource,b.count=0,1; refuse("no count fix outside coexistence")
start(nil,coexist); change(); b.resource,b.count=0,2; refuse("unexpected count change")
start(nil,coexist); change(); b.resource,b.count=0,1
g.env.ResourceBuilder.SetResourceCount=nil
refuse("no count setter")
for _,kind in ipairs({1,3}) do
  start(nil,function()
    a.resource,b.resource=kind,kind
    h.env.GlobalParameters.MPG_DWR_PROFILE,g.env.GlobalParameters.MPG_DWR_PROFILE=1,1
  end)
  change(); checkpoint(h,g); verified("Deposits"); assert(b.resource==kind)
end
for _,kind in ipairs({1,2,3}) do
  start(nil,function() a.resource,b.resource=kind,kind end)
  change(); refuse("unsupported or unregistered resource class")
end
start(); change(); a.resource=-1; refuse("both clients harvested the resource")
start(); change(); a.district,b.district=-1,-1; refuse("ordinary harvest without a district")
start(); change(); a.resource,b.resource=-1,0; refuse("never delete an extra resource")
start(); change(); a.count=1; refuse("prior amount differs from host")
start(); change(); b.resource=1; refuse("do not overwrite another resource")
start(); change(); a.district,b.district=4,4; refuse("city center")
start(); change(); a.owner,b.owner=1,1; refuse("captured plot")
start(); change(); b.districtID=222; refuse("district ID mismatch")
start(); change(); g.noDistrict=true; refuse("missing city district")
start(); change(); g.damage=12; refuse("mixed drift")
start(); change(); g.custom=81; refuse("simultaneous signal")
start(); change(); g.env.ResourceBuilder=nil; refuse("missing builder")
start(); change(); g.plots[2].resource=-1; refuse("unrelated lost deposit")
start(); change(); h.plots[2].district=3; g.plots[2].district=3; g.plots[2].resource=-1
checkpoint(h,g)
assert(g.writes==2 and g.shared.MPG_Checkpoints[0].repairCount==2 and g.snapshots==0)
assert(b.resource==0 and g.plots[2].resource==0 and h.writes==0)
start(); change(); h.plots[2].district=3; g.plots[2].district=3
h.plots[2].resource,g.plots[2].resource=-1,-1
checkpoint(h,g); verified("Deposits")
assert(g.plots[2].resource==-1, "do not replace a harvested resource")
start(); change(); h.plots[2].district=3; g.plots[2].district=3; g.plots[2].resource=-1
g.sideEffect=true; checkpoint(h,g)
assert(g.writes==1 and not g.shared.MPG_Checkpoints[0].repaired and g.plots[2].resource==-1,"stop on side effects")
start(); change(); advance(h,g); advance(h,g); refuse("expired baseline")
start(); change(); refuse("orders arrived between operations",function() g.damage=5 end)
start(); change(); refuse("plot changed between operations",function() b.owner=1 end)
start(); change(); refuse("migration between operations",function() g.host=2 end)
start(); change(); refuse("native reload between operations",function() g.resync=true end)
start(); change(); refuse("mode changed between operations",function() g.events.InputActionTriggered.fire(8) end)
start(); change(); refuse("missing authority",function() g.shared.MPG_Access=nil end)
start(); change(); refuse("disconnected",function() g.online=false end)
start(); change()
local fake = {Turn=h.turn, Seq=2, Protocol=5}
h.core.MPG_Sample.fire(0,fake)
g.core.MPG_Sample.fire(0,fake)
for key,v in pairs(h.shared.MPG_Checkpoints[0].hashes) do fake[key]=v end
g.core.MPG_Report.fire(1,fake)
assert(g.writes==0,"forged non-host operation")
fake.MapProof=(fake.MapProof+1)%15000017
g.core.MPG_Report.fire(0,fake)
assert(g.writes==0,"one correct hash is not enough")
start({mode=4}); change(); refuse("Diagnostic is read-only")
start(nil,function() g.rules=16 end); change(); refuse("different rules")
start(nil,function() g.plots[2].resource=-1 end)
g.plots[2].resource=0; change(); refuse("previous checkpoint never matched")
start(nil,function() a.district,b.district=3,3 end)
change(); refuse("pre-existing district")
for _,key in ipairs({"throw","ignore","sideEffect"}) do
  start(); change(); g[key]=true; checkpoint(h,g)
  local cp=g.shared.MPG_Checkpoints[0]
  assert(g.writes==1 and not cp.repaired and #cp.differences>0,"failed or partial writes cannot be reported as fixed")
  if key=="sideEffect" then assert(cp.differences[1]=="Stocks","report the actual residual drift") end
end
local function swamp()
  for _,t in ipairs({a,b}) do t.feature,t.marker,t.resource,t.count=7,1,-1,0 end
end
local function clear()
  a.feature,a.marker,b.feature=8,0,-1
  h.events.FeatureRemovedFromMap.fire()
end
start(nil,swamp); clear(); checkpoint(h,g); verified("Land")
assert(b.feature==8 and b.marker==0 and g.propertyWrites==1)
start(nil,swamp); clear(); a.feature=9; refuse("unrelated feature")
start(nil,swamp); clear(); b.marker=0; refuse("no wetlands marker")
start(nil,swamp); clear(); b.river=false; refuse("no river")
start(nil,swamp); clear(); a.marker=1; refuse("host marker differs")
start(nil,swamp); clear(); g.ignore=true; checkpoint(h,g)
assert(g.writes==1 and g.propertyWrites==0 and b.marker==1,"failed feature update preserves property")
print("PASS: verified in-place district resources and Wetlands, harvest safety, stale/ambiguous evidence, write failures")

local function mp()
  coexist()
  h.env.GlobalParameters.MPG_DWR_MP,g.env.GlobalParameters.MPG_DWR_MP=1,1
end
start(nil,mp); change(); a.stamp,a.count="0/15/101",1
checkpoint(h,g); verified("Deposits")
assert(g.propertyWrites==1 and b.stamp==a.stamp and b.count==1 and b.resource==0)
start(nil,mp); change(); a.stamp,a.count="0/15/101",1
b.resource,b.count=0,1
checkpoint(h,g)
assert(g.propertyWrites==1 and g.writes==0 and b.stamp==a.stamp and g.shared.MPG_Checkpoints[0].repairCount==1)
start(nil,mp); change(); a.stamp,a.count="0/15/999",1
refuse("never copy an arbitrary district property")
start(nil,mp); change(); a.stamp,a.count="0/15/101",1
g.ignore=true; checkpoint(h,g)
assert(g.propertyWrites==0 and b.stamp==nil and not g.shared.MPG_Checkpoints[0].repaired)

local function mixed()
  for _,p in ipairs({h,g}) do
    local plot=p.plots[2]
    plot.feature,plot.marker,plot.resource,plot.count=7,1,-1,0
  end
end
local function both()
  change()
  h.plots[2].feature,h.plots[2].marker,g.plots[2].feature=8,0,-1
end
start(nil,mixed); both(); checkpoint(h,g)
assert(g.shared.MPG_Checkpoints[0].repaired=="Deposits+Land" and g.writes==2 and g.propertyWrites==1)
assert(h.writes==0 and g.recoveries==0 and g.snapshots==0)
start(nil,mixed); both(); g.env.TerrainBuilder=nil; refuse("preflight both writes")
start(nil,mixed); both(); refuse("stale second tile invalidates both",function() g.plots[2].owner=1 end)

for _,first in ipairs({true,false}) do
  start()
  h.events.DiplomacyDeclareWar.fire()
  checkpoint(h,g,nil,true)
  local function placed() h.events.DistrictAddedToMap.fire(0,101,15,1,2) end
  local function removed() h.events.ResourceRemovedFromMap.fire(1,2,0) end
  if first then placed() else removed() end
  h.events.ResourceRemovedFromMap.fire(3,3,0)
  h.tick(8)
  assert(#h.requests==0,"a single late event or different tiles must not trigger a check")
  change()
  if first then removed() else placed() end
  checkpoint(h,g); verified("Deposits")
  assert(g.shared.MPG_Checkpoints[0].seq==3)
  placed(); removed(); h.tick(8)
  assert(#h.requests==0,"one reserved check per turn")
end
print("PASS: Coexistence MP marker, mixed two-tile repair, preflight and reserved late placement")

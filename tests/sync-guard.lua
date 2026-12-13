local function event()
  local handler
  return {
    Add = function(fn) assert(handler == nil); handler = fn end,
    Remove = function(fn) assert(handler == fn); handler = nil end,
    fire = function(...) if handler then handler(...) end end,
  }
end

local function value(n) return function() return n end end
local function collection(items)
  return {Members = function() return ipairs(items) end}
end

local function peer(id, options)
  options = options or {}
  local p = {id = id, host = 0, turn = 40, requests = {}, recoveries = 0, notices = {},
    resource = 0, district = 3, owner = 0, production = "DISTRICT_CAMPUS", gold = 20,
    stock = 12, damage = 0, rules = 15, online = true, resync = options.resync,
    charges = 2, majority = -1, titles = 0, policy = -1, routes = 2, points = 4,
    progress = 5, storms = 0, seed = 12, custom = 5, queueItem = "CAMPUS", ai = 0}
  local function field(key) return function() return p[key] end end
  local plot = {
    GetOwner = function() return p.owner end, GetTerrainType = value(2),
    GetFeatureType = value(-1), GetRouteType = value(0), GetImprovementType = value(4),
    GetResourceType = function() return p.resource end, GetResourceCount = value(1),
    GetDistrictType = function() return p.district end,
    IsImprovementPillaged = field("raided"), GetWonderType = value(-1),
  }
  local district = {GetID = value(12), GetX = value(2), GetY = value(1), GetType = value(3), IsComplete = value(true),
    IsPillaged = function() return p.pillaged end}
  local city = {GetID = value(15), GetX = value(7), GetY = value(2), GetPopulation = value(4),
    GetDistricts = value({GetNumDistricts = value(1), GetDistrictByIndex = value(district)}),
    GetBuildings = value({HasBuilding = field("built"), IsPillaged = field("buildingDamage")}),
    GetReligion = value({GetMajorityReligion = field("majority")}),
    GetBuildQueue = value({CurrentlyBuilding = function() return p.production, p.queueItem end})}
  local function unit(index)
    return {GetID = value(index), GetX = value(0), GetY = value(1), GetType = value(4),
      GetBuildCharges = field("charges"), GetAttacksRemaining = value(1), GetFortifyTurns = value(0),
      GetMovesRemaining = value(2), GetDamage = function() return p.damage end}
  end
  local armies = id == 0 and {unit(1), unit(2)} or {unit(2), unit(1)}
  local player = {
    IsAlive = value(true), IsHuman = field("human"), IsMajor = value(true), IsTurnActive = value(true),
    GetCities = value(collection({city})), GetUnits = value(collection(armies)),
    GetResources = value({GetResourceAmount = function() return p.stock end}),
    GetTechs = value({HasTech = field("researched"), GetResearchingTech = value(2),
      GetResearchProgress = field("progress"), HasBoostBeenTriggered = field("boost")}),
    GetCulture = value({HasCivic = value(false), GetNumPolicySlots = value(1), GetSlotPolicy = field("policy"),
      GetAnarchyTurns = value(0), GetProgressingCivic = value(0), HasBoostBeenTriggered = value(false)}),
    GetDiplomacy = value({HasMet = value(true), IsAtWarWith = field("war"),
      HasDeclaredFriendship = value(false), HasAllied = value(false)}),
    GetGovernors = value({GetGovernorPoints = field("titles"), GetGovernorPointsSpent = value(0)}),
    GetTrade = value({CountOutgoingRoutes = field("routes"), GetOutgoingRouteCapacity = value(4)}),
    GetGreatPeoplePoints = value({GetPointsTotal = field("points")}),
    GetTreasury = value({GetGoldBalance = function() return p.gold end}),
    GetReligion = value({GetFaithBalance = value(6), GetPantheon = value(-1), GetReligionTypeCreated = value(-1)}),
  }
  local gameInfo = {}
  for _, name in ipairs({"Resources", "Resource_Harvests", "Districts", "Units", "Improvements",
      "Buildings", "Civics", "Technologies", "AiFavoredItems", "Resource_YieldChanges",
      "Improvement_ValidResources", "District_Adjacencies", "GreatPersonClasses", "AiLists",
      "AiBuildSpecializations", "GlobalParameters", "Building_YieldChanges", "Improvement_YieldChanges",
      "Adjacency_YieldChanges", "District_TradeRouteYields", "Resource_Consumption", "Building_ResourceCosts", "Units_XP2",
      "Strategies","StrategyConditions","Strategy_Priorities","AiOperationDefs","AiOperationTeams","AiOperationLimits",
      "UnitAiInfos","BehaviorTreeNodes","RSTFlavors","Terrains","Features","Feature_ValidTerrains"}) do
    gameInfo[name] = function()
      local rows = {{Index = 0, Cost = p.rules}, {Index = 2, Cost = 20}}
      if name == "AiBuildSpecializations" then rows[1].PriorityOffset = p.ai end
      if name == "BehaviorTreeNodes" then rows[1].JumpTo = p.jump end
      if id == 1 then rows[1], rows[2] = rows[2], rows[1] end
      local index = 0
      return function() index = index + 1; return rows[index] end
    end
  end
  local function log(message)
    assert(not message:find("failed"), message)
  end
  local shared = options.shared or {}
  if not options.noRST then
    shared.RST = {Data = {[0] = {ActiveStrategy = "SCIENCE"}}, MPGTieOrder = options.patch}
  end
  p.shared = shared
  p.preferences = options.preferences or {MPG_RecoveryMode = options.mode}
  local coreEnv = {
    Game = {GetCurrentGameTurn = function() return p.turn end, GetRandomSeed = field("seed"),
      GetRandNum = function() error("must not advance RNG") end,
      GetProperties = function()
        if id == 0 then return {A = p.custom, B = false, skip = {}} end
        return {skip = {}, B = false, A = p.custom}
      end},
    GameClimate = {GetClimateChangeLevel = value(0), GetNumActiveDroughts = value(0),
      GetNumActiveStorms = field("storms"), GetTilesFlooded = value(0), GetTilesSubmerged = value(0)},
    GameInfo = gameInfo, ExposedMembers = shared,
    Events = {LoadScreenClose = event()},
    GameConfiguration = {IsNetworkMultiplayer = value(not options.single)},
    GameEvents = {PlayerTurnStarted = event(), MPG_Sample = event(), MPG_Report = event()},
    Players = {[0] = player, [1] = player},
    PlayerManager = {GetAliveIDs = function() return id == 0 and {0, 1} or {1, 0} end},
    Map = {GetPlotCount = value(1), GetPlotByIndex = value(plot)}, print = log,
  }
  if options.noClimate then coreEnv.GameClimate = nil end
  if options.brokenTrade then player.GetTrade = function() error("no API") end end
  if options.setup then options.setup(p, coreEnv) end
  coreEnv.include = function(name)
    assert(name == "MPG_Repair")
    assert(load(repair, name, 't', coreEnv))()
  end
  p.core = coreEnv.GameEvents
  assert(load(core, 'core', 't', setmetatable(coreEnv, {__index = _G})))()
  if options.warmup then coreEnv.Events.LoadScreenClose.fire() end
  local controls = {
    Notice = {SetHide = function() end},
    Message = {SetText = function(_, text) table.insert(p.notices, text) end},
  }
  local network = {
    IsGameHost = function() return p.host == id end,
    GetGameHostPlayerID = function() return p.host end,
    IsPlayerResyncing = function() return p.resync end,
    IsPlayerConnected = function() return p.online end,
    ForceResync = function()
      assert(id ~= p.host)
      p.recoveries = p.recoveries + 1
    end,
  }
  p.network = network
  local uiEnv = {
    UserConfiguration = {GetValue = function(key) return p.preferences[key] end,
      SetValue = function(key, v) p.preferences[key] = v end},
    Locale = {GetCurrentLanguage = value({Type = options.language or "ru_RU"})},
    Controls = controls, Network = network, ExposedMembers = shared, Players = coreEnv.Players,
    Game = {GetCurrentGameTurn = coreEnv.Game.GetCurrentGameTurn, GetLocalPlayer = value(id)},
    GameConfiguration = {IsNetworkMultiplayer = value(not options.single), GetValue = value(54)},
    ContextPtr = {SetHide = function() end, SetUpdate = function(_, fn) p.tick = fn end,
      SetShutdown = function(_, fn) p.shutdown = fn end},
    Events = {LoadScreenClose = event(), LocalPlayerTurnEnd = event(), InputActionTriggered = event(), DistrictAddedToMap = event(),
      DiplomacyDeclareWar = event(), ResourceRemovedFromMap = event(), FeatureRemovedFromMap = event()},
    PlayerOperations = {EXECUTE_SCRIPT = 55},
    Input = {GetActionId = function(key) return ({MPG_Resync=7, MPG_Mode=8})[key] end}, print = log,
    UI = {
      IsResyncLoadInProgress = function() return p.resync end,
      RequestPlayerOperation = function(sender, op, args)
        assert(sender == p.host and op == 55)
        if p.reject then return false end
        table.insert(p.requests, args)
        return true
      end,
    },
  }
  p.events = uiEnv.Events
  assert(load(ui, 'ui', 't', setmetatable(uiEnv, {__index = _G})))()
  p.events.LoadScreenClose.fire()
  return p
end

local function finishTurn(guest)
  guest.events.LocalPlayerTurnEnd.fire()
  guest.events.LocalPlayerTurnEnd.fire()
end
local function checkpoint(host, guest, between, holdOpen)
  local before, snapshots = guest.recoveries, guest.snapshotCount
  host.tick(1)
  host.tick(6)
  local sample = assert(table.remove(host.requests, 1), "expected sample")
  assert(sample.OnStart == "MPG_Sample")
  host.core.MPG_Sample.fire(host.id, sample)
  guest.core.MPG_Sample.fire(host.id, sample)
  if between then between() end
  host.tick(1)
  local report = assert(table.remove(host.requests, 1), "expected report")
  assert(report.OnStart == "MPG_Report")
  host.core.MPG_Report.fire(host.id, report)
  guest.core.MPG_Report.fire(host.id, report)
  guest.tick(1)
  guest.core.MPG_Report.fire(host.id, report)
  guest.tick(1)
  assert(guest.recoveries == before and guest.snapshotCount == snapshots, "never interrupt play")
  if not holdOpen then finishTurn(guest) end
  assert(#guest.requests == 0 and #host.requests == 0)
end

local function advance(host, guest)
  host.turn = host.turn + 1
  guest.turn = host.turn
end

assert(not peer(0, {single = true}).tick)
local host, guest = peer(0,{mode=3}), peer(1,{mode=3})
checkpoint(host, guest, function() guest.resource = 8 end, true)
assert(#guest.notices == 0, "compare the same checkpoint despite intervening changes")
host.events.DistrictAddedToMap.fire()
checkpoint(host, guest)
assert(guest.recoveries == 0, "one mismatch including a duplicate report")
host.events.DistrictAddedToMap.fire()
host.tick(10)
assert(#host.requests == 0, "two samples maximum per turn")
advance(host, guest)
checkpoint(host, guest)
assert(guest.recoveries == 1 and host.recoveries == 0)
local reloaded = peer(1, {shared = guest.shared, mode=3})
reloaded.turn, reloaded.resource = guest.turn, guest.resource
guest.shutdown()
guest = reloaded
for i = 1, 6 do advance(host, guest); checkpoint(host, guest) end
assert(guest.recoveries == 0, "persistent mismatch cannot loop after reloading")
guest.resource = host.resource
advance(host, guest)
checkpoint(host, guest)
guest.damage = 10
advance(host, guest)
checkpoint(host, guest)
guest.damage, guest.gold = 0, 500
advance(host, guest)
checkpoint(host, guest)
assert(guest.recoveries == 0, "unrelated consecutive changes")
host.host, guest.host = 1, 1
advance(host, guest)
checkpoint(guest, host)
assert(host.recoveries == 0, "new host starts a fresh comparison")
advance(host, guest)
checkpoint(guest, host)
assert(host.recoveries == 1)
host.shutdown()
guest.shutdown()

for _, key in ipairs({"district", "production", "owner", "stock", "damage", "gold", "rules", "pillaged", "researched",
    "charges", "majority", "titles", "policy", "routes", "points", "progress", "boost", "storms", "queueItem",
    "built", "war", "raided", "ai"}) do
  host, guest = peer(0), peer(1,{mode=3})
  guest[key] = key == "production" and "DISTRICT_SEOWON" or 8
  checkpoint(host, guest)
  advance(host, guest)
  checkpoint(host, guest)
  assert(guest.recoveries == ((key == "rules" or key == "ai") and 0 or 1), key)
  assert(#guest.notices > 0)
end

host, guest = peer(0), peer(1, {resync = true, mode=3})
guest.resync, guest.district = false, 9
checkpoint(host, guest)
advance(host, guest)
checkpoint(host, guest)
assert(guest.recoveries == 0, "resync reload stays disarmed until a clean sample")
local function hotkey() guest.events.InputActionTriggered.fire(7) end
hotkey()
guest.tick(6)
hotkey()
assert(guest.recoveries == 0, "expired confirmation")
guest.online = false
hotkey()
assert(guest.recoveries == 0, "host disconnected")
guest.online = true
hotkey(); hotkey(); hotkey(); hotkey()
assert(guest.recoveries == 1, "manual recovery is bounded")
host, guest = peer(0), peer(1)
host.reject = true
host.tick(1); host.tick(1)
host.reject = false
checkpoint(host, guest)
assert(guest.recoveries == 0)
host, guest = peer(0), peer(1)
guest.network.RequestSnapshot, guest.network.ForceResync = guest.network.ForceResync, nil
guest.owner = 3
checkpoint(host, guest)
advance(host, guest)
advance(host, guest)
checkpoint(host, guest)
assert(guest.recoveries == 0, "missing turn invalidates the previous mismatch")
advance(host, guest)
checkpoint(host, guest)
assert(guest.recoveries == 1, "snapshot fallback")
host, guest = peer(0), peer(1)
guest.core.MPG_Sample.fire(1, {Turn = 40, Protocol=5, Seq = 1})
guest.core.MPG_Report.fire(1, {Turn = 40, Protocol=5, Seq = 1, Rules = 2})
guest.core.MPG_Sample.fire(0, {Turn = 39, Protocol=5, Seq = 2})
guest.core.MPG_Sample.fire(0, {Turn = 40, Protocol = 4, Seq = 1})
guest.tick(1)
assert(guest.shared.MPG_Checkpoints[0] == nil and guest.shared.MPG_Checkpoints[1] == nil)
assert(#guest.notices == 1 and guest.notices[1]:find("0.6") and guest.recoveries == 0,
  "warn on an authenticated older host, reject malformed and stale reports")
host, guest = peer(0), peer(1, {noClimate = true, brokenTrade = true, mode=3})
guest.seed, guest.custom = 99, 32
checkpoint(host, guest)
host.events.DiplomacyDeclareWar.fire()
checkpoint(host, guest)
local result = guest.shared.MPG_Checkpoints[0]
assert(table.concat(result.omitted, ",") == "Climate,Trade")
assert(table.concat(result.signals, ",") == "Properties,RandomSeed")
assert(#result.differences == 0 and guest.recoveries == 0)
guest.network.RequestSnapshot, guest.network.ForceResync = guest.network.ForceResync, value(false)
guest.built, host.built, guest.buildingDamage = true, true, true
for i = 1, 2 do advance(host, guest); checkpoint(host, guest) end
assert(guest.recoveries == 1, "rejected primary request falls back despite missing sections")
host = peer(0)
host.tick(1); host.tick(1)
assert(table.remove(host.requests, 1).Seq == 1)
host.tick(9)
local replacement = table.remove(host.requests, 1)
assert(replacement.Seq == 2, "fresh sample after timeout")
host.core.MPG_Sample.fire(0, replacement)
host.tick(1)
local original = table.remove(host.requests, 1)
host.gold = 999
host.tick(9)
local retry = table.remove(host.requests, 1)
assert(retry.Seq == 2 and retry.Balances == original.Balances and retry.OnStart == "MPG_Report")
host.tick(9)
assert(#host.requests == 0, "bounded retry")
guest = peer(1)
guest.tick(1); guest.turn = 43; guest.tick(1); guest.tick(1)
assert(#guest.notices == 1 and guest.recoveries == 0, "silent host warning")
host, guest = peer(0, {patch=3}), peer(1)
guest.damage = 10
checkpoint(host, guest)
advance(host,guest); checkpoint(host,guest)
assert(guest.recoveries == 0 and guest.notices[1]:find("Real Strategy"))
host, guest = peer(0), peer(1)
guest.shared.RST.Data[0].ActiveStrategy = "CULTURE"
checkpoint(host,guest)
assert(guest.shared.MPG_Checkpoints[0].signals[1] == "AIStrategy")
advance(host,guest); checkpoint(host,guest)
assert(guest.recoveries == 0)
host, guest = peer(0,{noRST=true}), peer(1,{noRST=true})
guest.jump = 15
checkpoint(host,guest)
assert(guest.shared.MPG_Checkpoints[0].differences[1] == "Rules")
print("PASS: MP Guard protocol 5, AI states, patch parity, diagnostics, recovery, caps and retry")

local function scenario(options)
  host, guest = peer(0), peer(1,options)
  guest.snapshotCount = 0
  guest.network.RequestSnapshot = function()
    guest.snapshotCount = guest.snapshotCount + 1
    return guest.snapshotResult
  end
  guest.damage = 10
  checkpoint(host,guest,nil,true)
end
local function nextTurn(holdOpen)
  advance(host,guest)
  checkpoint(host,guest,nil,holdOpen)
end
local function sameTurn()
  host.events.DistrictAddedToMap.fire()
  checkpoint(host,guest)
end
local function cycle() guest.events.InputActionTriggered.fire(8) end

scenario()
sameTurn()
assert(guest.snapshotCount == 0 and guest.recoveries == 0 and #guest.notices == 0)
guest.damage = 0
nextTurn()
assert(#guest.notices == 0 and guest.snapshotCount == 0, "native correction is silent")
guest.damage = 10
nextTurn(); nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0 and #guest.notices == 0)
sameTurn()
nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0 and #guest.notices == 1, "Seamless never escalates")
for i=1,5 do nextTurn() end
assert(guest.snapshotCount == 1 and guest.recoveries == 0, "do not loop on a persistent mismatch")
hotkey(); hotkey()
assert(guest.recoveries == 1, "manual full recovery in Seamless")

scenario()
guest.network.RequestSnapshot = nil
nextTurn(); nextTurn()
assert(guest.recoveries == 0 and #guest.notices == 1, "missing snapshot API never forces reload")
scenario()
guest.snapshotResult = false
nextTurn(); nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0 and #guest.notices == 1)

scenario({mode=2})
nextTurn(true); sameTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0)
nextTurn(); nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 1, "one escalation in Balanced")
scenario({mode=2})
nextTurn()
guest.damage = 0
nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0, "snapshot followed by clean check")
scenario({mode=2})
nextTurn(true)
guest.damage,guest.gold = 0,1
sameTurn()
guest.damage = 10
nextTurn()
assert(guest.recoveries == 0, "unrelated categories must not escalate")
scenario({mode=2})
nextTurn()
advance(host,guest); nextTurn()
assert(guest.recoveries == 0, "missed turn cancels escalation")
scenario({mode=2})
nextTurn()
guest.resync = true
guest.tick(1)
guest.resync = false
nextTurn()
assert(guest.recoveries == 0, "native resync cancels escalation")
scenario({mode=2})
nextTurn()
host.host, guest.host = 1, 1
advance(host,guest)
checkpoint(guest,host)
assert(host.recoveries == 0 and guest.recoveries == 0, "migration cancels escalation")
scenario({mode=2})
guest.network.RequestSnapshot = nil
nextTurn()
assert(guest.recoveries == 0, "Balanced waits after missing API")
nextTurn()
assert(guest.recoveries == 1)
scenario({mode=3})
sameTurn()
assert(guest.recoveries == 1 and guest.snapshotCount == 0, "Strict can react on the same turn")
scenario({mode=4})
sameTurn(); nextTurn(); nextTurn()
assert(guest.recoveries == 0 and guest.snapshotCount == 0 and #guest.notices == 0)
hotkey(); hotkey()
assert(guest.recoveries == 0 and guest.snapshotCount == 0, "Diagnostic blocks manual requests too")
scenario({language="en_US"})
cycle()
assert(guest.preferences.MPG_RecoveryMode == 2 and guest.notices[1]:find("snapshot"))
nextTurn()
assert(guest.snapshotCount == 0, "switching mode starts a new evidence window")
nextTurn()
cycle(); cycle()
assert(guest.preferences.MPG_RecoveryMode == 4)
nextTurn()
assert(guest.recoveries == 0, "switching cancels pending escalation")
guest = peer(1,{preferences=guest.preferences})
guest.tick(1)
hotkey()
assert(guest.notices[1]:find("Diagnostic"), "stored local mode")
cycle()
assert(guest.preferences.MPG_RecoveryMode == 1)
scenario({mode=999})
sameTurn(); nextTurn()
assert(guest.snapshotCount == 1 and guest.recoveries == 0, "unknown settings default to Seamless")
print("PASS: 0.6 modes, silent clean checks, snapshot recovery, escalation, cancellation, UI settings")

scenario()
nextTurn(true)
guest.tick(60)
assert(guest.snapshotCount == 0, "no timer-based recovery in active turn")
guest.damage = 0
sameTurn()
assert(guest.snapshotCount == 0, "fresh matching checkpoint cancels queued snapshot")
scenario()
nextTurn(true)
guest.core.MPG_Sample.fire(0,{Turn=guest.turn, Seq=2, Protocol=5})
finishTurn(guest)
assert(guest.snapshotCount == 0, "incomplete sample invalidates stale request")
scenario()
nextTurn(true)
guest.online = false
finishTurn(guest)
assert(guest.snapshotCount == 0, "disconnect before turn end")
scenario()
nextTurn(true)
guest.resync = true
finishTurn(guest)
assert(guest.snapshotCount == 0, "native resync before turn end")
scenario()
nextTurn(true)
guest.host = 1
finishTurn(guest)
assert(guest.snapshotCount == 0, "new host before turn end")
scenario()
nextTurn(true)
cycle()
finishTurn(guest)
assert(guest.snapshotCount == 0, "changing mode cancels queued request")
scenario()
nextTurn(true)
guest.turn = guest.turn + 1
finishTurn(guest)
assert(guest.snapshotCount == 0, "late turn end cannot use old evidence")
scenario()
nextTurn(true)
guest.shutdown()
finishTurn(guest)
assert(guest.snapshotCount == 0, "shutdown unregisters the turn-end callback")
scenario()
nextTurn(true)
guest.damage = 0
local clean = {Turn=guest.turn, Seq=2, Protocol=5}
guest.core.MPG_Sample.fire(0,clean)
host.core.MPG_Sample.fire(0,clean)
for k,v in pairs(host.shared.MPG_Checkpoints[0].hashes) do clean[k]=v end
guest.core.MPG_Report.fire(0,clean)
finishTurn(guest)
assert(guest.snapshotCount == 0, "a newer clean report beats UI polling at turn end")
host,guest=peer(0,{warmup=true}),peer(1)
checkpoint(host,guest)
assert(#guest.shared.MPG_Checkpoints[0].differences == 0, "cached and on-demand rules agree")
print("PASS: local turn-end only, duplicate events, fresh evidence, disconnect, reload, migration, shutdown")

local function aiTurn(mismatch,seed)
  host.production="DISTRICT_CAMPUS"
  guest.production=mismatch and "DISTRICT_SEOWON" or host.production
  host.core.PlayerTurnStarted.fire(0)
  guest.core.PlayerTurnStarted.fire(0)
  guest.production=host.production
  guest.seed=seed or host.seed
  guest.core.PlayerTurnStarted.fire(0)
  advance(host,guest)
  checkpoint(host,guest)
end
host,guest=peer(0),peer(1)
guest.snapshotCount=0
guest.network.RequestSnapshot=function() guest.snapshotCount=guest.snapshotCount+1 end
aiTurn(true); aiTurn(true)
assert(guest.snapshotCount==0 and guest.shared.MPG_Checkpoints[0].signals[1]=="AIStart")
aiTurn(false,54); aiTurn(false,54)
assert(guest.snapshotCount==0 and guest.shared.MPG_Checkpoints[0].signals[1]=="RandomSeed")
aiTurn(true,54)
assert(guest.snapshotCount==0)
aiTurn(true,55)
assert(guest.snapshotCount==1 and guest.recoveries==0)
aiTurn(true,55)
assert(guest.snapshotCount==1)
host,guest=peer(0),peer(1)
host.human,guest.human=true,true
host.queueItem,guest.queueItem={},{}
aiTurn(true)
assert(#guest.shared.MPG_Checkpoints[0].signals==0 and #guest.shared.MPG_Checkpoints[0].differences==0)
host,guest=peer(0),peer(1,{mode=4})
aiTurn(true,54); aiTurn(true,54)
assert(guest.recoveries==0 and #guest.notices==0)
print("PASS: AI start-of-turn history, address-independent queues, correlated RNG and diagnostic mode")

-- Only synchronized player operations take samples. UI timing, fog of war and
-- player identity must never enter the digest. The mailbox is local to this load.
local samples = {}
ExposedMembers.MPG_Checkpoints = samples
include("MPG_Repair")
local guard = MPG_MapGuard
local catalog, baseline, staged
local unsafeRules = false

local function mix(hash, value)
  -- Keep the multiplication within signed 32-bit range on integer Lua builds.
  return (hash * 127 + (value % 16000057)) % 16000057
end

local function mixText(hash, text)
  text = tostring(text)
  hash = mix(hash, #text)
  for index = 1, #text do
    hash = mix(hash, string.byte(text, index))
  end
  return hash
end

local protocol, unavailable = 5, 16000057
ExposedMembers.MPG_Protocol = protocol
local rulesHash
local typeIDs
local warned = {}
local function skipped(name, reason)
  if warned[name] then return end
  warned[name] = true
  print("MPG skipped " .. name .. " " .. tostring(reason))
end

local function collectRules()
  local rows = {}
  local ids = {Resources = {}, Technologies = {}, Civics = {}, Buildings = {}, GreatPersonClasses = {}}
  local function readTable(spec)
    local start = #rows
    for row in GameInfo[spec[1]]() do
      local fields = {spec[1]}
      for i = 2, #spec do fields[i] = tostring(row[spec[i]]) end
      rows[#rows + 1] = mixText(1, table.concat(fields, "|"))
      local indices = ids[spec[1]]
      if indices then indices[#indices + 1] = row.Index end
    end
    rows[#rows + 1] = mix(mixText(1, spec[1]), #rows - start)
  end
  for _, spec in ipairs({
    {"Resources", "Index", "ResourceType", "ResourceClassType", "PrereqTech", "PrereqCivic", "Happiness"},
    {"Resource_Harvests", "ResourceType", "YieldType", "Amount", "PrereqTech"},
    {"Resource_YieldChanges", "ResourceType", "YieldType", "YieldChange"},
    {"Improvement_ValidResources", "ImprovementType", "ResourceType"},
    {"Districts", "Index", "DistrictType", "Cost", "PrereqTech", "PrereqCivic", "CityCenter", "InternalOnly"},
    {"Features", "Index", "FeatureType", "RequiresRiver", "Removable", "NaturalWonder"},
    {"Terrains", "Index", "TerrainType", "Mountain", "Hills", "Water"},
    {"Feature_ValidTerrains", "FeatureType", "TerrainType"},
    {"District_Adjacencies", "DistrictType", "YieldChangeId"},
    {"Buildings", "Index", "BuildingType", "Cost", "PrereqDistrict"},
    {"Improvements", "Index", "ImprovementType", "PrereqTech"},
    {"Units", "Index", "UnitType", "Cost", "Combat", "BaseMoves"},
    {"Technologies", "Index", "TechnologyType", "Cost"},
    {"Civics", "Index", "CivicType", "Cost"},
    {"AiFavoredItems", "ListType", "Item", "Favored", "Value", "StringVal", "MinDifficulty", "MaxDifficulty"},
    {"AiLists", "ListType", "LeaderType", "AgendaType", "System", "MinDifficulty", "MaxDifficulty"},
    {"AiBuildSpecializations", "SpecializationType", "BuildingYield", "IncludePopulation", "IncludeDefense",
      "IncludeMilitaryUnits", "IncludeTradeUnits", "PrioritizationYield", "PriorityOffset"},
    {"GlobalParameters", "Name", "Value"},
    {"Building_YieldChanges", "BuildingType", "YieldType", "YieldChange"},
    {"Improvement_YieldChanges", "ImprovementType", "YieldType", "YieldChange"},
    {"Adjacency_YieldChanges", "ID", "YieldType", "YieldChange", "TilesRequired", "OtherDistrictAdjacent",
      "AdjacentTerrain", "AdjacentFeature", "AdjacentRiver", "AdjacentImprovement", "AdjacentDistrict",
      "AdjacentResource", "AdjacentResourceClass", "PrereqCivic", "PrereqTech"},
    {"District_TradeRouteYields", "DistrictType", "YieldType", "YieldChangeAsOrigin",
      "YieldChangeAsDomesticDestination", "YieldChangeAsInternationalDestination"},
    {"GreatPersonClasses", "Index", "GreatPersonClassType", "UnitType", "DistrictType"},
    {"Resource_Consumption", "ResourceType", "Accumulate", "PowerProvided", "BaseExtractionRate",
      "ImprovedExtractionRate", "ObsoleteTech", "StockpileCap"},
    {"Building_ResourceCosts", "BuildingType", "ResourceType", "StartProductionCost", "PerTurnMaintenanceCost"},
    {"Units_XP2", "UnitType", "ResourceMaintenanceAmount", "ResourceCost", "ResourceMaintenanceType"},
    {"Strategies", "StrategyType", "VictoryType", "NumConditionsNeeded"},
    {"StrategyConditions", "StrategyType", "ConditionFunction", "StringValue", "ThresholdValue",
      "Forbidden", "Disqualifier", "Exclusive"},
    {"Strategy_Priorities", "StrategyType", "ListType"},
    {"AiOperationDefs", "OperationName", "TargetType", "TargetParameter", "EnemyType", "BehaviorTree",
      "Priority", "MaxTargetDistInRegion", "MaxTargetDistInArea", "MaxTargetDistInWorld", "MaxTargetStrength",
      "MaxTargetDefense", "MinOddsOfSuccess", "SelfStart", "MustBeAtWar", "MustHaveNukes", "MustHaveUnits",
      "OperationType", "AllowTargetUpdate", "TargetLuaScript", "ActiveEmergency"},
    {"AiOperationTeams", "TeamName", "OperationName", "MinUnits", "MaxUnits", "InitialStrengthAdvantage",
      "OngoingStrengthAdvantage", "SafeRallyPoint", "Condition"},
    {"AiOperationLimits", "ListType", "OperationType", "BaseValue", "DeltaValue"},
    {"UnitAiInfos", "UnitType", "AiType"},
    {"BehaviorTreeNodes", "TreeName", "NodeId", "JumpTo", "NodeType", "PrimaryKey"},
    {"RSTFlavors", "ObjectType", "Type", "Subtype", "Strategy", "Value"},
  }) do
    local start = #rows
    local ok, err = pcall(readTable, spec)
    if not ok then
      if spec[1] ~= "RSTFlavors" and spec[1] ~= "Resource_Consumption" and spec[1] ~= "Units_XP2"
          and spec[1] ~= "Building_ResourceCosts" then unsafeRules = true end
      for i = #rows, start + 1, -1 do rows[i] = nil end
      if ids[spec[1]] then ids[spec[1]] = {} end
      skipped(spec[1], err)
    end
  end
  table.sort(rows)
  for _, indices in pairs(ids) do table.sort(indices) end
  local hash = 1
  for _, row in ipairs(rows) do hash = mix(hash, row) end
  typeIDs, rulesHash = ids, hash
  local ok, data = pcall(guard.catalog)
  if ok then catalog = data else skipped("map catalog", data) end
  print(string.format("MPG rules fingerprints=%d", #rows))
  print(string.format("MPG profiles map=%s coexist=%s wetlands=%s",
    tostring(catalog ~= nil and not unsafeRules), tostring(catalog and catalog.coexist or false),
    tostring(catalog ~= nil and next(catalog.floods) ~= nil)))
end

-- Prepare static tables once during loading. Keep snapshot()'s lazy fallback
-- for clients where the load event was already dispatched.
if Events and Events.LoadScreenClose and GameConfiguration and GameConfiguration.IsNetworkMultiplayer then
  Events.LoadScreenClose.Add(function()
    if rulesHash or not GameConfiguration.IsNetworkMultiplayer() then return end
    local ok, reason = pcall(collectRules)
    if not ok then skipped("rules warmup", reason) end
  end)
end

local function cityDistricts(hash, city)
  local list = city:GetDistricts()
  local entries = {}
  for i = 0, list:GetNumDistricts() - 1 do
    local district = list:GetDistrictByIndex(i)
    if district then
      local position = mix(district:GetX(), district:GetY())
      local kind = mix(mix(position, district:GetType()), district:GetID())
      local status = mix(kind, district:IsComplete() and 1 or 0)
      entries[#entries + 1] = mix(status, district:IsPillaged() and 1 or 0)
    end
  end
  table.sort(entries)
  hash = mix(hash, city:GetID())
  for _, entry in ipairs(entries) do hash = mix(hash, entry) end
  return hash
end

local function orderedMembers(collection)
  local list = {}
  for _, item in collection:Members() do list[#list + 1] = item end
  table.sort(list, function(a, b) return a:GetID() < b:GetID() end)
  return list
end

-- Gameplay callbacks run during AI turns even when the host cannot submit
-- player operations. Retain two turns per slot, never live objects.
local openings = {}
local function production(hash, queue)
  local kind,item = queue:CurrentlyBuilding()
  -- Some implementations return an object as a secondary result.
  -- tostring(userdata/table) can contain a process-local address.
  for i=1,2 do
    local v = kind
    if i == 2 then v = item end
    local t = type(v)
    if t=="string" or t=="number" or t=="boolean" then
      hash = mixText(mixText(hash,t),v)
    else
      hash = mixText(hash,"-")
    end
  end
  return hash
end
local function observeOpening(id)
  if not GameConfiguration.IsNetworkMultiplayer() then return end
  local player = Players[id]
  if not player or not player:IsAlive() or player:IsHuman() then return end
  local turn = Game.GetCurrentGameTurn()
  local hash = mix(mix(1,turn),id)
  for _,city in ipairs(orderedMembers(player:GetCities())) do
    hash = production(mix(hash,city:GetID()),city:GetBuildQueue())
    hash = cityDistricts(hash,city)
  end
  local last = openings[id]
  if last and last.turn == turn then return end
  openings[id] = {turn=turn, hash=hash, prior=last and last.turn==turn-1 and last.hash or nil}
end
if GameEvents.PlayerTurnStarted then
  GameEvents.PlayerTurnStarted.Add(function(id)
    local ok,reason = pcall(observeOpening,id)
    if not ok then
      if id ~= nil then openings[id] = nil end
      skipped("AI opening",reason)
    end
  end)
end
local function aiOpening(players)
  local hash, turn = 1,Game.GetCurrentGameTurn()
  for _,id in ipairs(players) do
    local row = openings[id]
    if row then
      local value = row.turn==turn-1 and row.hash or (row.turn==turn and row.prior)
      if value then hash = mix(mix(hash,id),value) end
    end
  end
  return hash
end

-- Some methods are only exposed by particular rulesets. A missing reader
-- invalidates its whole section on both peers, never a partial checksum.
local function extend(result, majors, cities, units)
  local function section(name, read)
    local ok, hash = pcall(read)
    if not ok or not hash then
      skipped(name, hash or "unavailable")
      result[name] = unavailable
    else
      result[name] = hash
    end
  end
  local function players(name, read)
    section(name, function()
      local hash = 1
      for _, id in ipairs(majors) do hash = read(mix(hash, id), Players[id], id) end
      return hash
    end)
  end
  section("Structures", function()
    if #typeIDs.Buildings == 0 then return end
    local hash = 1
    for _, city in ipairs(cities) do
      local buildings = city:GetBuildings()
      hash = mix(hash, city:GetID())
      for _, index in ipairs(typeIDs.Buildings) do
        if buildings:HasBuilding(index) then
          hash = mix(mix(hash, index), buildings:IsPillaged(index) and 1 or 0)
        end
      end
    end
    return hash
  end)
  section("Actions", function()
    local hash = 1
    for _, unit in ipairs(units) do
      hash = mix(hash, unit:GetBuildCharges())
      hash = mix(hash, unit:GetAttacksRemaining())
      hash = mix(hash, unit:GetFortifyTurns())
    end
    return hash
  end)
  section("Beliefs", function()
    local hash = 1
    for _, id in ipairs(majors) do
      local faith = Players[id]:GetReligion()
      hash = mix(hash, faith:GetPantheon())
      hash = mix(hash, faith:GetReligionTypeCreated())
    end
    for _, city in ipairs(cities) do hash = mix(hash, city:GetReligion():GetMajorityReligion()) end
    return hash
  end)
  players("Diplomacy", function(hash, player, id)
    local diplomacy = player:GetDiplomacy()
    for _, other in ipairs(majors) do
      if id ~= other then
        hash = mix(hash, diplomacy:HasMet(other) and 1 or 0)
        hash = mix(hash, diplomacy:IsAtWarWith(other) and 1 or 0)
        hash = mix(hash, diplomacy:HasDeclaredFriendship(other) and 1 or 0)
        hash = mix(hash, diplomacy:HasAllied(other) and 1 or 0)
      end
    end
    return hash
  end)
  players("Governors", function(hash, player)
    local governors = player:GetGovernors()
    return mix(mix(hash, governors:GetGovernorPoints()), governors:GetGovernorPointsSpent())
  end)
  players("Policies", function(hash, player)
    local culture = player:GetCulture()
    local slots = culture:GetNumPolicySlots()
    hash = mix(mix(hash, culture:GetAnarchyTurns()), slots)
    for slot = 0, slots - 1 do hash = mix(hash, culture:GetSlotPolicy(slot)) end
    return hash
  end)
  players("Trade", function(hash, player)
    local trade = player:GetTrade()
    return mix(mix(hash, trade:CountOutgoingRoutes()), trade:GetOutgoingRouteCapacity())
  end)
  players("GreatPeople", function(hash, player)
    assert(#typeIDs.GreatPersonClasses > 0, "no classes")
    local points = player:GetGreatPeoplePoints()
    for _, class in ipairs(typeIDs.GreatPersonClasses) do
      hash = mix(hash, math.floor(points:GetPointsTotal(class) * 100))
    end
    return hash
  end)
  players("Progress", function(hash, player)
    local techs, culture = player:GetTechs(), player:GetCulture()
    hash = mix(hash, techs:GetResearchingTech())
    hash = mix(hash, culture:GetProgressingCivic())
    for _, tech in ipairs(typeIDs.Technologies) do
      hash = mix(hash, math.floor(techs:GetResearchProgress(tech) * 100))
      hash = mix(hash, techs:HasBoostBeenTriggered(tech) and 1 or 0)
    end
    for _, civic in ipairs(typeIDs.Civics) do
      hash = mix(hash, culture:HasBoostBeenTriggered(civic) and 1 or 0)
    end
    return hash
  end)
  section("Climate", function()
    if not GameClimate then return end
    local hash = mix(1, GameClimate.GetClimateChangeLevel())
    hash = mix(hash, GameClimate.GetNumActiveDroughts())
    hash = mix(hash, GameClimate.GetNumActiveStorms())
    hash = mix(hash, GameClimate.GetTilesFlooded())
    return mix(hash, GameClimate.GetTilesSubmerged())
  end)
  -- Log-only signals. Never draw a random number or write back the seed.
  section("RandomSeed", function()
    local seed = Game.GetRandomSeed()
    if type(seed) == "number" then return mixText(1,seed) end
  end)
  -- The RST gameplay script exports its cache. Never call its AI callbacks
  -- to populate a missing entry: that would advance the simulation.
  local rst = ExposedMembers.RST
  result.TiePatch = (rst and rst.Data and (rst.MPGTieOrder == 3 and 3 or 1)) or 0
  if result.TiePatch ~= 0 then
    section("AIStrategy", function()
      local hash = 1
      for _, id in ipairs(majors) do
        local data = rst.Data[id]
        hash = mix(hash, id)
        if data then
          for _, key in ipairs({"ActiveStrategy", "ActiveDefense", "ActiveCatching", "ActiveEnough",
              "ActivePeace", "ActiveAtWar", "ActiveScience", "ActiveCulture", "ActiveThreat",
              "ActiveNaval", "TurnRefreshStrategy", "TurnRefreshData", "TurnRefreshNaval"}) do
            hash = mixText(hash, data[key])
          end
        else
          hash = mixText(hash, "missing")
        end
      end
      return hash
    end)
  else
    result.AIStrategy = unavailable
  end
  section("Properties", function()
    local rows = {}
    for key, value in pairs(Game.GetProperties()) do
      local kind = type(value)
      if type(key) == "string" and (kind == "boolean" or kind == "string" or kind == "number") then
        rows[#rows + 1] = mixText(mixText(mixText(1, key), kind), value)
      end
    end
    table.sort(rows)
    local hash = 1
    for _, row in ipairs(rows) do hash = mix(hash, row) end
    return hash
  end)
end

local function snapshot()
  if not rulesHash then collectRules() end
  local map = guard.scan(mix, catalog)
  local districts = map.districts

  local cities, units, stocks, balances, research = 1, 1, 1, 1, 1
  local players = PlayerManager.GetAliveIDs()
  local majors, allCities, allUnits = {}, {}, {}
  table.sort(players)
  for _, id in ipairs(players) do
    local player = Players[id]
    cities, units = mix(cities, id), mix(units, id)
    districts = mix(districts, id)
    for _, city in ipairs(orderedMembers(player:GetCities())) do
      allCities[#allCities + 1] = city
      cities = mix(cities, city:GetID())
      cities = mix(cities, city:GetX())
      cities = mix(cities, city:GetY())
      cities = mix(cities, city:GetPopulation())
      cities = production(cities,city:GetBuildQueue())
      districts = cityDistricts(districts, city)
    end
    for _, unit in ipairs(orderedMembers(player:GetUnits())) do
      allUnits[#allUnits + 1] = unit
      units = mix(units, unit:GetID())
      units = mix(units, unit:GetType())
      units = mix(units, unit:GetX())
      units = mix(units, unit:GetY())
      units = mix(units, unit:GetDamage())
      units = mix(units, unit:GetMovesRemaining())
    end
    if player:IsMajor() then
      majors[#majors + 1] = id
      stocks = mix(stocks, id)
      local resources = player:GetResources()
      for _, resource in ipairs(typeIDs.Resources) do
        stocks = mix(stocks, resources:GetResourceAmount(resource))
      end
      research = mix(research, id)
      local techs, culture = player:GetTechs(), player:GetCulture()
      for _, tech in ipairs(typeIDs.Technologies) do
        research = mix(research, techs:HasTech(tech) and 1 or 0)
      end
      for _, civic in ipairs(typeIDs.Civics) do
        research = mix(research, culture:HasCivic(civic) and 1 or 0)
      end
      balances = mix(balances, id)
      balances = mix(balances, math.floor(player:GetTreasury():GetGoldBalance() * 100))
      balances = mix(balances, math.floor(player:GetReligion():GetFaithBalance() * 100))
    end
  end
  local result = {Rules = rulesHash, Land = map.land, Deposits = map.deposits, MapProof = map.proof, Districts = districts,
    Cities = cities, Units = units, Stocks = stocks, Balances = balances, Research = research,
    AIStart = aiOpening(players)}
  extend(result, majors, allCities, allUnits)
  return result, map
end

-- The UI only attests to the current Steam host, connection, mode and
-- local session generation. It never supplies a tile or a replacement value.
local function access(sender)
  if not GameConfiguration.IsNetworkMultiplayer() or type(sender) ~= "number" or not Players[sender]
      or not ExposedMembers.MPG_Access then return end
  local ok, host, writable, epoch = pcall(ExposedMembers.MPG_Access)
  if not ok then skipped("host identity", host); return end
  if host ~= sender or type(epoch) ~= "number" then return end
  return epoch, writable == true
end

-- A report compares the saved sample, never two independently timed worlds.
local function sample(sender, params)
  local turn = Game.GetCurrentGameTurn()
  if type(params) ~= "table" or params.Turn ~= turn
      or (params.Seq ~= 1 and params.Seq ~= 2 and params.Seq ~= 3) then return end
  local epoch, writable = access(sender)
  if not epoch then return end
  if params.Protocol ~= protocol then
    if type(params.Protocol)=="number" then
      baseline,staged = nil,nil
      ExposedMembers.MPG_VersionConflict = {host=sender,turn=turn,protocol=params.Protocol}
    end
    return
  end
  ExposedMembers.MPG_VersionConflict = nil
  local previous = samples[sender]
  if previous and previous.turn == turn and previous.seq >= params.Seq then return end
  local prior = baseline
  baseline, staged = nil, nil
  local ok, result, map = pcall(snapshot)
  if not ok then
    print("MPG sample failed " .. tostring(result))
    return
  end
  local checkpoint = {turn = turn, seq = params.Seq, hashes = result}
  samples[sender] = checkpoint
  if writable and catalog and not unsafeRules then
    local adjacent = prior and prior.host == sender and prior.epoch == epoch and
      ((turn == prior.turn and params.Seq == prior.seq + 1)
        or (turn == prior.turn + 1 and params.Seq == 1))
    staged = {host=sender, turn=turn, seq=params.Seq, epoch=epoch, map=map,
      previous=adjacent and prior.map or nil, checkpoint=checkpoint}
  end
end

local function compareHashes(hashes, params)
  local differences, omitted, signals = {}, {}, {}
  for name, value in pairs(hashes) do
    local remote = params[name]
    if type(remote) ~= "number" or remote < 0 or remote > unavailable or remote % 1 ~= 0 then return end
    if remote == unavailable or value == unavailable then
      omitted[#omitted + 1] = name
    elseif remote ~= value then
      local diagnostic = name == "RandomSeed" or name == "Properties" or name == "AIStrategy"
        or name == "MapProof" or name == "AIStart"
      local list = diagnostic and signals or differences
      list[#list + 1] = name
    end
  end
  table.sort(differences)
  table.sort(omitted)
  table.sort(signals)
  return differences, omitted, signals
end

local function identical(a, b)
  for key, value in pairs(a) do if b[key] ~= value then return false end end
  return true
end

local function attemptRepair(frame, params, differences)
  if not frame.previous then return end
  local fields = {}
  for _, name in ipairs(differences) do
    if name ~= "Land" and name ~= "Deposits" then return end
    fields[name] = true
  end
  local sites = guard.plan(catalog, frame.previous, fields)
  if not sites then return end
  local field = table.concat(differences,"+")
  -- At most two candidate tiles, hence at most three read-only projections.
  -- A legitimate harvest on one tile must not mask a loss on the other.
  local first,second,expected,ambiguous
  local function project(one,two)
    local edits = {[one.index]=one}
    if two then edits[two.index]=two end
    local map = guard.scan(mix,catalog,edits)
    if map.proof == params.MapProof and map.land == params.Land and
        map.deposits == params.Deposits and map.districts == frame.map.districts then
      if first then ambiguous = true end
      first,second = one,two
    end
    return map
  end
  local partial = project(sites[1])
  if sites[2] then
    project(sites[2])
    project(sites[1],sites[2])
  end
  if not first or ambiguous or not guard.canApply(catalog, first)
      or (second and not guard.canApply(catalog,second)) then return end
  if second then
    expected = {}
    for k,v in pairs(frame.checkpoint.hashes) do expected[k] = v end
    expected.Land, expected.Deposits, expected.MapProof = partial.land,partial.deposits,partial.proof
  end
  -- Orders between sample and report (including harvesting, capture and
  -- district replacement) invalidate a correction. Do not write stale data.
  if not identical(frame.checkpoint.hashes, snapshot()) then return end
  local after,map
  for i,site in ipairs({first,second}) do
    local epoch, writable = access(frame.host)
    if not writable or epoch ~= frame.epoch or Game.GetCurrentGameTurn() ~= frame.turn then
      return nil,nil,after
    end
    local ok, applied = pcall(guard.apply, catalog, site)
    -- No second write after an unexpected engine callback. The first
    -- confirmed tile is not rolled back by another speculative mutation.
    after,map = snapshot()
    if not ok or not applied or not identical(after, i==1 and expected or params) then
      local status = ok and applied and "unconfirmed" or "refused"
      print("MPG repair " .. status .. " field=" .. field .. " turn=" .. frame.turn .. " step=" .. i)
      return nil,nil,after
    end
  end
  return after,map,nil,second and 2 or 1
end

local function report(sender, params)
  local checkpoint = samples[sender]
  if not checkpoint or checkpoint.differences or checkpoint.processing or type(params) ~= "table"
      or params.Protocol ~= protocol or params.Turn ~= Game.GetCurrentGameTurn()
      or params.Turn ~= checkpoint.turn or params.Seq ~= checkpoint.seq then return end
  local epoch, writable = access(sender)
  if not epoch then return end
  local differences, omitted, signals = compareHashes(checkpoint.hashes, params)
  if not differences then return end
  local frame = staged
  staged = nil
  if writable and frame and frame.checkpoint == checkpoint and frame.epoch == epoch then
    if (#differences == 1 or #differences == 2) and #signals == 1 and signals[1] == "MapProof"
        and params.MapProof ~= unavailable and checkpoint.hashes[differences[1]] ~= unavailable then
      local field = table.concat(differences,"+")
      local compatible = true
      for _, name in ipairs(omitted) do
        if checkpoint.hashes[name] ~= params[name] then compatible = false end
      end
      if compatible then
        checkpoint.processing = true
        local ok, verified, map, residual, count = pcall(attemptRepair, frame, params, differences)
        checkpoint.processing = nil
        if not ok then
          skipped("map repair", verified)
        elseif verified then
          checkpoint.hashes, checkpoint.repaired, frame.map = verified, field, map
          differences, signals = {}, {}
          checkpoint.repairCount = count
          print(string.format("MPG repair verified turn=%d seq=%d field=%s tiles=%d", frame.turn, frame.seq, field,count))
        elseif residual and not identical(residual, params) then
          differences, omitted, signals = compareHashes(residual, params)
          checkpoint.hashes = residual
        end
      end
    end
    if identical(checkpoint.hashes, params) then
      -- Never retain a chain of older frames or expose the ledger to UI.
      baseline = {host=sender, epoch=epoch, turn=frame.turn, seq=frame.seq, map=frame.map}
    end
  end
  checkpoint.differences = differences
  checkpoint.omitted, checkpoint.signals = omitted, signals
  local function names(list) return #list == 0 and "none" or table.concat(list, ",") end
  print(string.format("MPG check sender=%d turn=%d seq=%d differences=%s signals=%s skipped=%s",
    sender, checkpoint.turn, checkpoint.seq, names(differences), names(signals), names(omitted)))
end

GameEvents.MPG_Sample.Add(sample)
GameEvents.MPG_Report.Add(report)

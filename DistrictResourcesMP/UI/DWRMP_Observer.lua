local placements = {}
local removals = {}
local ready = false

local function onLoadScreenClose()
  ready = true
end

local function onDistrictAdded(ownerID, districtID, cityID, x, y)
  if not ready then return end
  local plot = Map.GetPlot(x, y)
  if not plot then return end
  placements[plot:GetIndex()] = {owner = ownerID, district = districtID, city = cityID}
end

local function onResourceRemoved(x, y, resourceID)
  if not ready or type(resourceID) ~= "number" or resourceID == -1 then return end
  local plot = Map.GetPlot(x, y)
  local resource = GameInfo.Resources[resourceID]
  if plot and resource then
    local index = plot:GetIndex()
    local prior = removals[index]
    if prior == nil or prior == resource.Index then
      removals[index] = resource.Index
    else
      -- A batch with two different removals cannot identify the original deposit.
      removals[index] = false
    end
  end
end

local function publishRequests()
  if next(placements) == nil and next(removals) == nil then return end
  -- Both notifications must come from the same publication of game events.
  -- An earlier harvest on an empty tile must not be replayed as a deposit.
  local observedPlacements, observedRemovals = placements, removals
  placements, removals = {}, {}

  local reporterID = Game.GetLocalPlayer()
  local reporter = Players[reporterID]
  if not reporter or not reporter:IsAlive() or not reporter:IsHuman() then return end

  local orderedPlots = {}
  for plotIndex in pairs(observedPlacements) do
    if type(observedRemovals[plotIndex]) == "number" then
      orderedPlots[#orderedPlots + 1] = plotIndex
    end
  end
  table.sort(orderedPlots)

  for _, plotIndex in ipairs(orderedPlots) do
    local placement = observedPlacements[plotIndex]
    local plot = Map.GetPlotByIndex(plotIndex)
    local owner = Players[placement.owner]
    -- For AI districts more than one client can see the same event.
    -- The gameplay handler deduplicates their reports.
    if owner and (placement.owner == reporterID or not owner:IsHuman())
        and plot and plot:GetResourceType() == -1 and plot:GetOwner() == placement.owner
        and plot:GetDistrictID() == placement.district then
      local accepted = UI.RequestPlayerOperation(reporterID, PlayerOperations.EXECUTE_SCRIPT, {
        OnStart = "DWRMP_RestoreDistrictResource",
        Plot = plotIndex,
        Owner = placement.owner,
        City = placement.city,
        District = placement.district,
        Resource = observedRemovals[plotIndex],
        Turn = Game.GetCurrentGameTurn(),
      })
      if accepted == false then
        print(string.format("DWRMP operation rejected plot=%d reporter=%d", plotIndex, reporterID))
      end
    end
  end
end

Events.LoadScreenClose.Add(onLoadScreenClose)
Events.DistrictAddedToMap.Add(onDistrictAdded)
Events.ResourceRemovedFromMap.Add(onResourceRemoved)
Events.GameCoreEventPublishComplete.Add(publishRequests)

ContextPtr:SetShutdown(function()
  Events.LoadScreenClose.Remove(onLoadScreenClose)
  Events.DistrictAddedToMap.Remove(onDistrictAdded)
  Events.ResourceRemovedFromMap.Remove(onResourceRemoved)
  Events.GameCoreEventPublishComplete.Remove(publishRequests)
end)

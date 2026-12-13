-- Gameplay only. This module has no registered operations or UI writers.
-- The network never supplies a plot index, target resource, amount or feature.
MPG_MapGuard = {}
local guard = MPG_MapGuard
local restoredKey = "DWRMP_RestoredDistrictV1"

local function valid(n)
  return type(n) == "number" and n >= 0 and n % 1 == 0
end

-- Independent from the normal base-127 checksums. Keep products exact on
-- both floating-point and signed 32-bit Lua implementations.
local function seal(hash, n)
  return (hash * 113 + n % 15000017) % 15000017
end

local floodplain = {
  TERRAIN_GRASS = "FEATURE_FLOODPLAINS_GRASSLAND",
  TERRAIN_PLAINS = "FEATURE_FLOODPLAINS_PLAINS",
  TERRAIN_DESERT = "FEATURE_FLOODPLAINS",
  TERRAIN_TUNDRA = "FEATURE_FLOODPLAINS_TUNDRA"
}

function guard.catalog()
  local data = {resources = {}, districts = {}, floods = {}, wet = {}}
  local coexist = GlobalParameters and tonumber(GlobalParameters.MPG_DWR_PROFILE) == 1
  data.coexist = coexist
  data.coexistMP = coexist and tonumber(GlobalParameters.MPG_DWR_MP) == 1
  for row in GameInfo.Resources() do
    local class = row.ResourceClassType
    if class == "RESOURCECLASS_STRATEGIC" or (coexist and
        (class == "RESOURCECLASS_LUXURY" or class == "RESOURCECLASS_BONUS")) then
      data.resources[row.Index] = true
    end
  end
  local function flag(v) return v == true or v == 1 end
  for row in GameInfo.Districts() do
    if row.DistrictType and row.DistrictType ~= "DISTRICT_CITY_CENTER"
        and not flag(row.CityCenter) and not flag(row.InternalOnly) then
      data.districts[row.Index] = true
    end
  end
  local features, validTerrain = {}, {}
  for row in GameInfo.Features() do
    if row.FeatureType then features[row.FeatureType] = row.Index end
  end
  data.swamp = features.FEATURE_JNR_SWAMP
  if data.swamp then
    for row in GameInfo.Feature_ValidTerrains() do
      if row.FeatureType and row.FeatureType == floodplain[row.TerrainType] then validTerrain[row.TerrainType] = true end
    end
    for row in GameInfo.Terrains() do
      local target = features[floodplain[row.TerrainType]]
      if target and validTerrain[row.TerrainType] then
        data.floods[row.Index], data.wet[target] = target, true
      end
    end
  end
  return data
end

-- Record only sites which could become eligible BEFORE the next checkpoint.
-- Projecting an alternative is read-only, including plot properties.
function guard.scan(mix, data, projection)
  local land, deposits, districts = 1, 1, 1
  local size = Map.GetPlotCount()
  local proof, sites = seal(7, size), {}
  for index = 0, size - 1 do
    local plot = Map.GetPlotByIndex(index)
    local owner, terrain = plot:GetOwner(), plot:GetTerrainType()
    local feature, improvement = plot:GetFeatureType(), plot:GetImprovementType()
    local district, resource = plot:GetDistrictType(), plot:GetResourceType()
    local count = resource >= 0 and plot:GetResourceCount() or 0
    local marker = -1
    if data and data.swamp and (feature == data.swamp or data.wet[feature]) and plot.GetProperty then
      marker = tonumber(plot:GetProperty("IsSwamp") or -1) or -1
    end
    local stamp
    if data and data.coexistMP and district >= 0 and plot.GetProperty then
      stamp = plot:GetProperty(restoredKey)
    end
    local edit = projection and projection[index]
    if edit then
      if edit.kind == "Deposits" then
        resource, count = edit.resource, edit.count
        if edit.stamp then stamp = edit.stamp end
      else
        feature, marker = edit.target, 0
      end
    end
    land = mix(mix(mix(mix(land, owner), terrain), feature), improvement)
    if plot.IsImprovementPillaged then land = mix(land, improvement >= 0 and plot:IsImprovementPillaged() and 1 or 0) end
    if plot.GetWonderType then land = mix(land, plot:GetWonderType()) end
    land = mix(land, plot:GetRouteType())
    deposits = mix(deposits, resource)
    if resource >= 0 then deposits = mix(deposits, count) end
    districts = mix(districts, district)

    if resource >= 0 or district >= 0 or feature >= 0 then
      proof = seal(seal(seal(seal(proof, index), owner), terrain), feature)
      proof = seal(seal(seal(seal(proof, resource), count), district), marker)
      if district >= 0 and plot.GetDistrictID then proof = seal(proof, plot:GetDistrictID()) end
      if data and data.coexistMP and district >= 0 then
        local key = stamp == nil and "" or tostring(stamp)
        deposits, proof = mix(deposits, #key), seal(proof, #key)
        for i=1,#key do
          local b = string.byte(key,i)
          deposits, proof = mix(deposits,b), seal(proof,b)
        end
      end
    end
    if not projection and data and owner >= 0 and district == -1 then
      if data.resources[resource] and valid(count) and count > 0 then
        sites[#sites+1] = {kind="Deposits", index=index, owner=owner, terrain=terrain,
          resource=resource, count=count}
      elseif feature == data.swamp and marker == 1 and data.floods[terrain]
          and resource == -1 and improvement == -1 and plot.IsRiver and plot:IsRiver() then
        sites[#sites+1] = {kind="Land", index=index, owner=owner, terrain=terrain,
          target=data.floods[terrain]}
      end
    end
  end
  return {land=land, deposits=deposits, districts=districts, proof=proof, sites=sites, size=size}
end

local function eligible(data, site)
  local plot = Map.GetPlotByIndex(site.index)
  if not plot or plot:GetOwner() ~= site.owner or plot:GetTerrainType() ~= site.terrain
      or plot:GetImprovementType() ~= -1 or plot:IsCity()
      or plot:GetWonderType() ~= -1 then return false end
  local player = Players[site.owner]
  if not player or not player:IsAlive() then return false end
  if site.kind == "Deposits" then
    local resource = plot:GetResourceType()
    -- Some coexistence scripts restore a fixed quantity of one. Permit
    -- a count-only correction solely for this exact transition.
    if resource ~= -1 and not (data.coexist and resource == site.resource
        and (site.count > 1 and plot:GetResourceCount() == 1 or
          site.stamp and plot:GetResourceCount() == site.count)) then return false end
    local kind, id = plot:GetDistrictType(), plot:GetDistrictID()
    if not data.districts[kind] or not valid(id) then return false end
    local district = player:GetDistricts():FindID(id)
    if not district or district:GetID() ~= id or district:GetOwner() ~= site.owner
        or district:GetType() ~= kind or district:GetX() ~= plot:GetX()
        or district:GetY() ~= plot:GetY() or district:IsPillaged() then return false end
    local city = district:GetCity()
    if not city or city:GetOwner() ~= site.owner or not valid(city:GetID()) then return false end
    if site.stamp then
      return data.coexistMP and plot.GetProperty and plot.SetProperty
        and plot:GetProperty(restoredKey) == nil
        and site.stamp == string.format("%d/%d/%d",site.owner,city:GetID(),id)
    end
    return true
  end
  return plot:GetResourceType() == -1 and plot:GetDistrictType() == -1 and plot:GetFeatureType() == -1 and plot:IsRiver()
    and plot:GetProperty("IsSwamp") == 1 and plot.SetProperty ~= nil
end

-- Every proposed value is derived locally. Coexistence MP 0.2 restores
-- exactly one unit and records the owner/city/district key after success.
local function candidate(data, site)
  if data.coexistMP and site.kind == "Deposits" then
    local plot = Map.GetPlotByIndex(site.index)
    if not plot or not data.districts[plot:GetDistrictType()] or not plot.GetProperty then return end
    if plot:GetProperty(restoredKey) == nil then
      local player,id = Players[site.owner],plot:GetDistrictID()
      if not player or not valid(id) then return end
      local district = player:GetDistricts():FindID(id)
      local city = district and district:GetCity()
      if not city or not valid(city:GetID()) then return end
      site = {kind=site.kind,index=site.index,owner=site.owner,terrain=site.terrain,
        resource=site.resource,count=1,stamp=string.format("%d/%d/%d",site.owner,city:GetID(),id)}
    end
  end
  if eligible(data,site) then return site end
end

function guard.plan(data, prior, fields)
  if not data or not prior or prior.size ~= Map.GetPlotCount() then return end
  local choices = {}
  for _, site in ipairs(prior.sites) do
    if fields[site.kind] then
      local change = candidate(data,site)
      if change then
        if #choices == 2 then return end
        choices[#choices+1] = change
      end
    end
  end
  if #choices > 0 then return choices end
end

function guard.canApply(data, site)
  if not eligible(data,site) then return false end
  if site.kind == "Land" then return TerrainBuilder and TerrainBuilder.SetFeatureType end
  local plot = Map.GetPlotByIndex(site.index)
  if plot:GetResourceType() == -1 then return ResourceBuilder and ResourceBuilder.SetResourceType end
  return plot:GetResourceCount() == site.count or (ResourceBuilder and ResourceBuilder.SetResourceCount)
end

function guard.apply(data, site)
  if not eligible(data, site) then return false end
  local plot = Map.GetPlotByIndex(site.index)
  if site.kind == "Deposits" then
    if plot:GetResourceType() == -1 then
      if not ResourceBuilder or not ResourceBuilder.SetResourceType then return false end
      ResourceBuilder.SetResourceType(plot, site.resource, site.count)
    elseif plot:GetResourceCount() ~= site.count then
      if not ResourceBuilder or not ResourceBuilder.SetResourceCount then return false end
      ResourceBuilder.SetResourceCount(plot, site.count)
    end
    if plot:GetResourceType() ~= site.resource or plot:GetResourceCount() ~= site.count then return false end
    if not site.stamp then return true end
    if plot:GetProperty(restoredKey) == nil then plot:SetProperty(restoredKey,site.stamp) end
    return plot:GetProperty(restoredKey) == site.stamp
  end
  if not TerrainBuilder or not TerrainBuilder.SetFeatureType then return false end
  TerrainBuilder.SetFeatureType(plot, site.target)
  if plot:GetFeatureType() ~= site.target then return false end
  if plot:GetProperty("IsSwamp") == 1 then plot:SetProperty("IsSwamp", 0) end
  return plot:GetProperty("IsSwamp") == 0
end

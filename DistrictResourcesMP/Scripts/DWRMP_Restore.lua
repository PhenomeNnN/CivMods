local RESTORED_PROPERTY = "DWRMP_RestoredDistrictV1"

local function isIndex(value)
  return type(value) == "number" and value >= 0 and value % 1 == 0
end

local function restore(reporterID, request)
  local reporter = Players[reporterID]
  if not reporter or not reporter:IsAlive() or not reporter:IsHuman() then return end
  if type(request) ~= "table" or request.Turn ~= Game.GetCurrentGameTurn()
      or not isIndex(request.Plot) or request.Plot >= Map.GetPlotCount()
      or not isIndex(request.Owner) or not isIndex(request.City)
      or not isIndex(request.District) or not isIndex(request.Resource) then
    return
  end

  local owner = Players[request.Owner]
  if not owner or not owner:IsAlive() or (owner:IsHuman() and reporterID ~= request.Owner) then return end
  local resource = GameInfo.Resources[request.Resource]
  if not resource or resource.Index ~= request.Resource then return end

  local plot = Map.GetPlotByIndex(request.Plot)
  if not plot or plot:GetOwner() ~= request.Owner
      or plot:GetDistrictID() ~= request.District or plot:GetResourceType() ~= -1 then
    return
  end

  local district = owner:GetDistricts():FindID(request.District)
  if not district or district:GetX() ~= plot:GetX() or district:GetY() ~= plot:GetY() then return end
  local city = district:GetCity()
  if not city or city:GetID() ~= request.City then return end
  local districtKey = string.format("%d/%d/%d", request.Owner, request.City, request.District)
  if plot:GetProperty(RESTORED_PROPERTY) == districtKey then return end

  ResourceBuilder.SetResourceType(plot, resource.Index, 1)
  if plot:GetResourceType() == resource.Index then
    plot:SetProperty(RESTORED_PROPERTY, districtKey)
    print(string.format("DWRMP restore turn=%d plot=%d owner=%d district=%d resource=%s",
      request.Turn, request.Plot, request.Owner, request.District, resource.ResourceType))
  end
end

GameEvents.DWRMP_RestoreDistrictResource.Add(restore)

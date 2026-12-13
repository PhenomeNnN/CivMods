local function makeEvent()
  local handler
  return {
    Add = function(h) assert(not handler); handler = h end,
    Remove = function(h) assert(handler == h); handler = nil end,
    emit = function(...) if handler then handler(...) end end,
  }
end

local function makePeer(localPlayer)
  local peer = {requests = {}, writes = 0, turn = 40}
  local plot = { index = 0, owner = 1, district = 11, resource = -1, properties = {} }
  function plot:GetIndex() return self.index end
  function plot:GetOwner() return self.owner end
  function plot:GetDistrictID() return self.district end
  function plot:GetResourceType() return self.resource end
  function plot:GetX() return 2 end
  function plot:GetY() return 3 end
  function plot:GetProperty(key) return self.properties[key] end
  function plot:SetProperty(key, value) self.properties[key] = value end
  peer.plot = plot

  local district = { GetX = plot.GetX, GetY = plot.GetY }
  function district:GetCity() return { GetID = function() return 9 end } end
  local players = {}
  for playerID = 0, 2 do
    players[playerID] = {
      IsAlive = function() return true end,
      IsHuman = function() return playerID < 2 end,
      GetDistricts = function()
        return { FindID = function(_, id)
          if plot.owner == playerID and plot.district == id then return district end
        end }
      end,
    }
  end

  local game = { GetCurrentGameTurn = function() return peer.turn end }
  local map = {
    GetPlot = function(x, y) if x == 2 and y == 3 then return plot end end,
    GetPlotCount = function() return 1 end,
    GetPlotByIndex = function(index) if index == 0 then return plot end end,
  }
  local env = { Map = map, Players = players, Game = game }
  peer.restoreEvent = makeEvent()
  env.GameEvents = { DWRMP_RestoreDistrictResource = peer.restoreEvent }
  env.GameInfo = { Resources = { [0] = { Index = 0, ResourceType = 'RESOURCE_IRON' },
    [1] = { Index = 1, ResourceType = 'RESOURCE_COAL' } } }
  env.ResourceBuilder = { SetResourceType = function(target, resource, amount)
    assert(target == plot and amount == 1)
    target.resource = resource
    peer.writes = peer.writes + 1
  end }
  setmetatable(env, { __index = _G })
  assert(load(gameplaySource, 'gameplay', 't', env))()

  local uiEnv = {
    Map = map,
    GameInfo = env.GameInfo,
    Players = players,
    Game = { GetLocalPlayer = function() return localPlayer end, GetCurrentGameTurn = game.GetCurrentGameTurn },
    Events = {
      LoadScreenClose = makeEvent(),
      DistrictAddedToMap = makeEvent(),
      ResourceRemovedFromMap = makeEvent(),
      GameCoreEventPublishComplete = makeEvent(),
    },
    PlayerOperations = { EXECUTE_SCRIPT = 17 },
    UI = { RequestPlayerOperation = function(sender, operation, parameters)
      assert(sender == localPlayer and operation == 17)
      assert(parameters.OnStart == 'DWRMP_RestoreDistrictResource')
      peer.requests[#peer.requests + 1] = {sender, parameters}
      return true
    end },
    ContextPtr = { SetShutdown = function(_, handler) peer.shutdown = handler end },
  }
  setmetatable(uiEnv, { __index = _G })
  assert(load(observerSource, 'observer', 't', uiEnv))()
  peer.events = uiEnv.Events
  return peer
end

local function place(peer, placementFirst)
  local function placed() peer.events.DistrictAddedToMap.emit(peer.plot.owner, peer.plot.district, 9, 2, 3) end
  local function removed() peer.events.ResourceRemovedFromMap.emit(2, 3, 0) end
  if placementFirst then placed(); removed() else removed(); placed() end
  peer.events.GameCoreEventPublishComplete.emit()
end

local host, guest = makePeer(0), makePeer(1)
place(guest, false)
assert(#guest.requests == 0, 'loading old map events must not request changes')
host.events.LoadScreenClose.emit()
guest.events.LoadScreenClose.emit()
place(host, true)
place(guest, false)
assert(#host.requests == 0 and #guest.requests == 1, 'only the guest owns this district')
assert(host.writes == 0 and guest.writes == 0, 'UI must not write map state')
local sender, request = table.unpack(guest.requests[1])
host.restoreEvent.emit(0, request)
assert(host.writes == 0, 'reports for another human are rejected')
for _, peer in ipairs({host, guest}) do
  peer.restoreEvent.emit(sender, request)
  peer.restoreEvent.emit(sender, request)
  assert(peer.plot.resource == 0 and peer.writes == 1, 'same operation on both peers, one write each')
  peer.plot.resource = -1
  peer.restoreEvent.emit(sender, request)
  assert(peer.plot.resource == -1 and peer.writes == 1, 'persisted replay guard prevents a second restore')
end

guest.events.ResourceRemovedFromMap.emit(2, 3, 0)
guest.events.GameCoreEventPublishComplete.emit()
guest.events.DistrictAddedToMap.emit(1, 11, 9, 2, 3)
guest.events.GameCoreEventPublishComplete.emit()
assert(#guest.requests == 1, 'a previous harvest cannot be matched with a later placement')
guest.events.ResourceRemovedFromMap.emit(2, 3, 1)
place(guest, false)
assert(#guest.requests == 1, 'ambiguous removal must not create a deposit')

for _, peer in ipairs({host, guest}) do
  peer.plot.owner, peer.plot.district = 2, 12
  place(peer, true)
end
local aiFirst, aiSecond = host.requests[1], guest.requests[2]
assert(aiFirst and aiSecond, 'either human can observe the AI placement')
for _, peer in ipairs({host, guest}) do
  local _, aiRequest = table.unpack(aiFirst)
  for key, invalid in pairs({ Plot = 1, City = 7, District = 13, Resource = 9999, Turn = 39 }) do
    local original = aiRequest[key]
    aiRequest[key] = invalid
    peer.restoreEvent.emit(aiFirst[1], aiRequest)
    aiRequest[key] = original
  end
  assert(peer.writes == 1, 'stale and invalid operations are ignored')
  peer.plot.resource = 4
  peer.restoreEvent.emit(table.unpack(aiFirst))
  assert(peer.writes == 1 and peer.plot.resource == 4, 'leave another deposit on the tile')
  peer.plot.resource = -1
  peer.restoreEvent.emit(table.unpack(aiFirst))
  peer.restoreEvent.emit(table.unpack(aiSecond))
  assert(peer.plot.resource == 0 and peer.writes == 2, 'duplicate AI reports are idempotent')
  peer.shutdown()
end

print('PASS: observation, network replay, validation, harvest, and AI duplicate reports')

if not GameConfiguration.IsNetworkMultiplayer() then return end
ContextPtr:SetHide(false)

local clock, pollAt, hideAt, confirmUntil = 0, 0, 0, 0
local activeHost, activeLocal, activeTurn
local sent, compared, reports, deadline = 0, 0, 0, 0
local lastCheck, warned, missing = 0, false, false
local changed, nextSample, nextSend = false, 0, 0
local latePlots, reserved = {}, false
local previous, rulesMismatch = nil, false
local lastAttempt = -100
local blocked = UI.IsResyncLoadInProgress and UI.IsResyncLoadInProgress() or false
local ready = false
local sessionSeed = GameConfiguration.GetValue("GAME_SYNC_RANDOM_SEED")
-- Modes are local UI preferences. They never affect gameplay samples or host cadence.
local modes = {"Seamless", "Balanced", "Strict", "Diagnostic"}
local modeIndex, mode = 1, modes[1]
local preference = "MPG_RecoveryMode"
local pending, unresolved, announced = nil, nil, false
local scheduled, endedTurn
local language = Locale and Locale.GetCurrentLanguage and Locale.GetCurrentLanguage()
local russian = language and language.Type == "ru_RU"
local function tr(ru, en) return russian and ru or en end

local function rememberRecovery()
  ExposedMembers.MPG_Recovery = {seed = sessionSeed, player = activeLocal, host = activeHost,
    turn = lastAttempt, blocked = blocked, unresolved = unresolved}
end

local function notice(ru, en)
  local text = "Sync Guard · " .. tr(ru, en)
  Controls.Message:SetText(text)
  Controls.Notice:SetHide(false)
  hideAt = clock + 7
  print("MPG " .. text)
end

local function resyncing(id)
  return (UI.IsResyncLoadInProgress and UI.IsResyncLoadInProgress())
    or (Network.IsPlayerResyncing and Network.IsPlayerResyncing(id))
end

-- Read the engine's current host at operation execution time. The reporter
-- ID received by GameCore is authoritative; no ID in a payload is trusted.
local epoch = 0
local function access()
  if not ready then return end
  local host, localID = Network.GetGameHostPlayerID(), Game.GetLocalPlayer()
  if host < 0 or localID < 0 or not Players[host] or not Players[host]:IsAlive()
      or not Players[localID] or not Players[localID]:IsAlive()
      or resyncing(localID) or resyncing(host) then return end
  if host == localID then
    if Network.IsGameHost() then return host, false, epoch end
    return
  end
  if Network.IsGameHost() or not Network.IsPlayerConnected(host) then return end
  if activeHost and (host ~= activeHost or localID ~= activeLocal) then return host, false, epoch end
  return host, mode ~= "Diagnostic" and not rulesMismatch and not blocked, epoch
end
ExposedMembers.MPG_Access = access

local function resetEvidence()
  epoch = epoch + 1
  latePlots, reserved = {}, false
  previous, pending, scheduled, announced, confirmUntil = nil, nil, nil, false, 0
end

local function switchMode()
  modeIndex = modeIndex % #modes + 1
  mode = modes[modeIndex]
  resetEvidence()
  if UserConfiguration and UserConfiguration.SetValue then
    pcall(UserConfiguration.SetValue, preference, modeIndex)
  end
  local info = {
    Seamless = tr("только снимок при передаче хода", "snapshot only at turn end"),
    Balanced = tr("снимок, затем полная синхронизация при необходимости", "snapshot, then full resync if needed"),
    Strict = tr("полная синхронизация после двух проверок", "full resync after two checks"),
    Diagnostic = tr("только журнал, запросы отключены", "log only, requests disabled")
  }
  local text = mode .. " · " .. info[mode]
  notice(text, text)
end

local function requestRecovery(kind, fields)
  local manual = kind == "manual"
  local host, guest = Network.GetGameHostPlayerID(), Game.GetLocalPlayer()
  if mode == "Diagnostic" or rulesMismatch or guest < 0 or host < 0 or guest == host
      or host ~= activeHost or guest ~= activeLocal or Network.IsGameHost() then return end
  if not Network.IsPlayerConnected(host) or resyncing(guest) then
    if manual then notice("Дождитесь подключения к хосту и завершения загрузки.", "Wait for the connection and loading to finish.") end
    return
  end
  local turn = Game.GetCurrentGameTurn()
  if turn == lastAttempt then return end
  if not manual and kind ~= "escalate" and (blocked or turn - lastAttempt < 5) then return end

  -- A snapshot may itself load a screen. Never silently substitute ForceResync
  -- for a missing or rejected snapshot, even when the API returns nil.
  local methods = {"ForceResync", "RequestSnapshot"}
  if kind == "snapshot" then methods = {"RequestSnapshot"}
  elseif kind == "escalate" then methods = {"ForceResync"} end
  pending, scheduled, confirmUntil = nil, nil, 0
  if kind == "snapshot" then pending = {turn = turn, fields = fields} end
  local attempted = false
  for _, name in ipairs(methods) do
    if Network[name] then
      attempted = true
      lastAttempt, blocked, unresolved = turn, true, fields
      rememberRecovery()
      print(string.format("MPG recovery turn=%d mode=%s kind=%s method=%s phase=%s",
        turn, mode, kind, name, manual and "manual" or "turn-end"))
      local ok, accepted = pcall(Network[name])
      if ok and accepted ~= false then
        if kind ~= "snapshot" or mode ~= "Seamless" then
          announced = true
          notice("Запрос отправлен. Результат проверим на следующем замере.",
            "Request sent. The next check will compare the results.")
        end
        return
      end
      print("MPG rejected " .. name .. " " .. tostring(accepted))
    end
  end

  if not attempted then
    print("MPG unavailable mode=" .. mode .. " kind=" .. kind)
    -- Avoid retrying every poll. Leave the manual hotkey available.
    if not manual then
      blocked, unresolved = true, fields
      rememberRecovery()
    end
  end
  announced = true
  if kind == "snapshot" and mode == "Balanced" then
    notice("Снимок недоступен. При повторе на следующем ходу возможна загрузка.",
      "Snapshot unavailable. Another mismatch next turn may trigger a reload.")
  elseif kind == "snapshot" and Network.ForceResync then
    notice("Снимок недоступен. Можно запросить синхронизацию вручную.",
      "Snapshot unavailable. You can request a resync manually.")
  else
    notice("Запрос недоступен или отклонён. Проверьте Lua.log.", "Request unavailable or rejected. Check Lua.log.")
  end
end

local labels = {
  Land = "карта", Deposits = "месторождения", Districts = "районы", Cities = "города",
  Units = "юниты", Stocks = "запасы", Balances = "золото и вера", Research = "исследования",
  Structures = "здания", Actions = "действия юнитов", Beliefs = "религия",
  Diplomacy = "дипломатия", Governors = "губернаторы", Policies = "политики",
  Trade = "торговля", GreatPeople = "великие люди", Progress = "прогресс исследований",
  Climate = "климат", AISequence = "производство ИИ и генератор случайных чисел"
}

-- Only the local turn-end callback issues automatic requests. Never pause
-- turn processing, send new measurements here or wait on a network reply.
local function schedule(kind, fields, turn)
  if turn == endedTurn or turn == lastAttempt then return end
  if kind ~= "escalate" and (blocked or turn - lastAttempt < 5) then return end
  scheduled = {kind = kind, fields = fields, turn = turn, host = activeHost}
  print(string.format("MPG queued turn=%d kind=%s mode=%s", turn, kind, mode))
end

local function compare(checkpoint)
  local differences, turn = checkpoint.differences, checkpoint.turn
  -- A historical build order alone can differ after a late join. Only
  -- consider it for snapshot recovery with simultaneous live RNG drift.
  local ai,seed = false,false
  for _,name in ipairs(checkpoint.signals or {}) do
    if name == "AIStart" then ai=true elseif name == "RandomSeed" then seed=true end
  end
  if ai and seed then
    differences = {}
    for _,field in ipairs(checkpoint.differences) do differences[#differences+1]=field end
    differences[#differences+1] = "AISequence"
  end
  local current = {}
  for _, name in ipairs(differences) do current[name] = true end
  if current.Rules or current.TiePatch then
    if not rulesMismatch then
      if current.TiePatch then
        notice("Различаются Real Strategy или патч ИИ. Сверьте сборки.", "Real Strategy or its patch differs. Check mod versions.")
      else
        notice("У вас и хоста разные правила. Проверьте версии модов.", "Rules differ from the host. Check your mods and DLC.")
      end
    end
    rulesMismatch = true
    resetEvidence()
    return
  end
  if rulesMismatch or mode == "Diagnostic" then return end
  if #differences == 0 then
    local expected = unresolved or (previous and previous.fields)
    previous, pending, scheduled = nil, nil, nil
    for _, name in ipairs(checkpoint.omitted or {}) do
      if expected and expected[name] then return end
    end
    if announced then notice("Проверенные данные совпали с хостом.", "Checked data matches the host.") end
    announced, blocked, unresolved = false, false, nil
    rememberRecovery()
    return
  end

  -- Count only uninterrupted mismatches of the SAME category. Additional
  -- checks on one turn can clear evidence but never advance the turn count.
  local repeated = {}
  local gap = previous and (turn - previous.turn)
  if gap == 0 or gap == 1 then
    for _, name in ipairs(differences) do
      if previous.fields[name] then repeated[name] = true end
    end
  end
  previous = {turn = turn, fields = current}

  -- A second sample may clear or narrow an already queued request.
  if scheduled then
    for name in pairs(scheduled.fields) do
      if not current[name] then scheduled.fields[name] = nil end
    end
    if next(scheduled.fields) then return end
    scheduled = nil
  end
  if pending then
    local persistent = {}
    for name in pairs(pending.fields) do
      if repeated[name] then persistent[name] = true end
    end
    local age = turn - pending.turn
    if not next(persistent) or age > 1 then
      pending = nil
    elseif age == 0 then
      pending.fields = persistent
      return
    else
      pending = nil
      if mode == "Balanced" then
        schedule("escalate", persistent, turn)
      elseif not announced then
        announced = true
        local key = next(persistent)
        notice("Расхождение сохраняется (" .. (labels[key] or key) .. "). Доступен ручной запрос.",
          "Mismatch persists (" .. key .. "). Manual resync is available.")
      end
      return
    end
  end

  if not next(repeated) then return end
  if mode == "Strict" then
    schedule("strict", repeated, turn)
  elseif gap == 1 then
    schedule("snapshot", repeated, turn)
  end
end

local function sendOperation(name, sequence, hashes)
  local params = {OnStart = name, Protocol = 5, Turn = activeTurn, Seq = sequence}
  if hashes then
    for key, value in pairs(hashes) do params[key] = value end
  end
  nextSend = clock + 0.25
  local ok, accepted = pcall(UI.RequestPlayerOperation, activeLocal, PlayerOperations.EXECUTE_SCRIPT, params)
  if not ok or accepted == false then
    print("MPG operation rejected " .. name .. " " .. tostring(accepted))
    nextSend = clock + 5
    return false
  end
  return true
end

local function hostUpdate(checkpoint)
  if clock < nextSend or not Players[activeLocal]:IsTurnActive() then return end
  if checkpoint and checkpoint.turn == activeTurn and checkpoint.seq >= sent then
    sent = checkpoint.seq
    if not checkpoint.differences then
      if reports < 2 and (reports == 0 or clock >= deadline) then
        reports, deadline = reports + 1, clock + 8
        sendOperation("MPG_Report", sent, checkpoint.hashes)
      end
      return
    end
    if not changed then return end
  elseif sent > 0 then
    -- Never replay a sample id at a different simulation step. A lost
    -- first sample can use the second slot, with a fresh sequence number.
    if clock < deadline or sent >= 2 then return end
    print("MPG sample timeout, using second checkpoint")
  end
  if sent >= 3 or (sent == 2 and not reserved) or clock < nextSample then return end
  if sendOperation("MPG_Sample", sent + 1) then
    latePlots, reserved = {}, false
    sent, changed, nextSample = sent + 1, false, clock + 5
    reports, deadline = 0, clock + 8
  end
end

local function poll()
  local localID, host = Game.GetLocalPlayer(), Network.GetGameHostPlayerID()
  local turn = Game.GetCurrentGameTurn()
  if localID < 0 or host < 0 or not Players[localID] or not Players[localID]:IsAlive() then return end
  if activeHost ~= host or activeLocal ~= localID then
    local loading = (activeLocal == nil and blocked) or resyncing(localID) or false
    if activeHost ~= nil then resetEvidence() end
    activeHost, activeLocal = host, localID
    rulesMismatch, activeTurn, endedTurn = false, nil, nil
    lastAttempt, blocked, unresolved = -100, loading, nil
    lastCheck, warned, missing = turn, false, false
    local prior = ExposedMembers.MPG_Recovery
    if prior and sessionSeed ~= nil and prior.seed == sessionSeed and prior.player == localID
        and prior.host == host and prior.turn <= turn then
      lastAttempt, blocked, unresolved = prior.turn, blocked or prior.blocked, prior.unresolved
    end
  end
  if turn ~= activeTurn then
    latePlots, reserved = {}, false
    scheduled = nil
    activeTurn, sent, compared, reports, deadline = turn, 0, 0, 0, 0
    changed, nextSample, nextSend = false, clock + 0.5, 0
  end
  local mailbox = ExposedMembers.MPG_Checkpoints
  if not mailbox then
    if not missing then notice("Игровой скрипт не загружен. Проверьте Lua.log.", "Gameplay script missing. Check Lua.log.") end
    missing = true
    return
  end
  local conflict = ExposedMembers.MPG_VersionConflict
  if ExposedMembers.MPG_Protocol ~= 5 or (conflict and conflict.host==host and conflict.turn==turn) then
    if not rulesMismatch then
      notice("Разные версии Sync Guard. Установите 0.6 у всех игроков.",
        "Sync Guard version mismatch. Install 0.6 on every PC.")
      resetEvidence()
    end
    rulesMismatch = true
    return
  end
  local checkpoint = mailbox[host]
  if resyncing(localID) or (localID ~= host and not Network.IsPlayerConnected(host)) then
    resetEvidence()
    lastCheck = turn
    if checkpoint and checkpoint.turn == turn then compared = math.max(compared, checkpoint.seq) end
    return
  end
  if checkpoint and checkpoint.turn == turn and checkpoint.differences then
    lastCheck, warned = turn, false
  elseif not warned and turn - lastCheck >= 3 then
    resetEvidence()
    warned = true
    notice("Нет проверок от хоста. Сверьте версии мода и Lua.log.", "No checks from the host. Check versions and Lua.log.")
  end
  if host == localID and Network.IsGameHost() then
    hostUpdate(checkpoint)
  elseif checkpoint and checkpoint.turn == turn and checkpoint.seq > compared and checkpoint.differences then
    compared = checkpoint.seq
    compare(checkpoint)
  end
end

local function flushTurnEnd()
  if not ready or mode == "Diagnostic" or rulesMismatch or not activeTurn or endedTurn == activeTurn then return end
  local host, guest = Network.GetGameHostPlayerID(), Game.GetLocalPlayer()
  if host ~= activeHost or guest ~= activeLocal or host == guest or Network.IsGameHost()
      or activeTurn ~= Game.GetCurrentGameTurn() or not Players[guest] or not Players[guest]:IsAlive()
      or resyncing(guest) or not Network.IsPlayerConnected(host) then
    resetEvidence()
    return
  end
  local mailbox = ExposedMembers.MPG_Checkpoints
  local last = mailbox and mailbox[host]
  if not last or last.turn ~= activeTurn or not last.differences then
    -- An incomplete newer sample invalidates a stale queued request.
    scheduled, endedTurn = nil, activeTurn
    return
  end
  if last.seq > compared then
    compared = last.seq
    compare(last)
  end
  local job = scheduled
  scheduled, endedTurn = nil, activeTurn
  if job and job.host == host and job.turn == activeTurn and last.seq == compared then
    requestRecovery(job.kind, job.fields)
  end
end

local function onTurnEnd()
  local ok, err = pcall(flushTurnEnd)
  if not ok then
    scheduled = nil
    print("MPG turn-end error " .. tostring(err))
  end
end

local function onAction(id)
  if not ready or not id or id < 0 then return end
  if id == Input.GetActionId("MPG_Mode") then
    switchMode()
    return
  end
  local hotkey = Input.GetActionId("MPG_Resync")
  if id ~= hotkey then return end
  if Network.IsGameHost() then
    notice("Повторную синхронизацию запрашивает гость.", "Only a guest can request a resync.")
  elseif mode == "Diagnostic" then
    notice("В режиме Diagnostic запросы отключены.", "Resync requests are disabled in Diagnostic mode.")
  elseif rulesMismatch then
    notice("Сначала сверьте правила и версии модов с хостом.", "Compare rules and mod versions with the host first.")
  elseif lastAttempt == Game.GetCurrentGameTurn() then
    notice("В этом ходу запрос уже отправлен.", "A request was already made this turn.")
  elseif clock >= confirmUntil then
    confirmUntil = clock + 5
    notice("Нажмите ещё раз в течение 5 секунд. Возможна перезагрузка.", "Press again within 5 seconds. This may reload the game.")
  else
    confirmUntil = 0
    requestRecovery("manual")
  end
end

local function loaded()
  if ready then return end
  if UserConfiguration and UserConfiguration.GetValue then
    local ok, index = pcall(UserConfiguration.GetValue, preference)
    if ok and modes[tonumber(index)] then
      modeIndex = tonumber(index)
      mode = modes[modeIndex]
    end
  end
  ready = true
  print("MPG ready protocol=5 version=0.6 mode=" .. mode)
end

local function markChanged()
  if sent == 1 then changed = true end
end

-- UI coordinates only determine timing. They never enter a command or a repair.
local function markMapChange()
  if sent == 1 and activeHost == activeLocal then
    changed = true
    nextSample = math.min(nextSample, clock + 0.5)
  end
end

local function latePair(x,y,event)
  if sent~=2 or activeLocal~=activeHost or reserved or activeTurn~=Game.GetCurrentGameTurn()
      or type(x)~="number" or type(y)~="number" or x<0 or y<0 then return end
  local key = tostring(x).."/"..tostring(y)
  if latePlots[key] and latePlots[key]~=event then
    changed,reserved,nextSample = true,true,clock+0.5
  end
  latePlots[key] = event
end
local function onDistrict(_,_,_,x,y)
  markMapChange()
  latePair(x,y,"district")
end
local function onRemoval(x,y)
  markMapChange()
  latePair(x,y,"resource")
end
local urgent = {DistrictAddedToMap=onDistrict, ResourceRemovedFromMap=onRemoval,
  FeatureRemovedFromMap=markMapChange, FeatureAddedToMap=markMapChange}
local tracked = {"DistrictAddedToMap", "DistrictRemovedFromMap", "ResourceAddedToMap",
  "FeatureRemovedFromMap", "FeatureAddedToMap",
  "ResourceRemovedFromMap", "ImprovementAddedToMap", "ImprovementRemovedFromMap",
  "CityProjectCompleted", "CityProductionChanged", "CityAddedToMap", "CityRemovedFromMap",
  "BuildingConstructed", "BuildingPillageStateChanged", "ImprovementChanged", "CityReligionChanged",
  "ReligionFounded", "CivicCompleted", "ResearchCompleted", "DiplomacyDealEnacted",
  "DiplomacyDeclareWar", "DiplomacyMakePeace", "GovernmentChanged", "GovernmentPolicyChanged",
  "TradeRouteAddedToMap", "TradeRoutePlundered", "UnitPromoted"}
for _, name in ipairs(tracked) do
  if Events[name] then Events[name].Add(urgent[name] or markChanged) end
end
Events.LoadScreenClose.Add(loaded)
Events.LocalPlayerTurnEnd.Add(onTurnEnd)
Events.InputActionTriggered.Add(onAction)
ContextPtr:SetUpdate(function(delta)
  clock = clock + delta
  if hideAt > 0 and clock >= hideAt then
    Controls.Notice:SetHide(true)
    hideAt = 0
  end
  if not ready or clock < pollAt then return end
  pollAt = clock + 0.25
  local ok, err = pcall(poll)
  if not ok then
    print("MPG poll failed " .. tostring(err))
    pollAt = clock + 10
  end
end)
ContextPtr:SetShutdown(function()
  ready = false
  if ExposedMembers.MPG_Access == access then ExposedMembers.MPG_Access = nil end
  Events.LoadScreenClose.Remove(loaded)
  Events.LocalPlayerTurnEnd.Remove(onTurnEnd)
  Events.InputActionTriggered.Remove(onAction)
  for _, name in ipairs(tracked) do
    if Events[name] then Events[name].Remove(urgent[name] or markChanged) end
  end
end)

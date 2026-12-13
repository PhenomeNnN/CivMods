-- All machines resolve the same IDs from the active ruleset, in a stable order.
local rewards, hasTribes = {}, false
for row in GameInfo.AWIP_Rewards() do
    if row.ModifierId == "AWIP_UNIT_PR_TRIBESPERSON" then hasTribes = true end
    local list = rewards[row.BeliefType] or {}
    list[#list + 1] = row.ModifierId
    rewards[row.BeliefType] = list
end
for _, list in pairs(rewards) do table.sort(list) end
print("[AWIP 1.1] Gameplay ready, prehistoric civilians", hasTribes)

-- These two Prehistoric Era beliefs pay through Lua events instead of
-- database yields. Only count extra picks. PR handles the official pick.
local thunder = "AWIP_Count_BELIEF_PR_THUNDER"
local psychopomp = "AWIP_Count_BELIEF_PR_PSYCHOPOMP"
local seen, paid = "AWIP_ThunderSeen", "AWIP_PsychopompPaid"
local function strength(row)
    if not row or (row.FormationClass ~= "FORMATION_CLASS_LAND_COMBAT"
        and row.FormationClass ~= "FORMATION_CLASS_NAVAL_COMBAT") then return 0 end
    return math.max(row.Combat or 0, row.RangedCombat or 0)
end

local function scanNewUnits(player, copies)
    local faith = 0
    for _, unit in player:GetUnits():Members() do
        if not unit:GetProperty(seen) then
            unit:SetProperty(seen, 1)
            local row = GameInfo.Units[unit:GetType()]
            if strength(row) > 0 then
                local unlock = (row.PrereqTech and GameInfo.Technologies[row.PrereqTech])
                    or (row.PrereqCivic and GameInfo.Civics[row.PrereqCivic])
                local era = unlock and unlock.EraType or "ERA_ANCIENT"
                if era == "ERA_PREHISTORIC" or era == "ERA_ANCIENT" or era == "ERA_CLASSICAL" then
                    faith = faith + copies * math.floor(strength(row) / 2)
                end
            end
        end
    end
    if faith > 0 then player:GetReligion():ChangeFaithBalance(faith) end
end

if rewards.BELIEF_PR_THUNDER then
    GameEvents.PlayerTurnStarted.Add(function(id)
        local p = Players[id]
        if p and p:IsAlive() and p:IsHuman() then
            local copies = p:GetProperty(thunder)
            if copies then scanNewUnits(p, copies) end
        end
    end)
end

if rewards.BELIEF_PR_PSYCHOPOMP then
    local function onLoss(id, unitID)
        local p = Players[id]
        if not p or not p:IsHuman() or not p:IsAlive() or not p:GetProperty(psychopomp) then return end
        if not unitID or unitID < 0 then return end
        local unit = UnitManager.GetUnit(id, unitID)
        if not unit or unit:GetProperty(paid) or not (unit:IsDead() or unit:IsDelayedDeath()) then return end
        local faith = strength(GameInfo.Units[unit:GetType()]) * p:GetProperty(psychopomp)
        if faith > 0 then
            unit:SetProperty(paid, 1)
            p:GetReligion():ChangeFaithBalance(faith)
        end
    end
    GameEvents.OnCombatOccurred.Add(function(a, au, b, bu)
        onLoss(a, au)
        onLoss(b, bu)
    end)
end

local function takeBonus(playerID, args)
    local player = Players[playerID]
    if not player or not player:IsAlive() or not player:IsHuman() then return end
    if type(args) ~= "table" or args.Turn ~= Game.GetCurrentGameTurn()
        or type(args.Pick) ~= "number" or args.Pick < 0 or args.Pick % 1 ~= 0 then return end
    local belief = GameInfo.Beliefs[args.Pick]
    if not belief or belief.Index ~= args.Pick or belief.BeliefClassType ~= "BELIEF_CLASS_PANTHEON" then return end
    local list = rewards[belief.BeliefType]
    local religion = player:GetReligion()
    if not list or not religion or religion:GetPantheon() >= 0 or not religion:CanCreatePantheon() then return end

    local world = Game.GetReligion()
    if world.IsInSomePantheon and world:IsInSomePantheon(args.Pick) then return end
    if world.IsInSomeReligion and world:IsInSomeReligion(args.Pick) then return end
    local key = "AWIP_Count_" .. belief.BeliefType
    if key == thunder then scanNewUnits(player, player:GetProperty(thunder) or 0) end
    local civilian
    if hasTribes and belief.BeliefType == "BELIEF_FERTILITY_RITES" then
        local prereq = GameInfo.Units.UNIT_BUILDER.PrereqTech
        local tech = prereq and GameInfo.Technologies[prereq]
        civilian = tech and not player:GetTechs():HasTech(tech.Index)
            and "AWIP_UNIT_PR_TRIBESPERSON" or "AWIP_UNIT_BUILDER"
    end
    for _, modifier in ipairs(list) do
        local choice = modifier == "AWIP_UNIT_BUILDER" or modifier == "AWIP_UNIT_PR_TRIBESPERSON"
        if (not choice or not civilian or modifier == civilian)
            and modifier ~= "AWIP_PR_THUNDER_DATA_ANCHOR" and modifier ~= "AWIP_PR_PSYCHOPOMP_DATA_ANCHOR" then
            player:AttachModifierByID(modifier)
        end
    end
    local count = (player:GetProperty(key) or 0) + 1
    player:SetProperty(key, count)
    print("Infinite Pantheons", playerID, belief.BeliefType, count)
end

GameEvents.AWIP_TakeBonus.Add(takeBonus)

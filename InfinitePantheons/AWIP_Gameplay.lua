-- All machines resolve the same IDs from the active ruleset, in a stable order.
local rewards = {}
for row in GameInfo.AWIP_Rewards() do
    local list = rewards[row.BeliefType] or {}
    list[#list + 1] = row.ModifierId
    rewards[row.BeliefType] = list
end
for _, list in pairs(rewards) do table.sort(list) end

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
    for _, modifier in ipairs(list) do player:AttachModifierByID(modifier) end
    local key = "AWIP_Count_" .. belief.BeliefType
    local count = (player:GetProperty(key) or 0) + 1
    player:SetProperty(key, count)
    print("Infinite Pantheons", playerID, belief.BeliefType, count)
end

GameEvents.AWIP_TakeBonus.Add(takeBonus)

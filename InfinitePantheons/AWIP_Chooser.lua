-- Use the installed chooser, including its stock labels, tooltips and controls.
include("PantheonChooser")

local baseSelect, baseClear = SetSelectedBeliefInstance, ClearBeliefSelection
local baseConfirm, baseInput = ConfirmPantheon, OnInputHandler
local baseClose, baseOpen = Close, Open
local selected, owner
local ctrl = false
local supported = {}
for row in GameInfo.AWIP_Rewards() do supported[row.BeliefType] = true end
print("[AWIP 1.1] Pantheon chooser loaded")

function ConfirmPantheon()
    if not ctrl then
        baseConfirm()
        return
    end
    -- A rejected bonus request must never become an irreversible final choice.
    if not selected or not supported[selected.BeliefType] or owner ~= Game.GetLocalPlayer()
        or ContextPtr:IsHidden() or Controls.PantheonChooserSlideAnim:IsReversing() then return end
    local player = Players[owner]
    local religion = player and player:GetReligion()
    if not religion or religion:GetPantheon() >= 0 or not religion:CanCreatePantheon()
        or not CanSelectBelief(selected) then return end
    local accepted = UI.RequestPlayerOperation(owner, PlayerOperations.EXECUTE_SCRIPT, {
        OnStart = "AWIP_TakeBonus", Pick = selected.Index, Turn = Game.GetCurrentGameTurn()
    })
    print("[AWIP 1.1] Ctrl+click", selected.BeliefType, tostring(accepted))
end

function SetSelectedBeliefInstance(instance)
    baseSelect(instance)
    selected = GameInfo.Beliefs[instance.DataField_BeliefIndex]
    owner = Game.GetLocalPlayer()
end

function ClearBeliefSelection()
    selected, owner = nil, nil
    baseClear()
end

function Close()
    selected, owner, ctrl = nil, nil, false
    baseClose()
end

function Open()
    if ContextPtr:IsHidden() then selected, owner, ctrl = nil, nil, false end
    baseOpen()
end

-- Keep Ctrl across selections. Sample the event flag too if Ctrl was held
-- before opening the chooser. All keys, including Esc, still reach Civ VI.
ContextPtr:SetInputHandler(function(input)
    local event = input:GetMessageType()
    if (event == KeyEvents.KeyDown or event == KeyEvents.KeyUp)
        and input:GetKey() == Keys.VK_CONTROL then
        ctrl = event == KeyEvents.KeyDown
    elseif input.IsControlDown then
        ctrl = input:IsControlDown()
    end
    return baseInput(input)
end, true)

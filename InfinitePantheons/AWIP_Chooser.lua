-- Extend the installed chooser without distributing any Firaxis UI files.
include("PantheonChooser")

local baseSelect, baseClear = SetSelectedBeliefInstance, ClearBeliefSelection
local baseConfirm, baseInit = ConfirmPantheon, LateInitialize
local baseClose, baseOpen, baseInput = Close, Open, OnInputHandler
local selected, owner, remaining, lastCount
local swallowEscape = false
local supported = {}
for row in GameInfo.AWIP_Rewards() do supported[row.BeliefType] = true end

local function reset()
    ContextPtr:ClearUpdate()
    selected, owner, remaining, lastCount = nil, nil, nil, nil
end

local function valid()
    if not selected or owner ~= Game.GetLocalPlayer() or ContextPtr:IsHidden()
        or Controls.PantheonChooserSlideAnim:IsReversing() then return false end
    local player = Players[owner]
    local religion = player and player:GetReligion()
    return religion and religion:GetPantheon() < 0 and religion:CanCreatePantheon()
        and CanSelectBelief(selected)
end

local function showCount()
    local player = Players[owner]
    if not player then return end
    local count = player:GetProperty("AWIP_Count_" .. selected.BeliefType) or 0
    if count ~= lastCount then
        Controls.CancelButton:SetText(Locale.Lookup("LOC_AWIP_PICK", count))
        lastCount = count
    end
end

local function takeBonus()
    if not selected or not supported[selected.BeliefType] then return end
    remaining, lastCount = nil, nil
    if not valid() then Close() return end
    showCount()
    UI.RequestPlayerOperation(owner, PlayerOperations.EXECUTE_SCRIPT, {
        OnStart = "AWIP_TakeBonus", Pick = selected.Index, Turn = Game.GetCurrentGameTurn()
    })
end

local refresh = 0
local function update(dt)
    if not selected or owner ~= Game.GetLocalPlayer() or ContextPtr:IsHidden() then reset() return end
    if remaining then
        remaining = remaining - dt
        if remaining <= 0 then
            if valid() then baseConfirm() else Close() end
        end
        return
    end
    refresh = refresh + dt
    if refresh >= 0.1 then
        refresh = 0
        local previous = lastCount
        showCount()
        if previous and lastCount > previous then UI.PlaySound("Confirm_Religion") end
    end
end

function ConfirmPantheon()
    if not selected or not supported[selected.BeliefType] then baseConfirm() return end
    if not remaining and valid() then
        remaining = 0.5
        Controls.CancelButton:SetText(Locale.Lookup("LOC_AWIP_WAIT"))
    end
end

function SetSelectedBeliefInstance(instance)
    reset()
    baseSelect(instance)
    selected = GameInfo.Beliefs[instance.DataField_BeliefIndex]
    owner = Game.GetLocalPlayer()
    if selected and supported[selected.BeliefType] then
        showCount()
        local tip = Locale.Lookup("LOC_AWIP_TIP")
        Controls.ConfirmPantheonButton:SetToolTipString(tip)
        Controls.CancelButton:SetToolTipString(tip)
        ContextPtr:SetUpdate(update)
    else
        Controls.CancelButton:SetText(Locale.ToUpper("LOC_UI_RELIGION_RESELECT_PANTHEON"))
        Controls.ConfirmPantheonButton:SetToolTipString("")
        Controls.CancelButton:SetToolTipString("")
    end
end

function ClearBeliefSelection()
    reset()
    baseClear()
end

function Close()
    reset()
    baseClose()
end

function Open()
    if ContextPtr:IsHidden() then reset() swallowEscape = false end
    baseOpen()
end

function LateInitialize()
    baseInit()
    Controls.ConfirmPantheonButton:RegisterCallback(Mouse.eRClick, takeBonus)
    Controls.CancelButton:RegisterCallback(Mouse.eLClick, function()
        if selected and supported[selected.BeliefType] then takeBonus() else ClearBeliefSelection() end
    end)
end

-- The base script registers input at include time, before LateInitialize.
ContextPtr:SetInputHandler(function(input)
    if input:GetKey() == Keys.VK_ESCAPE then
        local message = input:GetMessageType()
        if message == KeyEvents.KeyDown and remaining then
            swallowEscape = true
            takeBonus()
            return true
        elseif message == KeyEvents.KeyUp then
            if swallowEscape then swallowEscape = false return true end
            if remaining then takeBonus() return true end
        end
    end
    return baseInput(input)
end, true)

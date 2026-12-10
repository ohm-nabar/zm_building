-- Perk Challenges preview for the journal overview's second third.
-- Shows up to 4 challenges for perks the player owns, sorted by percent completion
-- (highest first). Completed challenges and challenges for unowned perks are omitted.
-- During a Shadow Breach the list is replaced by a message that challenges are inactive.
-- All state comes from ChallengeControl (see addStateListener / getChallengeState).
CoD.ChallengePreview = InheritFrom(LUI.UIElement)

local MAX_ROWS = 4
local ROW_DIVIDER_INSET = 10

-- Shrinks a single-line text element until it fits MaxWidth (LUI text doesn't wrap)
local function FitText(Text, Top, MaxHeight, MinHeight, MaxWidth)
    for Size = MaxHeight, MinHeight, -1 do
        local Offset = (MaxHeight - Size) / 2
        Text:setTopBottom(true, false, Top + Offset, Top + Offset + Size)
        if Text:getTextWidth() <= MaxWidth then
            return
        end
    end
end

function CoD.ChallengePreview.new(HudRef, InstanceRef, ChallengeControl, Width, Height)
    local ChallengePreview = LUI.UIElement.new()
    ChallengePreview:setClass(CoD.ChallengePreview)
    ChallengePreview:setLeftRight(true, true)
    ChallengePreview:setTopBottom(true, true)
    ChallengePreview.id = "ChallengePreview"
    ChallengePreview.soundSet = "default"

    local RowHeight = Height / MAX_ROWS
    local DescLeft = 72
    local DescMaxWidth = Width - DescLeft - 10

    -- Dividers between row positions (only shown between visible rows)
    local Dividers = {}
    for k = 1, MAX_ROWS - 1 do
        local Divider = LUI.UIImage.new()
        Divider:setLeftRight(true, true, ROW_DIVIDER_INSET, -ROW_DIVIDER_INSET)
        Divider:setTopBottom(true, false, RowHeight * k, RowHeight * k + 1)
        Divider:setRGB(0.32, 0.32, 0.30)
        ChallengePreview:addElement(Divider)
        Dividers[k] = Divider
    end

    -- Row slots, filled top to bottom with the sorted challenges
    local Slots = {}
    for k = 1, MAX_ROWS do
        local Row = LUI.UIElement.new()
        Row:setLeftRight(true, true)
        Row:setTopBottom(true, false, RowHeight * (k - 1), RowHeight * k)

        local Icon = LUI.UIImage.new()
        Icon:setLeftRight(true, false, 12, 62)
        Icon:setTopBottom(true, false, 23, 73)
        Row:addElement(Icon)

        local Desc = LUI.UIText.new()
        Desc:setLeftRight(true, false, DescLeft, Width - 10)
        Desc:setTopBottom(true, false, 25, 43)
        Desc:setRGB(1, 1, 1)
        Row:addElement(Desc)

        local ProgressBarBackground = LUI.UIImage.new()
        ProgressBarBackground:setLeftRight(true, true, DescLeft, -54)
        ProgressBarBackground:setTopBottom(true, false, 53, 58)
        ProgressBarBackground:setRGB(0.75, 0.75, 0.75)
        Row:addElement(ProgressBarBackground)

        local ProgressBar = LUI.UIImage.new()
        ProgressBar:setLeftRight(true, true, DescLeft, -54)
        ProgressBar:setTopBottom(true, false, 53, 58)
        ProgressBar:setImage(RegisterImage("uie_t7_my_fancy_image"))
        ProgressBar:setMaterial(RegisterMaterial("uie_wipe_normal"))
        ProgressBar:setRGB(0.97, 0.79, 0.09)
        ProgressBar:setShaderVector(0, 0, 0, 0, 0)
        ProgressBar:setShaderVector(1, 0, 0, 0, 0)
        ProgressBar:setShaderVector(2, 1, 0, 0, 0)
        ProgressBar:setShaderVector(3, 0, 0, 0, 0)
        Row:addElement(ProgressBar)

        local Count = LUI.UIText.new()
        Count:setAlignment(Enum.LUIAlignment.LUI_ALIGNMENT_CENTER)
        Count:setLeftRight(false, true, -52, -8)
        Count:setTopBottom(true, false, 45.5, 64.5)
        Count:setRGB(1, 1, 1)
        Row:addElement(Count)

        Row:hide()
        ChallengePreview:addElement(Row)
        Slots[k] = { Row = Row, Icon = Icon, Desc = Desc, ProgressBar = ProgressBar, Count = Count, PerkID = nil }
    end

    -- Centered message line: main lines are 20 high at 0.9 alpha, hint lines 16 high at 0.7 alpha
    local function CreateMessage(StringRef, Top, IsHint)
        local MaxHeight, MinHeight, Alpha = 20, 12, 0.9
        if IsHint then
            MaxHeight, MinHeight, Alpha = 16, 10, 0.7
        end
        local Text = LUI.UIText.new()
        Text:setAlignment(Enum.LUIAlignment.LUI_ALIGNMENT_CENTER)
        Text:setLeftRight(true, true, 10, -10)
        Text:setText(Engine.Localize(StringRef))
        Text:setRGB(1, 1, 1)
        Text:setAlpha(Alpha)
        Text:hide()
        ChallengePreview:addElement(Text)
        Text.MaxHeight = MaxHeight
        Text.MinHeight = MinHeight
        FitText(Text, Top, MaxHeight, MinHeight, Width - 20)
        return Text
    end

    -- Shown when no challenges are active
    local EmptyText = CreateMessage("ZM_ABBEY_JOURNAL_CHALLENGE_NONE_ACTIVE", Height / 2 - 24, false)
    local EmptyHintText = CreateMessage("ZM_ABBEY_JOURNAL_CHALLENGE_NONE_ACTIVE_HINT", Height / 2 + 2, true)

    -- Shown instead of the list while a Shadow Breach is active
    local ShadowText = CreateMessage("ZM_ABBEY_JOURNAL_CHALLENGE_SHADOW", Height / 2 - 24, false)
    local ShadowHintText = CreateMessage("ZM_ABBEY_JOURNAL_CHALLENGE_SHADOW_HINT", Height / 2 + 2, true)

    -- Shown under the bottom row when 1-3 challenges are listed
    local BUY_MORE_OFFSET = 10
    local BuyMoreText = CreateMessage("ZM_ABBEY_JOURNAL_CHALLENGE_BUY_MORE", BUY_MORE_OFFSET, true)
    local BuyMoreRows = nil -- row count BuyMoreText is currently positioned under

    local ShadowActive = false

    local function Refresh()
        -- Collect owned, incomplete challenges
        local Entries = {}
        for PerkID = 1, CoD.ChallengeControl.PerkCount do
            local State = ChallengeControl:getChallengeState(PerkID)
            if State.Status == CoD.ChallengeControl.STATUS_ACTIVE or State.Status == CoD.ChallengeControl.STATUS_AWAITING then
                local Fraction = 0
                if State.Goal > 0 then
                    Fraction = math.min(State.Progress / State.Goal, 1)
                end
                table.insert(Entries, { PerkID = PerkID, State = State, Fraction = Fraction })
            end
        end

        -- Highest completion first; ties keep the usual perk order
        table.sort(Entries, function(a, b)
            if a.Fraction ~= b.Fraction then
                return a.Fraction > b.Fraction
            end
            return a.PerkID < b.PerkID
        end)

        local Shown = math.min(#Entries, MAX_ROWS)
        if ShadowActive then
            Shown = 0
        end
        for k = 1, MAX_ROWS do
            local Slot = Slots[k]
            local Entry = Entries[k]
            if k <= Shown then
                if Slot.PerkID ~= Entry.PerkID then
                    Slot.PerkID = Entry.PerkID
                    Slot.Icon:setImage(RegisterImage(CoD.ChallengeControl.PerkIcons[Entry.PerkID]))
                    Slot.Desc:setText(Engine.Localize(CoD.ChallengeControl.ChallengeStrings[Entry.PerkID]))
                    FitText(Slot.Desc, 25, 18, 9, DescMaxWidth)
                end
                Slot.ProgressBar:setShaderVector(0, Entry.Fraction, 0, 0, 0)
                Slot.Count:setText(Entry.State.Progress .. "/" .. Entry.State.Goal)
                if Entry.State.Status == CoD.ChallengeControl.STATUS_AWAITING then
                    Slot.Row:setAlpha(0.5)
                else
                    Slot.Row:setAlpha(1)
                end
                Slot.Row:show()
            else
                Slot.PerkID = nil
                Slot.Row:hide()
            end
        end

        for k = 1, MAX_ROWS - 1 do
            if k < Shown then
                Dividers[k]:show()
            else
                Dividers[k]:hide()
            end
        end

        EmptyText:hide()
        EmptyHintText:hide()
        ShadowText:hide()
        ShadowHintText:hide()
        BuyMoreText:hide()
        if ShadowActive then
            ShadowText:show()
            ShadowHintText:show()
        elseif Shown == 0 then
            EmptyText:show()
            EmptyHintText:show()
        elseif Shown < MAX_ROWS then
            if BuyMoreRows ~= Shown then
                BuyMoreRows = Shown
                FitText(BuyMoreText, RowHeight * Shown + BUY_MORE_OFFSET, BuyMoreText.MaxHeight, BuyMoreText.MinHeight, Width - 20)
            end
            BuyMoreText:show()
        end
    end

    ChallengeControl:addStateListener(Refresh)

    -- ChallengeControl's model subscriptions already fired before this listener existed
    Refresh()

    local function ShadowTrialUpdate(ModelRef)
        local NotifyData = Engine.GetModelValue(ModelRef)
        if NotifyData then
            ShadowActive = (NotifyData ~= 0)
            Refresh()
        end
    end
    ChallengePreview:subscribeToModel(Engine.GetModel(Engine.GetModelForController(InstanceRef), "shadowTrial"), ShadowTrialUpdate)

    return ChallengePreview
end

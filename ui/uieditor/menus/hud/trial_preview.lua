-- Gargoyle Trials preview for the journal overview's first third.
-- One row per gargoyle, sorted by trial progression (most progressed on top):
--   left:   gargoyle name + icon
--   middle: trial description (truncated with "..."; no Athos round count) above
--           a progress bar for the gum currently being worked towards
--   right:  that gum's icon + name
-- All state comes from TrialControl (see addStateListener / getGargoyleState).
CoD.TrialPreview = InheritFrom(LUI.UIElement)

local ROW_DIVIDER_INSET = 10

-- Middle section (trial description above the progress bar), as insets from the row's edges
local MIDDLE_LEFT = 84
local MIDDLE_RIGHT = 95

-- LUI text doesn't wrap: cut characters off the end and add "..." until it fits MaxWidth
local function SetTruncatedText(Text, String, MaxWidth)
    Text:setText(String)
    if Text:getTextWidth() <= MaxWidth then
        return
    end
    local Length = string.len(String)
    while Length > 0 do
        Length = Length - 1
        -- Don't split a multi-byte UTF-8 character (continuation bytes are 0x80-0xBF)
        while Length > 0 do
            local Byte = string.byte(String, Length + 1)
            if Byte == nil or Byte < 0x80 or Byte > 0xBF then
                break
            end
            Length = Length - 1
        end
        local Cut = string.gsub(string.sub(String, 1, Length), "%s+$", "")
        Text:setText(Cut .. "...")
        if Text:getTextWidth() <= MaxWidth then
            return
        end
    end
end

function CoD.TrialPreview.new(HudRef, InstanceRef, TrialControl, Width, Height)
    local TrialPreview = LUI.UIElement.new()
    TrialPreview:setClass(CoD.TrialPreview)
    TrialPreview:setLeftRight(true, true)
    TrialPreview:setTopBottom(true, true)
    TrialPreview.id = "TrialPreview"
    TrialPreview.soundSet = "default"

    local GargoyleCount = CoD.TrialControl.GargoyleCount
    local RowHeight = Height / GargoyleCount
    local DescMaxWidth = Width - MIDDLE_LEFT - MIDDLE_RIGHT

    -- Static dividers between row positions
    for k = 1, GargoyleCount - 1 do
        local Divider = LUI.UIImage.new()
        Divider:setLeftRight(true, true, ROW_DIVIDER_INSET, -ROW_DIVIDER_INSET)
        Divider:setTopBottom(true, false, RowHeight * k, RowHeight * k + 1)
        Divider:setRGB(0.32, 0.32, 0.30)
        TrialPreview:addElement(Divider)
    end

    local Rows = {}
    for i = 1, GargoyleCount do
        local Row = LUI.UIElement.new()
        Row:setLeftRight(true, true)
        Row:setTopBottom(true, false, RowHeight * (i - 1), RowHeight * i)

        -- Left: gargoyle name above icon (same arrangement as the full page)
        local Name = LUI.UIText.new()
        Name:setLeftRight(true, false, 12, 112)
        Name:setTopBottom(true, false, 6, 24)
        Name:setText(Engine.Localize(CoD.TrialControl.GargoyleNames[i]))
        Name:setRGB(1, 1, 1)
        Row:addElement(Name)

        local Icon = LUI.UIImage.new()
        Icon:setLeftRight(true, false, 12, 72)
        Icon:setTopBottom(true, false, 27, 79)
        Icon:setImage(RegisterImage(CoD.TrialControl.GargoyleIcons[i]))
        Row:addElement(Icon)

        -- Middle: trial description above the current gum's progress bar (stretches between left and right sections)
        local Desc = LUI.UIText.new()
        Desc:setAlignment(Enum.LUIAlignment.LUI_ALIGNMENT_CENTER)
        Desc:setLeftRight(true, true, MIDDLE_LEFT, -MIDDLE_RIGHT)
        Desc:setTopBottom(true, false, 21, 37)
        Desc:setRGB(1, 1, 1)
        Desc:setTTF("fonts/CaslonAntique-Bold.ttf")
        Row:addElement(Desc)

        local ProgressBarBackground = LUI.UIImage.new()
        ProgressBarBackground:setLeftRight(true, true, 84, -95)
        ProgressBarBackground:setTopBottom(true, false, 40, 45)
        ProgressBarBackground:setRGB(0.75, 0.75, 0.75)
        Row:addElement(ProgressBarBackground)

        local ProgressBar = LUI.UIImage.new()
        ProgressBar:setLeftRight(true, true, 84, -95)
        ProgressBar:setTopBottom(true, false, 40, 45)
        ProgressBar:setImage(RegisterImage("uie_t7_my_fancy_image"))
        ProgressBar:setMaterial(RegisterMaterial("uie_wipe_normal"))
        ProgressBar:setRGB(0.97, 0.79, 0.09)
        ProgressBar:setShaderVector(0, 0, 0, 0, 0)
        ProgressBar:setShaderVector(1, 0, 0, 0, 0)
        ProgressBar:setShaderVector(2, 1, 0, 0, 0)
        ProgressBar:setShaderVector(3, 0, 0, 0, 0)
        Row:addElement(ProgressBar)

        -- Right: current gum icon above its name
        local Gum = LUI.UIImage.new()
        Gum:setLeftRight(false, true, -85, -41)
        Gum:setTopBottom(true, false, 14, 58)
        Row:addElement(Gum)

        local GumName = LUI.UIText.new()
        GumName:setAlignment(Enum.LUIAlignment.LUI_ALIGNMENT_CENTER)
        GumName:setLeftRight(false, true, -126, 0)
        GumName:setTopBottom(true, false, 61, 77)
        GumName:setRGB(1, 1, 1)
        Row:addElement(GumName)

        TrialPreview:addElement(Row)
        Rows[i] = { Row = Row, Desc = Desc, ProgressBar = ProgressBar, Gum = Gum, GumName = GumName, Key = 0 }
    end

    -- Higher key = further along: completed slots + progress into the current one
    local function UpdateRow(GargNum)
        local State = TrialControl:getGargoyleState(GargNum)
        local Entry = Rows[GargNum]
        if State.Desc and State.Desc ~= Entry.DescString then
            Entry.DescString = State.Desc
            SetTruncatedText(Entry.Desc, State.Desc, DescMaxWidth)
        end
        Entry.ProgressBar:setShaderVector(0, State.Progress, 0, 0, 0)
        if State.Image then
            Entry.Gum:setImage(State.Image)
        end
        if State.Text then
            Entry.GumName:setText(State.Text)
        end
        Entry.Key = (State.Index - 1) + State.Progress
    end

    local function SortRows()
        local Order = {}
        for i = 1, GargoyleCount do
            Order[i] = i
        end
        -- Most progressed first; ties follow the full page's display order (D'Artagnan above Porthos)
        local DisplayRow = CoD.TrialControl.DisplayRow
        table.sort(Order, function(a, b)
            if Rows[a].Key ~= Rows[b].Key then
                return Rows[a].Key > Rows[b].Key
            end
            return DisplayRow[a] < DisplayRow[b]
        end)
        for Position, GargNum in ipairs(Order) do
            Rows[GargNum].Row:setTopBottom(true, false, RowHeight * (Position - 1), RowHeight * Position)
        end
    end

    TrialControl:addStateListener(function(GargNum)
        UpdateRow(GargNum)
        SortRows()
    end)

    -- TrialControl's model subscriptions already fired before this listener existed
    for i = 1, GargoyleCount do
        UpdateRow(i)
    end
    SortRows()

    -- Dim the non-Aramis rows while their trials are paused (shadow vision), like the full page
    local function ShadowTrialUpdate(ModelRef)
        local NotifyData = Engine.GetModelValue(ModelRef)
        if NotifyData then
            local Alpha = 1
            if NotifyData ~= 0 then
                Alpha = 0.5
            end
            for i = 2, GargoyleCount do
                Rows[i].Row:setAlpha(Alpha)
            end
        end
    end
    TrialPreview:subscribeToModel(Engine.GetModel(Engine.GetModelForController(InstanceRef), "shadowTrial"), ShadowTrialUpdate)

    return TrialPreview
end

-- Journal overview: shown when the journal is first opened.
-- The page body is split into vertical thirds, one per tab, sitting directly under
-- that tab's header in InventoryControl's tab strip. Each third will hold a preview
-- of the most important items on its subpage (empty for now).
-- A slim white outline marks the highlighted third (tab header + body).
CoD.JournalOverview = InheritFrom(LUI.UIElement)

CoD.JournalOverview.OutlineThickness = 1.5

local function CreateOutline(Thickness)
    local Outline = LUI.UIElement.new()

    local Top = LUI.UIImage.new()
    Top:setLeftRight(true, true, 0, 0)
    Top:setTopBottom(true, false, 0, Thickness)
    Top:setRGB(1, 1, 1)

    local Bottom = LUI.UIImage.new()
    Bottom:setLeftRight(true, true, 0, 0)
    Bottom:setTopBottom(false, true, -Thickness, 0)
    Bottom:setRGB(1, 1, 1)

    local Left = LUI.UIImage.new()
    Left:setLeftRight(true, false, 0, Thickness)
    Left:setTopBottom(true, true, 0, 0)
    Left:setRGB(1, 1, 1)

    local Right = LUI.UIImage.new()
    Right:setLeftRight(false, true, -Thickness, 0)
    Right:setTopBottom(true, true, 0, 0)
    Right:setRGB(1, 1, 1)

    Outline:addElement(Top)
    Outline:addElement(Bottom)
    Outline:addElement(Left)
    Outline:addElement(Right)
    return Outline
end

-- Layout is a table supplied by InventoryControl so the thirds line up with the tab strip:
--   Layout.ThirdLeft(i), Layout.ThirdRight(i) : x bounds of third i (0-based)
--   Layout.HeaderTop                         : top of the tab strip (negative, above the page)
--   Layout.BodyBottom                        : bottom of the preview area
--   Layout.TabCount
function CoD.JournalOverview.new(HudRef, InstanceRef, Layout)
    local JournalOverview = LUI.UIElement.new()
    JournalOverview:setClass(CoD.JournalOverview)
    JournalOverview:setLeftRight(true, true)
    JournalOverview:setTopBottom(true, true)
    JournalOverview.id = "JournalOverview"
    JournalOverview.soundSet = "default"

    -- One (currently empty) preview container per third. Preview content goes in here.
    JournalOverview.Previews = {}
    for i = 0, Layout.TabCount - 1 do
        local Preview = LUI.UIElement.new()
        Preview:setLeftRight(true, false, Layout.ThirdLeft(i), Layout.ThirdRight(i))
        Preview:setTopBottom(true, false, 0, Layout.BodyBottom)
        JournalOverview:addElement(Preview)
        JournalOverview.Previews[i] = Preview
    end

    -- Vertical dividers between the thirds
    for i = 1, Layout.TabCount - 1 do
        local Divider = LUI.UIImage.new()
        local X = Layout.ThirdLeft(i)
        Divider:setLeftRight(true, false, X - 1, X)
        Divider:setTopBottom(true, false, 0, Layout.BodyBottom)
        Divider:setRGB(0.32, 0.32, 0.30)
        JournalOverview:addElement(Divider)
    end

    -- Bottom divider under each third; hidden for the highlighted third (its outline takes its place)
    local BottomDividers = {}
    for i = 0, Layout.TabCount - 1 do
        local BottomDivider = LUI.UIImage.new()
        BottomDivider:setLeftRight(true, false, Layout.ThirdLeft(i), Layout.ThirdRight(i))
        BottomDivider:setTopBottom(true, false, Layout.BodyBottom - 1, Layout.BodyBottom)
        BottomDivider:setRGB(0.32, 0.32, 0.30)
        JournalOverview:addElement(BottomDivider)
        BottomDividers[i] = BottomDivider
    end

    local Outline = CreateOutline(CoD.JournalOverview.OutlineThickness)
    Outline:hide()
    JournalOverview:addElement(Outline)

    function JournalOverview:setHighlight(TabIndex)
        for i = 0, Layout.TabCount - 1 do
            if i == TabIndex then
                BottomDividers[i]:hide()
            else
                BottomDividers[i]:show()
            end
        end

        if TabIndex == nil then
            Outline:hide()
            return
        end
        Outline:setLeftRight(true, false, Layout.ThirdLeft(TabIndex), Layout.ThirdRight(TabIndex))
        Outline:setTopBottom(true, false, Layout.HeaderTop, Layout.BodyBottom)
        Outline:show()
    end

    return JournalOverview
end

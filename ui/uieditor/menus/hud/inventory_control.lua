require("ui.uieditor.menus.hud.trial_control")
require("ui.uieditor.menus.hud.challenge_control")
require("ui.uieditor.menus.hud.objectives_control")
require("ui.uieditor.menus.hud.journal_overview")
require("ui.uieditor.menus.hud.trial_preview")
require("ui.uieditor.menus.hud.challenge_preview")
require("ui.uieditor.menus.hud.objectives_preview")
-- Perk / weapon blueprints are removed from the journal for now
-- (perkbp_control.lua / weaponbp_control.lua are left on disk, unused)

CoD.InventoryControl = InheritFrom(LUI.UIElement)

-- Must match JOURNAL_TAB_* / JOURNAL_PAGE_* in scripts/zm/zm_abbey_inventory.gsh
CoD.InventoryControl.TAB_TRIAL = 0
CoD.InventoryControl.TAB_CHALLENGE = 1
CoD.InventoryControl.TAB_OBJECTIVE = 2
CoD.InventoryControl.TAB_COUNT = 3

CoD.InventoryControl.PAGE_OVERVIEW = 0 -- thirds view, current tab outlined
CoD.InventoryControl.PAGE_SUBPAGE = 1 -- current tab's full page

local TAB_COLOR_ACTIVE = { 1, 1, 1 }
local TAB_COLOR_INACTIVE = { 0.87, 0.88, 0.90 }

local JOURNAL_WIDTH = 962
local JOURNAL_HEIGHT = 420
local TAB_STRIP_TOP = -45
local TAB_INSET = 2
local OVERVIEW_BODY_BOTTOM = 388 -- leaves room for the navigation prompt row (395-415)

function CoD.InventoryControl.new(HudRef, InstanceRef)
    local InventoryControl = LUI.UIElement.new()
    InventoryControl:setClass(CoD.InventoryControl)
    InventoryControl.id = "InventoryControl"
    InventoryControl.soundSet = "default"
    InventoryControl:setLeftRight(false, false, -JOURNAL_WIDTH / 2, JOURNAL_WIDTH / 2)
    InventoryControl:setTopBottom(false, false, -220, JOURNAL_HEIGHT - 220)
    InventoryControl:hide()

    local Controller = Engine.GetModelForController(InstanceRef)

    local function GetModelInt(Name, Default)
        local Model = Engine.GetModel(Controller, Name)
        if Model then
            local Value = Engine.GetModelValue(Model)
            if Value then
                return Value
            end
        end
        return Default
    end

    -- Shared layout: tabs and overview thirds use the same column bounds
    local ThirdWidth = JOURNAL_WIDTH / CoD.InventoryControl.TAB_COUNT
    local Layout = {
        TabCount = CoD.InventoryControl.TAB_COUNT,
        HeaderTop = TAB_STRIP_TOP,
        BodyBottom = OVERVIEW_BODY_BOTTOM,
        ThirdLeft = function(i) return i * ThirdWidth end,
        ThirdRight = function(i) return (i + 1) * ThirdWidth end,
    }

    -- Tab strip
    local TabBackground = LUI.UIImage.new()
    TabBackground:setLeftRight(true, true)
    TabBackground:setTopBottom(true, false, TAB_STRIP_TOP, 0)
    TabBackground:setRGB(0.12, 0.12, 0.11)
    InventoryControl:addElement(TabBackground)

    -- Tab definitions, in display order (index == JOURNAL_TAB_*)
    local TabDefs = {
        [CoD.InventoryControl.TAB_TRIAL] = { Icon = "solo_trial_icon", Text = "ZM_ABBEY_JOURNAL_HEADER_BGB" },
        [CoD.InventoryControl.TAB_CHALLENGE] = { Icon = "perk_challenge", Text = "ZM_ABBEY_JOURNAL_HEADER_CHALLENGE" },
        [CoD.InventoryControl.TAB_OBJECTIVE] = { Icon = "perk_blueprint", Text = "ZM_ABBEY_JOURNAL_HEADER_OBJECTIVES" }, -- placeholder icon
    }

    local Tabs = {}
    for i = 0, CoD.InventoryControl.TAB_COUNT - 1 do
        local Def = TabDefs[i]
        local Left = Layout.ThirdLeft(i) + TAB_INSET
        local Right = Layout.ThirdRight(i) - (i == CoD.InventoryControl.TAB_COUNT - 1 and TAB_INSET or 0)

        local Tab = LUI.UIImage.new()
        Tab:setLeftRight(true, false, Left, Right)
        Tab:setTopBottom(true, false, TAB_STRIP_TOP + 2, -2)
        Tab:setRGB(TAB_COLOR_INACTIVE[1], TAB_COLOR_INACTIVE[2], TAB_COLOR_INACTIVE[3])
        InventoryControl:addElement(Tab)

        local TextLeft = Left + 6
        if Def.Icon then
            local Icon = LUI.UIImage.new()
            Icon:setLeftRight(true, false, Left + 3, Left + 38)
            Icon:setTopBottom(true, false, TAB_STRIP_TOP + 5, -5)
            Icon:setImage(RegisterImage(Def.Icon))
            InventoryControl:addElement(Icon)
            TextLeft = Left + 43
        end

        local Text = LUI.UIText.new()
        Text:setLeftRight(true, false, TextLeft, Right)
        Text:setTopBottom(true, false, TAB_STRIP_TOP + 3, -3)
        Text:setText(Engine.Localize(Def.Text))
        Text:setRGB(0, 0, 0)
        InventoryControl:addElement(Text)

        Tabs[i] = Tab
    end

    -- Page background
    local Background = LUI.UIImage.new()
    Background:setLeftRight(true, true)
    Background:setTopBottom(true, true)
    Background:setRGB(0.17, 0.17, 0.16)
    InventoryControl:addElement(Background)

    -- Overview (vertical thirds) shown when the journal is opened
    local Overview = CoD.JournalOverview.new(HudRef, InstanceRef, Layout)
    InventoryControl:addElement(Overview)
    InventoryControl.Overview = Overview

    -- Full subpages (index == JOURNAL_TAB_*)
    local TrialControl = CoD.TrialControl.new(HudRef, InstanceRef)
    local ChallengeControl = CoD.ChallengeControl.new(HudRef, InstanceRef)
    local ObjectivesControl = CoD.ObjectivesControl.new(HudRef, InstanceRef)

    local Subpages = {
        [CoD.InventoryControl.TAB_TRIAL] = TrialControl,
        [CoD.InventoryControl.TAB_CHALLENGE] = ChallengeControl,
        [CoD.InventoryControl.TAB_OBJECTIVE] = ObjectivesControl,
    }
    for i = 0, CoD.InventoryControl.TAB_COUNT - 1 do
        Subpages[i]:hide()
        InventoryControl:addElement(Subpages[i])
    end

    -- Overview previews (one per third)
    local TrialPreview = CoD.TrialPreview.new(HudRef, InstanceRef, TrialControl, ThirdWidth, OVERVIEW_BODY_BOTTOM)
    Overview.Previews[CoD.InventoryControl.TAB_TRIAL]:addElement(TrialPreview)

    local ChallengePreview = CoD.ChallengePreview.new(HudRef, InstanceRef, ChallengeControl, ThirdWidth, OVERVIEW_BODY_BOTTOM)
    Overview.Previews[CoD.InventoryControl.TAB_CHALLENGE]:addElement(ChallengePreview)

    local ObjectivesPreview = CoD.ObjectivesPreview.new(HudRef, InstanceRef, ThirdWidth, OVERVIEW_BODY_BOTTOM)
    Overview.Previews[CoD.InventoryControl.TAB_OBJECTIVE]:addElement(ObjectivesPreview)

    -- Navigation prompt
    local NavigationInfo = LUI.UIText.new()
    NavigationInfo:setText(Engine.Localize("ZM_ABBEY_JOURNAL_NAVIGATION_INFO"))
    NavigationInfo:setLeftRight(true, false, 16, 76)
    NavigationInfo:setTopBottom(true, false, 395, 415)
    NavigationInfo:setAlpha(0.9)
    NavigationInfo:setRGB(1, 1, 1)
    InventoryControl:addElement(NavigationInfo)

    -- Back prompt (full pages only). Placed after the navigation prompt, or after the
    -- Athos waypoint toggle prompt when that is shown on the trials page.
    local BackPrompt = LUI.UIText.new()
    BackPrompt:setText(Engine.Localize("ZM_ABBEY_JOURNAL_NAVIGATION_INFO_BACK"))
    BackPrompt:setLeftRight(true, false, 16, 76)
    BackPrompt:setTopBottom(true, false, 395, 415)
    BackPrompt:setAlpha(0.9)
    BackPrompt:setRGB(1, 1, 1)
    BackPrompt:hide()
    InventoryControl:addElement(BackPrompt)

    local PROMPT_LEFT = 16
    local PROMPT_GAP = 5

    local function UpdateNavigationInfo(Page)
        if Page == CoD.InventoryControl.PAGE_OVERVIEW then
            NavigationInfo:setText(Engine.Localize("ZM_ABBEY_JOURNAL_NAVIGATION_INFO_OPEN"))
        else
            NavigationInfo:setText(Engine.Localize("ZM_ABBEY_JOURNAL_NAVIGATION_INFO"))
        end

        -- Athos waypoint prompt sits to the right of the navigation prompt (trials subpage only)
        local AthosPromptX = PROMPT_LEFT + NavigationInfo:getTextWidth() + PROMPT_GAP
        TrialControl.AthosPrompt:setLeftRight(true, false, AthosPromptX, AthosPromptX + 100)

        local AthosPromptOnX = AthosPromptX + TrialControl.AthosPrompt:getTextWidth() + PROMPT_GAP
        TrialControl.AthosPromptOn:setLeftRight(true, false, AthosPromptOnX, AthosPromptOnX + 100)

        if Page == CoD.InventoryControl.PAGE_SUBPAGE then
            local Tab = GetModelInt("currentTab", CoD.InventoryControl.TAB_TRIAL)
            local BackX = AthosPromptX
            if Tab == CoD.InventoryControl.TAB_TRIAL and TrialControl.AthosPromptVisible then
                BackX = AthosPromptOnX + TrialControl.AthosPromptOn:getTextWidth() + PROMPT_GAP
            end
            BackPrompt:setText(Engine.Localize("ZM_ABBEY_JOURNAL_NAVIGATION_INFO_BACK"))
            BackPrompt:setLeftRight(true, false, BackX, BackX + 100)
            BackPrompt:show()
        else
            BackPrompt:hide()
        end
    end

    -- Athos prompt shown/hidden or its ON/OFF text changed: reposition the Back prompt
    TrialControl.OnAthosPromptChanged = function()
        UpdateNavigationInfo(GetModelInt("journalPage", CoD.InventoryControl.PAGE_OVERVIEW))
    end

    local function Refresh()
        local Tab = GetModelInt("currentTab", CoD.InventoryControl.TAB_TRIAL)
        local Page = GetModelInt("journalPage", CoD.InventoryControl.PAGE_OVERVIEW)
        if Tab < 0 or Tab >= CoD.InventoryControl.TAB_COUNT then
            Tab = CoD.InventoryControl.TAB_TRIAL
        end

        for i = 0, CoD.InventoryControl.TAB_COUNT - 1 do
            Subpages[i]:hide()
            Tabs[i]:setRGB(TAB_COLOR_INACTIVE[1], TAB_COLOR_INACTIVE[2], TAB_COLOR_INACTIVE[3])
        end

        if Page == CoD.InventoryControl.PAGE_SUBPAGE then
            Overview:hide()
            Overview:setHighlight(nil)
            Subpages[Tab]:show()
            Tabs[Tab]:setRGB(TAB_COLOR_ACTIVE[1], TAB_COLOR_ACTIVE[2], TAB_COLOR_ACTIVE[3])
        else
            Overview:show()
            Overview:setHighlight(Tab)
            Tabs[Tab]:setRGB(TAB_COLOR_ACTIVE[1], TAB_COLOR_ACTIVE[2], TAB_COLOR_ACTIVE[3])
        end

        UpdateNavigationInfo(Page)
    end

    local function InventoryControlDisplay(ModelRef)
        local NotifyData = Engine.GetModelValue(ModelRef)
        if NotifyData then
            if NotifyData == 0 then
                InventoryControl:hide()
            else
                Refresh()
                InventoryControl:show()
            end
        end
    end
    InventoryControl:subscribeToModel(Engine.GetModel(Controller, "inventoryVisible"), InventoryControlDisplay)
    InventoryControl:subscribeToModel(Engine.GetModel(Controller, "currentTab"), Refresh)
    InventoryControl:subscribeToModel(Engine.GetModel(Controller, "journalPage"), Refresh)

    InventoryControl:registerEventHandler("input_source_changed", function(Element, Event)
        UpdateNavigationInfo(GetModelInt("journalPage", CoD.InventoryControl.PAGE_OVERVIEW))
    end)

    return InventoryControl
end

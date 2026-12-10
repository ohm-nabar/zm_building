require("ui.uieditor.widgets.hud.blood_generator")

-- Objectives preview for the journal overview's third third.
CoD.ObjectivesPreview = InheritFrom(LUI.UIElement)

local GENERATOR_SIZE = 150
local GENERATOR_TOP = 16

function CoD.ObjectivesPreview.new(HudRef, InstanceRef, Width, Height)
    local ObjectivesPreview = LUI.UIElement.new()
    ObjectivesPreview:setClass(CoD.ObjectivesPreview)
    ObjectivesPreview:setLeftRight(true, true)
    ObjectivesPreview:setTopBottom(true, true)
    ObjectivesPreview.id = "ObjectivesPreview"
    ObjectivesPreview.soundSet = "default"

    -- Blood generator status (no flashing / shadow animations)
    local BloodGenerator = CoD.BloodGenerator.new(HudRef, InstanceRef)
    BloodGenerator.shouldFlash = false
    BloodGenerator:setLeftRight(false, false, -GENERATOR_SIZE / 2, GENERATOR_SIZE / 2)
    BloodGenerator:setTopBottom(true, false, GENERATOR_TOP, GENERATOR_TOP + GENERATOR_SIZE)
    ObjectivesPreview:addElement(BloodGenerator)
    ObjectivesPreview.BloodGenerator = BloodGenerator

    return ObjectivesPreview
end

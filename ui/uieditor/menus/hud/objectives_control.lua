require("ui.uieditor.widgets.hud.blood_generator")

-- Objectives subpage (full page opened from the journal overview).
CoD.ObjectivesControl = InheritFrom(LUI.UIElement)

function CoD.ObjectivesControl.new(HudRef, InstanceRef)
    local ObjectivesControl = LUI.UIElement.new()
    ObjectivesControl:setClass(CoD.ObjectivesControl)
    ObjectivesControl:setLeftRight(true, true)
    ObjectivesControl:setTopBottom(true, true)
    ObjectivesControl.id = "ObjectivesControl"
    ObjectivesControl.soundSet = "default"

    -- Blood generator status (no flashing / shadow animations)
    local BloodGenerator = CoD.BloodGenerator.new(HudRef, InstanceRef)
    BloodGenerator.shouldFlash = false
    BloodGenerator:setLeftRight(true, false, 16, 196)
    BloodGenerator:setTopBottom(true, false, 16, 196)
    ObjectivesControl:addElement(BloodGenerator)
    ObjectivesControl.BloodGenerator = BloodGenerator

    return ObjectivesControl
end

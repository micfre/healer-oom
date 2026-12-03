-- Add-on metadata. The client answers GetAddOnMetadata from the
-- manifest of the addon; the simulation answers from the manifest text
-- the loader read. Only this addon answers; another name answers nil.
return function(world)
    function GetAddOnMetadata(addon, field)
        if addon ~= world.addonName then return nil end
        return world.directives[field:lower()]
    end
end

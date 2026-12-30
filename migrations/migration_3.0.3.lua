-- Register existing connectors and clean up those already lost to surface
-- removal. Only the reverse map still has the IDs of destroyed pins.
This, Framework = require('lib.init')()

local entities = This.fo:getAllEntities()
for _, fo in pairs(entities) do
    fo.pin_ids = {}
end
for pin_id, pin in pairs(This.storage().iopins) do
    local fo = entities[pin.entity_id]
    if fo then fo.pin_ids[pin.index] = pin_id end
end

for id, fo in pairs(entities) do
    if fo.main.valid then
        script.register_on_object_destroyed(fo.main)
        fo.config = This.fo:normalizeConfig(fo.config)
    else
        This.fo:destroyOrDie(id)
    end
end

for _, surface_network in pairs(This.network:allSurfaceNetworks()) do
    for _, network in pairs(surface_network) do
        for _, strand in pairs(network) do
            for _, entry in pairs(strand.hubs) do
                if entry.hub.valid then entry.hub.destructible = false end
            end
        end
    end
end

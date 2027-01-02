------------------------------------------------------------------------
-- Migrate old OCs to Version 2
------------------------------------------------------------------------

local Direction = require('stdlib.area.direction')

local const = require('lib.constants')

This:init()

---@class fo.FiberOptics20
---@field main LuaEntity?
---@field ref table<string, LuaEntity>
---@field iopin LuaEntity[]
---@field entities LuaEntity[]
---@field flip_index integer

---@class (partial) FactorioStorage
---@field oc_data table<string, fo.FiberOptics20[]>?
---@field oc_networks any?


-- migrate 1.x entities
if storage.oc_data then
    for _, oc_entity in pairs(assert(storage.oc_data.oc)) do
        local attached_entities = {}
        if (oc_entity.main and oc_entity.main.valid and oc_entity.ref) then
            if oc_entity.ref.power_pole then
                oc_entity.ref.power_pole.operable = true

                attached_entities[const.powerpole_name] = { entity = oc_entity.ref.power_pole }
                oc_entity.entities[oc_entity.ref.power_pole.unit_number] = nil
                oc_entity.ref.power_pole = nil
            end

            for idx, entity in pairs(oc_entity.iopin) do
                assert(entity.type == 'container', 'This is an extremely old save. Migrate it to Factorio 2.0 first by using the latest fiber-optics 1.x release.')
                entity.operable = true
                attached_entities[idx] = { entity = entity }

                oc_entity.entities[entity.unit_number] = nil
                oc_entity.iopin[idx] = nil
            end

            -- correct direction for entity creation
            local h_flipped = bit32.band(oc_entity.flip_index - 1, 1) == 1
            local v_flipped = bit32.band(oc_entity.flip_index - 1, 2) == 2

            local reverse = h_flipped ~= v_flipped
            local direction = reverse and Direction.previous(oc_entity.main.direction) or oc_entity.main.direction

            oc_entity.main.direction = direction

            ---@type fo.FoCreateParams
            local cfg = {
                main = oc_entity.main,
                attached_entities = attached_entities, --[[@as table<integer|string, fo.AttachedEntity>]]
                attached_ghosts = {},
                h_flipped = h_flipped,
                v_flipped = v_flipped,
            }

            local fo_entity = This.fo:create(cfg)
            if fo_entity then
                This.fo:updateEntityStatus(fo_entity)
                oc_entity.main = nil
            end
        end

        for _, entity in pairs(oc_entity.entities) do
            entity.destroy()
        end
    end
end

storage.oc_data = nil
storage.oc_networks = nil

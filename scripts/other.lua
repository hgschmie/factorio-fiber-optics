------------------------------------------------------------------------
-- Manage all the attached entities and ghosts
------------------------------------------------------------------------

assert(script)

local Area = require('stdlib.area.area')
local Position = require('stdlib.area.position')

local Ticker = require('framework.ticker')

local const = require('lib.constants')

local LINGER_TIME = 600

---@class fo.Other
local Other = {}

------------------------------------------------------------------------
-- init setup
------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- direct building with cut and paste
--------------------------------------------------------------------------------

---@param entity LuaEntity
---@param tags Tags?
function Other:registerEntity(entity, tags)
    local state = This.storage()

    entity.minable_flag = false
    entity.destructible = false

    state.attached_entities[entity.unit_number] = {
        entity = entity,
        tags = tags,
        -- allow 10 seconds of dwelling time until the actual entity was placed and claimed this entity
        tick = game.tick + LINGER_TIME,
    }
end

--------------------------------------------------------------------------------
-- remove attached entity
--------------------------------------------------------------------------------

function Other:deleteAttachedEntity(unit_number)
    local state = This.storage()

    ---@type fo.AttachedEntity?
    local attached_entity = state.attached_entities[unit_number]
    if not attached_entity then return end

    if (attached_entity.entity and attached_entity.entity.valid) then
        attached_entity.entity.destroy()
    end

    state.attached_entities[unit_number] = nil
end

--------------------------------------------------------------------------------
-- find related entities
--------------------------------------------------------------------------------

-- Only a power switch is identified by name. A pin tag must never
-- select an internal entity or a pin of the wrong type.
---@param name string
---@param tags Tags?
---@return integer|string?
function Other:partKey(name, tags)
    if name == const.powerpole_name then return name end

    local idx = tags and tags.iopin_index
    if type(idx) ~= 'number' or idx % 1 ~= 0 or idx < 1 or idx > const.max_pin_count then return nil end
    local expected = idx == 1 and const.pin_one_entity_name or const.pin_entity_name
    if name == expected then return idx end
end

---@param area BoundingBox
---@param main LuaEntity
---@return table<integer|string, fo.AttachedEntity> attached_entities
function Other:findEntitiesInArea(area, main)
    local entities = {}

    local state = This.storage()

    for idx, entity in pairs(state.attached_entities) do
        local part = entity.entity
        if part and part.valid and part.surface_index == main.surface_index and part.force == main.force then
            local pos = Position.new(part.position)
            if pos:inside(area) then
                -- Leave invalid and duplicate parts pending for normal cleanup.
                local key = self:partKey(part.name, entity.tags)
                if key and not entities[key] then
                    entities[key] = entity
                    state.attached_entities[idx] = nil
                end
            end
        end
    end

    return entities
end

--------------------------------------------------------------------------------
-- ghost refresh
--------------------------------------------------------------------------------

--- Called by the ghost manager to ensure that all built entities under an fo ghost
--- may disappear again if the ghost is never built.
---
---@param attached_entity ff2.ghost_manager.AttachedEntity
---@param all_entities ff2.ghost_manager.AttachedEntity[]
---@return table<integer, ff2.ghost_manager.AttachedEntity>
function Other:ghostRefresh(attached_entity, all_entities)
    local state = This.storage()

    local entities = {
        [attached_entity.entity.unit_number] = attached_entity
    }

    -- find all placed FO ghosts or attached entities which may be lingering because e.g.
    -- material shortage
    -- all fo ghosts, attached entities (and the fo itself) are refreshed so that they do
    -- not disappear if no robot is around.
    local area = Area.new(attached_entity.entity.selection_box)
    local found_entities = attached_entity.entity.surface.find_entities_filtered { area = area, force = attached_entity.entity.force }

    for _, found_entity in pairs(found_entities) do
        if found_entity and found_entity.valid then
            local id = found_entity.unit_number
            if id then
                -- refresh actual entities
                if state.attached_entities[id] then
                    state.attached_entities[id].tick = game.tick + LINGER_TIME
                    -- refresh ghosts
                elseif all_entities[id] then
                    entities[id] = all_entities[id]
                end
            end
        end
    end

    return entities
end

--------------------------------------------------------------------------------
-- ticker
--------------------------------------------------------------------------------

---@param keys ff2.ticker.TickerContext
---@param values ff2.ticker.TickerContext
---@return any
local function ticker_unit_of_work(keys, values)
    -- deal with placed entities. that is simple because
    -- the tick time is already set and if no actual fo is
    -- constructed (e.g. because it collided with water while the entity did not),
    -- it can simply be removed.
    local attached_entity = values.index
    if not (attached_entity.entity and attached_entity.entity.valid) then
        This.other:deleteAttachedEntity(keys.index)
    elseif attached_entity.tick < game.tick then
        This.other:deleteAttachedEntity(keys.index)
    end
end

function Other:tick()
    local ticker = Ticker.getTicker('attached_entities')

    local interval = 60

    local state = This.storage()
    local entity_count = table_size(state.attached_entities)
    if entity_count == 0 then return end
    local ticks_per_entity = math.max(1, math.floor(interval / entity_count)) -- at least one

    if ticker.last_tick + ticks_per_entity > game.tick then return end

    local process_count = math.ceil(entity_count / interval)
    local context = { index = ticker.last_tick_index }

    local iterator = Ticker.createWorkIterator {
        context = context,
        field_name = 'index',
        iterable = state.attached_entities,
    }

    while process_count > 0 do
        iterator.process(ticker_unit_of_work)
        process_count = process_count - 1
    end

    ticker.last_tick_index = context.index
    ticker.last_tick = game.tick
end

return Other

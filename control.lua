--------------------------------------------------------------------------------
-- runtime code
--------------------------------------------------------------------------------
---@cast script +?
assert(script)

-- first line
This, Framework = require('lib.init')()

local Event = require('stdlib.event.event')
local Player = require('stdlib.event.player')
local Area = require('stdlib.area.area')
local Direction = require('stdlib.area.direction')

local Matchers = require('framework.matchers')

local const = require('lib.constants')

--------------------------------------------------------------------------------
-- entity create / delete
--------------------------------------------------------------------------------

---@class fo.ConnectorGhost: ff2.ghost_manager.AttachedEntity
---@field force LuaForce?

-- The main ghost can already be invalid when its replacement is built.
---@param ghost fo.ConnectorGhost
local function remember_ghost_force(ghost)
    ghost.force = ghost.entity.force
end

---@param ghost fo.ConnectorGhost
local function register_connector_ghost(ghost)
    remember_ghost_force(ghost)
    -- Death and undo restore tags by position before the destruction event
    -- cleans up a previous ghost. Only the new ghost should receive them.
    for id, previous in pairs(Framework.Ghost:state().ghost_entities) do
        if previous.key == ghost.key and not previous.entity.valid then
            Framework.Ghost:deleteGhost(id)
        end
    end
end

-- A built part and its ghost can both be present for the same slot.
local function missing_parts(entities, ghosts)
    if not (entities[const.powerpole_name] or ghosts[const.powerpole_name]) then return true end
    for idx = 1, const.max_pin_count do
        if not (entities[idx] or ghosts[idx]) then return true end
    end
    return false
end

---@param event EventData.on_built_entity|EventData.on_robot_built_entity|EventData.on_space_platform_built_entity|EventData.script_raised_revive|EventData.script_raised_built
local function on_entity_created(event)
    local entity = event and event.entity
    if not (entity and entity.valid) then return end

    ---@type fo.ConnectorGhost?
    local ghost = Framework.Ghost:findGhostForEntity(entity)
    if ghost then
        local owner = ghost.entity.valid and ghost.entity.force or ghost.force
        if owner ~= entity.force then ghost = nil end
    end
    local tags = event.tags or (ghost and ghost.tags)
    local config, h_flipped, v_flipped = This.fo:deserialize(tags)

    -- create() takes the direction before applying the saved pin order.
    if h_flipped ~= v_flipped then entity.direction = Direction.previous(entity.direction) end

    local area = Area.new(entity.selection_box)

    -- Match stamped pins by index, since pins 2 through 16 share a name.
    local attached_ghosts = Framework.Ghost:findGhostsInArea(area, function(found_ghost)
        if found_ghost.entity.surface_index ~= entity.surface_index or found_ghost.entity.force ~= entity.force then return end
        return This.other:partKey(found_ghost.entity.ghost_name, found_ghost.tags)
    end)
    local attached_entities = This.other:findEntitiesInArea(area, entity)

    -- Some instant builders deliver the main while the remaining stamped
    -- parts are still ghosts whose build events have not reached this mod.
    if tags and missing_parts(attached_entities, attached_ghosts) then
        for _, part in pairs(entity.surface.find_entities_filtered {
            area = area,
            type = 'entity-ghost',
            force = entity.force,
            ghost_name = { const.pin_one_entity_name, const.pin_entity_name, const.powerpole_name },
        }) do
            local key = This.other:partKey(part.ghost_name, part.tags)
            if key and not (attached_ghosts[key] or attached_entities[key]) then
                attached_ghosts[key] = { entity = part }
            end
        end
    end

    This.fo:create {
        main = entity,
        config = config,
        h_flipped = h_flipped,
        v_flipped = v_flipped,
        attached_entities = attached_entities,
        attached_ghosts = attached_ghosts,
    }
end

-- record any attached entity
---@param event EventData.on_built_entity|EventData.on_robot_built_entity|EventData.on_space_platform_built_entity|EventData.script_raised_revive|EventData.script_raised_built
local function on_attached_entity_created(event)
    local entity = event and event.entity
    if not (entity and entity.valid) then return end

    if not This.fo:adoptLatePart(entity, event.tags) then
        script.register_on_object_destroyed(entity)
        This.other:registerEntity(entity, event.tags)
    end
end

---@param event EventData.on_entity_cloned
local function on_connector_cloned(event)
    local main = event.destination
    local source = This.fo:getEntity(event.source.unit_number)
    -- create() applies the saved reflection to the incoming direction. A
    -- clone already has the final direction, just like a stamped blueprint.
    if source and source.reverse then main.direction = Direction.previous(main.direction) end

    This.fo:create {
        main = main,
        config = This.fo:normalizeConfig(source and source.config),
        h_flipped = source and source.h_flipped,
        v_flipped = source and source.v_flipped,
        attached_entities = This.other:findEntitiesInArea(Area.new(main.selection_box), main),
        attached_ghosts = {},
    }
end

---@param event EventData.on_entity_cloned
local function on_part_cloned(event)
    local part = event.destination
    ---@cast event.source.unit_number -?
    local tags = This.pin:serialize(event.source.unit_number)
    -- Only pins and the power switch carry player wiring. The connector
    -- creates its own LEDs, controller and power consumer.
    if not tags and part.name ~= const.powerpole_name then
        part.destroy()
        return
    end

    -- Area clones create all entities before reporting them in any order.
    local main = part.surface.find_entity(const.main_entity_name, part.position)
    if not main or main.force ~= part.force then
        part.destroy()
    elseif not This.fo:getEntity(main.unit_number) then
        This.other:registerEntity(part, tags)
    elseif not This.fo:adoptLatePart(part, tags) then
        part.destroy()
    end
end

---@param event EventData.on_entity_cloned
local function on_hub_cloned(event)
    event.destination.destroy()
end

---@param event EventData.on_player_mined_entity|EventData.on_robot_mined_entity|EventData.on_space_platform_mined_entity|EventData.script_raised_destroy
local function on_entity_deleted(event)
    local entity = event and event.entity
    if not (entity and entity.valid) then return end

    ---@cast entity.unit_number -?
    if This.fo:destroyOrDie(entity.unit_number) then
        Framework.gui_manager:destroyGuiByEntityId(entity.unit_number)
    end

    This.other:deleteAttachedEntity(entity.unit_number)
end

---@param event EventData.on_entity_died
local function on_entity_died(event)
    local entity = event and event.entity
    if not (entity and entity.valid) then return end

    if This.fo:destroyOrDie(entity.unit_number, true, event.cause) then
        Framework.gui_manager:destroyGuiByEntityId(entity.unit_number)
    end

    This.other:deleteAttachedEntity(entity.unit_number)
end

--------------------------------------------------------------------------------
-- Entity destruction
--------------------------------------------------------------------------------

---@param event EventData.on_object_destroyed
local function on_object_destroyed(event)
    if event.type ~= defines.target_type.entity then return end

    -- Destruction events are delayed. Revival can already have reused the
    -- same unit number for a live connector or a new pending part.
    local id = event.useful_id
    local fo = This.fo:getEntity(id)
    if fo and not fo.main.valid then
        This.fo:destroyOrDie(id)
        Framework.gui_manager:destroyGuiByEntityId(id)
    end

    local part = This.storage().attached_entities[id]
    if part and not part.entity.valid then This.other:deleteAttachedEntity(id) end
end

--------------------------------------------------------------------------------
-- Surface changes
--------------------------------------------------------------------------------

---@param event EventData.on_surface_cleared|EventData.on_surface_deleted
local function on_surface_deleted(event)
    This.network:deleteSurfaceNetwork(event.surface_index)
end

--------------------------------------------------------------------------------
-- rotation
--------------------------------------------------------------------------------

---@param event EventData.on_player_rotated_entity
local function on_player_rotated_entity(event)
    local entity = event and event.entity
    if not (entity and entity.valid) then return end

    local player = Player.get(event.player_index)
    if not player then return end

    This.fo:rotate(entity.unit_number, event.previous_direction, player)
end

---@param event EventData.on_player_flipped_entity
local function on_player_flipped_entity(event)
    local entity = event and event.entity
    if not (entity and entity.valid and This.fo:getEntity(entity.unit_number)) then return end

    -- Factorio already reflected the main. Restore the direction the pins
    -- still have so a rejected flip also leaves the connector unchanged.
    local direction = entity.direction
    local vertical = direction == defines.direction.north or direction == defines.direction.south
    if vertical ~= event.horizontal then entity.direction = Direction.opposite(direction) end

    local player = Player.get(event.player_index)
    if not player then return end

    This.fo:flip(entity.unit_number, event.horizontal, player)
end

--------------------------------------------------------------------------------
-- Selected Entity changed (for IO Pin labels)
--------------------------------------------------------------------------------

---@param event EventData.on_selected_entity_changed
local function on_selected_entity_changed(event)
    local player = Player.get(event.player_index)
    if not player then return end

    This.pin:displayCaption(player)
end

---@param event EventData.on_player_changed_force
local function on_player_changed_force(event)
    Framework.gui_manager:destroyGuiByPlayer(event.player_index)
    Framework.render:clearRenderedText(event.player_index)
end

--------------------------------------------------------------------------------
-- Configuration changes (startup)
--------------------------------------------------------------------------------

local function on_configuration_changed()
    This:init()

    -- Existing saves may already have ghosts waiting for construction.
    for _, ghost in pairs(Framework.Ghost:state().ghost_entities) do
        if ghost.entity.valid and ghost.entity.ghost_name == const.main_entity_name then
            remember_ghost_force(ghost)
        end
    end

    for _, force in pairs(game.forces) do
        local recipe = force.recipes[const.main_entity_name]
        local technology = force.technologies[const.technology_name]
        if recipe and technology then recipe.enabled = technology.researched end
    end
end

--------------------------------------------------------------------------------
-- Entity serialization
--------------------------------------------------------------------------------
---@param entity LuaEntity
---@return Tags?
local function serialize_fo(entity)
    if not (entity and entity.valid) then return nil end
    return This.fo:serialize(entity.unit_number)
end

---@param entity LuaEntity
---@return Tags?
local function serialize_pin(entity)
    if not (entity and entity.valid) then return nil end
    return This.pin:serialize(entity.unit_number)
end

---@param main_entity LuaEntity
---@param _idx integer
---@param context Tags?
local function register_iopin(main_entity, _idx, context)
    if not (main_entity and main_entity.valid and main_entity.unit_number) then return end
    return This.fo:register_blueprint_context(main_entity.unit_number, context)
end

---@param attached_entity ff2.ghost_manager.AttachedEntity
---@param all_entities ff2.ghost_manager.AttachedEntity[]
---@return table<integer, ff2.ghost_manager.AttachedEntity>
local function ghost_refresh(attached_entity, all_entities)
    remember_ghost_force(attached_entity)
    return This.other:ghostRefresh(attached_entity, all_entities)
end

---@param attached_entity ff2.ghost_manager.AttachedEntity
local function add_pin_tags(attached_entity)
    if attached_entity.tags then return end

    if attached_entity.entity.ghost_unit_number then
        local tags = This.pin:serialize(attached_entity.entity.ghost_unit_number)
        attached_entity.tags = tags
        attached_entity.entity.tags = tags
    end
end

--------------------------------------------------------------------------------
-- Event ticker
--------------------------------------------------------------------------------

local function on_tick()
    This.fo:tick()
    This.network:tick()
    This.other:tick()
end

--------------------------------------------------------------------------------
-- event registration and management
--------------------------------------------------------------------------------

local function register_events()
    local main_entity_matcher = Matchers:matchEventEntityName(const.main_entity_name)
    local attached_entities_matcher = Matchers:matchEventEntityName(const.attached_entity_names)

    -- creation events
    Event.register(Matchers.CREATION_EVENTS, on_entity_created, main_entity_matcher)
    Event.register(Matchers.CREATION_EVENTS, on_attached_entity_created, attached_entities_matcher)

    Event.register(defines.events.on_entity_cloned, on_connector_cloned, main_entity_matcher)
    Event.register(defines.events.on_entity_cloned, on_part_cloned, attached_entities_matcher)
    -- Hubs belong to the destination power network and are created on demand.
    Event.register(defines.events.on_entity_cloned, on_hub_cloned, Matchers:matchEventEntityName { const.fiber_hub_name, const.debug_name(const.fiber_hub_name) }
    )

    -- deletion events
    Event.register(Matchers.DELETION_EVENTS, on_entity_deleted, main_entity_matcher)
    Event.register(defines.events.on_entity_died, on_entity_died, main_entity_matcher)

    -- entity destroy (can't filter on that)
    Event.register(defines.events.on_object_destroyed, on_object_destroyed)

    -- manage ghost building (robot building)
    Framework.Ghost:registerForName {
        names = const.main_entity_name,
        ghost_callback = register_connector_ghost,
        refresh_callback = ghost_refresh,
    }

    Framework.Ghost:registerForName {
        names = { const.pin_one_entity_name, const.pin_entity_name },
        ghost_callback = add_pin_tags,
    }

    Framework.Ghost:registerForName {
        names = { const.powerpole_name },
    }

    Framework.Tombstone:registerCallback(const.main_entity_name, {
        create_tombstone = serialize_fo,
        apply_tombstone = Framework.Ghost.mapTombstoneToGhostTags,
    })

    -- selection change (pin label hovers)
    Event.register(defines.events.on_selected_entity_changed, on_selected_entity_changed)
    Event.register(defines.events.on_player_changed_force, on_player_changed_force)

    -- Configuration changes (startup)
    Event.on_configuration_changed(on_configuration_changed)

    -- manage blueprinting and copy/paste
    Framework.blueprint:registerCallbackForNames(const.main_entity_name, serialize_fo, register_iopin)
    Framework.blueprint:registerCallbackForNames({ const.pin_one_entity_name, const.pin_entity_name }, serialize_pin)

    -- rotation and flipping
    Event.register(defines.events.on_player_rotated_entity, on_player_rotated_entity, main_entity_matcher)
    Event.register(defines.events.on_player_flipped_entity, on_player_flipped_entity, main_entity_matcher)

    -- Surface management
    Event.register({ defines.events.on_surface_cleared, defines.events.on_surface_deleted }, on_surface_deleted)

    -- ticker code
    Event.register(defines.events.on_tick, on_tick)
end

--------------------------------------------------------------------------------
-- mod init/load code
--------------------------------------------------------------------------------

local function on_init()
    This:init()

    register_events()
end

local function on_load()
    register_events()
end

-- setup player management
Player.register_events(true)

Event.on_init(on_init)
Event.on_load(on_load)

---@diagnostic disable-next-line: undefined-field
Framework.post_runtime_stage()

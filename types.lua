---@meta
----------------------------------------------------------------------------------------------------
--- class definitions
----------------------------------------------------------------------------------------------------

-- A surface network contains a number of fiber networks. Each fiber network is carried by a power network
---@alias fo.SurfaceNetwork fo.FiberNetwork[]

-- A fiber network contains a number of fiber strands. A single fiber connector can be connected to a single strand.
-- There is an unlimited number of fiber strands in a network
---@alias fo.FiberNetwork table<string, fo.FiberStrand>

-- A fiber strand contains a number of colors that are accessible through hubs.
-- Each hub is connected to a single pin on a fiber connector and carries a red and a green signal

---@class fo.FiberStrand
---@field strand_index integer? -- layout of debug hubs
---@field endpoint_count integer
---@field endpoints LuaEntity[]
---@field hubs fo.FiberHub[]

---@class fo.FiberHub
---@field hub LuaEntity
---@field description fo.Description?

---@class fo.FiberOptics
---@field main LuaEntity
---@field status defines.entity_status?
---@field iopin LuaEntity[]
---@field pin_ids integer[] -- unit numbers cannot be read after surface cleanup
---@field internal table<string, LuaEntity>
---@field reverse boolean
---@field h_flipped boolean
---@field v_flipped boolean
---@field state fo.FiberOpticsState
---@field config fo.FiberOpticsConfig

---@class fo.FiberOpticsState
---@field placeholders table<integer|string, boolean>?
---@field strand_names table<integer, string> -- represents the currently connected networks
---@field networks integer[]

---@class fo.FiberOpticsConfig
---@field enabled boolean
---@field strand_name string
---@field connected_pins table<defines.wire_connector_id, boolean[]>
---@field descriptions fo.Description[]

---@class fo.AttachedEntity
---@field entity LuaEntity
---@field tags Tags?
---@field tick integer

---@alias fo.DescType ('iopin'|'color')

---@class fo.PlayerData
---@field gui_tab fo.DescType?

---@class fo.Description
---@field title string
---@field body string

----------------------------------------------------------------------------------------------------
-- Remote APIs
----------------------------------------------------------------------------------------------------

---@class (partial) LuaRemote.InterfaceMap
---@field PickerDollies epd.RemoteInterface

---@class epd.RemoteInterface
---@field dolly_moved_entity_id fun(): defines.events
---@field add_oblong_name       fun(name: string, distance: number?): boolean
---@field remove_oblong_name    fun(name: string): boolean
---@field get_oblong_names      fun(): table<string, number>
---@field add_blacklist_name    fun(name: string): boolean
---@field remove_blacklist_name fun(name: string): boolean
---@field get_blacklist_names   fun(): table<string, boolean>

---@class epd.Event: EventData
---@field player_index uint Player index
---@field moved_entity LuaEntity The entity that was moved. See 'transporter mode' note below
---@field start_pos MapPosition The start position from which the entity was moved
---@field start_direction defines.direction The start direction of the entity (since 2.5.0)
---@field start_unit_number integer? The original unit number of the entity (since 2.5.0)

----------------------------------------------------------------------------------------------------
--- Storage
----------------------------------------------------------------------------------------------------

---@class (partial) FactorioStorage
---@field fo_data fo.Storage?

---@class fo.Storage
---@field fo fo.FiberOptics[]
---@field fo_count integer
---@field attached_entities fo.AttachedEntity[]
---@field iopins fo.IoPin[]
---@field iopin_count integer
---@field surface_networks fo.SurfaceNetwork[]

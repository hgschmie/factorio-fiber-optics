------------------------------------------------------------------------
-- data phase 1
------------------------------------------------------------------------

This, Framework = require('lib.init')()

require('prototypes.main')
require('prototypes.pins')
require('prototypes.internal')
require('prototypes.network')
require('prototypes.technology')
require('prototypes.sprites')
require('prototypes.custom-input')
require('prototypes.styles')

---@diagnostic disable-next-line: undefined-field
Framework.post_data_stage()

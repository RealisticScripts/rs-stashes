# RS Stashes

A modern QBCore stash resource for FiveM with support for:

- `ox_inventory` or `qb-inventory`
- `ox_target` or `qb-target`
- `ox_lib`
- `oxmysql`

This build keeps the stash workflow intact while removing legacy conversion code and old config aliases.

## Features

- Create, edit, and delete stashes in game
- Object-based or location-based stash placement
- Job, gang, rank, item, password, and citizen ID restrictions
- Automatic inventory detection
- Automatic target detection
- Automatic SQL table creation on resource start
- Single-switch debug logging with `Config.Debug`
- Optional notifications toggle
- Separate Discord logging for stash actions and stash activity
- Vector4 location previews in edit/delete menus

## Requirements

- `qb-core`
- `ox_lib`
- `oxmysql`
- one inventory resource:
  - `ox_inventory`, or
  - `qb-inventory`
- one target resource:
  - `ox_target`, or
  - `qb-target`

## Config

```lua
Config.Inventory = 'auto'      -- Inventory mode: auto, qb, ox
Config.Target = 'auto'         -- Target mode: auto, qb, ox
Config.AutoSQL = true          -- Automatically creates the rs_stashes table on resource start
Config.Notifications = true    -- Enables ox_lib notifications
Config.Debug = true            -- Enables verbose debug logging in client and server
Config.DefaultSlots = 50       -- Default stash slot count
Config.DefaultWeight = 1000000 -- Default stash weight

Config.Stashes = {
    { value = 'sf_prop_v_43_safe_s_bk_01a', label = 'Black Safe' },
    { value = 'sf_prop_v_43_safe_s_bk_01b', label = 'Black Safe Open' },
    { value = 'sf_prop_v_43_safe_s_gd_01a', label = 'Gold Safe' },
    { value = 'prop_ld_int_safe_01', label = 'Green Safe' },
    { value = 'prop_tool_box_07', label = 'Large Tool Box' },
    { value = 'tr_prop_tr_chest_01a', label = 'Small Treasure Chest' },
    { value = 'prop_box_ammo02a', label = 'Ammo Box' },
    { value = 'prop_champ_box_01', label = 'Small Shipping Crate' },
    { value = 'prop_box_wood05a', label = 'Large Shipping Crate' }
}
```

## Commands

- `/newstash` - create a new stash
- `/editstash` - edit an existing stash
- `/deletestash` - delete an existing stash

## SQL

The included `rs_stashes.sql` file creates the correct table:

- table name: `rs_stashes`
- `data` column type: `TEXT`

If `Config.AutoSQL = true`, the resource will also ensure the table exists when it starts.

## Debug

Set `Config.Debug = true` to enable verbose console logging for:

- stash creation flow
- stash edit and delete flow
- inventory resolution
- target resolution
- SQL bootstrap and stash queries
- access-check outcomes

Set `Config.Debug = false` for normal use.

## Notifications

Set `Config.Notifications = false` to disable ox_lib notifications.

## Discord Logging

Set your webhook in `config.lua` and enable logging:

```lua
Config.DiscordLogging = {
    enabled = true,

    StashesWebhook = 'YOUR_STASHES_WEBHOOK',
    ActivityWebhook = 'YOUR_ACTIVITY_WEBHOOK',

    StashesBotName = 'RS Stashes',
    ActivityBotName = 'RS Stash Activity',

    botAvatar = '',
    embedColor = 3447003,
    footerText = 'RS Stashes'
}
```

When enabled, the script logs:

- `/newstash`, `/editstash`, and `/deletestash` command usage
- stash creation
- stash edits
- stash deletion
- unauthorized create/edit/delete attempts
- stash item activity
- clean vector4 location previews in edit/delete stash menus

## Installation

1. Place the resource in your server resources folder.
2. Make sure required dependencies are installed.
3. Configure `config.lua`.
4. Add `ensure rs-stashes` to your server config.
5. Start the server.


## License

MIT License © 2026 Realistic Scripts

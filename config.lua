Config = {}

Config.Inventory = 'auto'      -- Inventory mode: auto, qb, ox
Config.Target = 'auto'         -- Target mode: auto, qb, ox
Config.AutoSQL = true          -- Automatically creates the rs_stashes table on resource start
Config.Notifications = true    -- Enables ox_lib notifications
Config.Debug = false           -- Enables verbose debug logging in client and server
Config.DefaultSlots = 50       -- Default stash slot count
Config.DefaultWeight = 1000000 -- Default stash weight

Config.Stashes = { -- Feel free to add as many props as you like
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

Config.DiscordLogging = {
    enabled = true, -- Master Discord logging switch

    StashesBotName = 'RS Stashes',
    StashesWebhook = 'https://discord.com/api/webhooks/YOUR_WEBHOOK_ID/YOUR_WEBHOOK_TOKEN',  -- Logs stash create, edit, delete
    
    ActivityBotName = 'RS Stash Activity',
    ActivityWebhook = 'https://discord.com/api/webhooks/YOUR_WEBHOOK_ID/YOUR_WEBHOOK_TOKEN', -- Logs stash activity

    
    botAvatar = '',
    embedColor = 3447003,
    footerText = 'RS Stashes'
}

local QBCore = exports['qb-core']:GetCoreObject()
local TABLE_NAME = 'rs_stashes'

local currentVersion = 'v1.0.0'
local repoName = 'rs-stashes' -- change per script

local TrackedStashes = {}
local QBStashSnapshots = {}
local OxHookRegistered = false

local function fetchLatestVersion(callback)
    local url = ('https://api.github.com/repos/RealisticScripts/%s/releases/latest'):format(repoName)

    local headers = {
        ['User-Agent'] = ('%s-version-check'):format(repoName),
        ['Accept'] = 'application/vnd.github+json'
    }

    PerformHttpRequest(url, function(statusCode, response, responseHeaders)
        if statusCode == 200 then
            local data = json.decode(response)
            if data and data.tag_name then
                callback(data.tag_name)
            else
                print(('[%s] Failed to parse latest release data'):format(repoName))
            end
        elseif statusCode == 403 then
            print(('[%s] GitHub API returned 403. Likely rate-limited.'):format(repoName))
            if response then
                print(('[%s] Response: %s'):format(repoName, response))
            end
        elseif statusCode == 404 then
            print(('[%s] Release endpoint not found. Check repo name or whether a release exists.'):format(repoName))
        else
            print(('[%s] HTTP request failed with status code: %s'):format(repoName, statusCode))
            if response then
                print(('[%s] Response: %s'):format(repoName, response))
            end
        end
    end, 'GET', '', headers)
end

local function checkForUpdates()
    fetchLatestVersion(function(latestVersion)
        if currentVersion ~= latestVersion then
            print(('[%s] A new version is available!'):format(repoName))
            print(('[%s] Current version: %s'):format(repoName, currentVersion))
            print(('[%s] Latest version: %s'):format(repoName, latestVersion))
            print(('[%s] Update here: https://github.com/RealisticScripts/%s'):format(repoName, repoName))
        else
            print(('[%s] Your script is up to date!'):format(repoName))
        end
    end)
end

CreateThread(function()
    Wait(math.random(5000, 20000)) -- stagger requests to reduce rate-limit hits
    checkForUpdates()
end)

local key = ('%s:%s'):format(repoName, math.random(100000, 999999))

local function DebugPrint(...)
    if not Config.Debug then return end
    print(('[RS Stashes][Server] %s'):format(table.concat({ ... }, ' ')))
end

local function resolveInventory()
    if Config.Inventory == 'ox' then
        return 'ox'
    end

    if Config.Inventory == 'qb' then
        return 'qb'
    end

    if GetResourceState('ox_inventory') == 'started' then
        return 'ox'
    end

    if GetResourceState('qb-inventory') == 'started' then
        return 'qb'
    end

    return nil
end

local function ensureTable()
    if not Config.AutoSQL then return end

    local query = ([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `loc` text NOT NULL,
            `name` text NOT NULL,
            `data` TEXT DEFAULT NULL,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
    ]]):format(TABLE_NAME)

    MySQL.query.await(query)
    DebugPrint('Ensured SQL table exists:', TABLE_NAME)
end

local function refreshTrackedStashes()
    TrackedStashes = {}

    local rows = MySQL.query.await(('SELECT `name` FROM `%s`'):format(TABLE_NAME), {}) or {}
    for i = 1, #rows do
        if rows[i].name and rows[i].name ~= '' then
            TrackedStashes[rows[i].name] = true
        end
    end

    DebugPrint('Tracked stash count refreshed to', tostring(#rows))
end

local function markTrackedStash(name)
    if name and name ~= '' then
        TrackedStashes[name] = true
    end
end

local function unmarkTrackedStash(name)
    if name and name ~= '' then
        TrackedStashes[name] = nil
        QBStashSnapshots[name] = nil
    end
end

CreateThread(function()
    ensureTable()
    refreshTrackedStashes()
end)

local function getIdentifier(source, identifierType)
    for _, identifier in ipairs(GetPlayerIdentifiers(source)) do
        if identifier:find(identifierType, 1, true) == 1 then
            return identifier
        end
    end

    return 'Not Found'
end

local function getPlayerLogFields(source)
    local player = QBCore.Functions.GetPlayer(source)
    local playerName = GetPlayerName(source) or 'Unknown'
    local charName = playerName
    local citizenid = 'Unknown'

    if player and player.PlayerData then
        local charinfo = player.PlayerData.charinfo or {}
        citizenid = player.PlayerData.citizenid or citizenid

        if charinfo.firstname and charinfo.lastname then
            charName = ('%s %s'):format(charinfo.firstname, charinfo.lastname)
        end
    end

    return {
        { name = 'Player', value = ('%s (ID: %s)'):format(charName, source), inline = true },
        { name = 'Account Name', value = playerName, inline = true },
        { name = 'Citizen ID', value = citizenid, inline = true },
        { name = 'License', value = getIdentifier(source, 'license:'), inline = false },
        { name = 'Discord', value = getIdentifier(source, 'discord:'), inline = false }
    }
end

local function appendField(fields, name, value, inline)
    local resolved = value

    if resolved == nil or resolved == '' then
        resolved = 'false'
    elseif type(resolved) == 'boolean' then
        resolved = resolved and 'true' or 'false'
    elseif type(resolved) == 'table' then
        resolved = json.encode(resolved)
    else
        resolved = tostring(resolved)
    end

    fields[#fields + 1] = {
        name = name,
        value = resolved,
        inline = inline == true
    }
end

local function notify(source, description, notifyType, title)
    TriggerClientEvent('rs-stashes:client:notify', source, title or 'RS Stashes', description, notifyType or 'inform')
end

local function decodeJson(value)
    if not value or value == '' then return nil end
    if type(value) == 'table' then return value end

    local ok, decoded = pcall(json.decode, value)
    if ok then
        return decoded
    end

    return nil
end

local function formatLocation(loc)
    local decoded = decodeJson(loc)
    if type(decoded) ~= 'table' then
        return tostring(loc or 'false')
    end

    local x = decoded.x and ('%.2f'):format(decoded.x) or '0.00'
    local y = decoded.y and ('%.2f'):format(decoded.y) or '0.00'
    local z = decoded.z and ('%.2f'):format(decoded.z) or '0.00'
    local h = decoded.h and ('%.2f'):format(decoded.h) or '0.00'
    return ('x: %s | y: %s | z: %s | h: %s'):format(x, y, z, h)
end

local function appendStashFields(fields, stashName, loc, stashData)
    stashData = decodeJson(stashData) or stashData or {}
    appendField(fields, 'Stash Name', stashName or 'false', true)
    appendField(fields, 'Location', formatLocation(loc), false)
    appendField(fields, 'Job', stashData.job or false, true)
    appendField(fields, 'Gang', stashData.gang or false, true)
    appendField(fields, 'Rank', stashData.rank or 0, true)
    appendField(fields, 'Item', stashData.item or false, true)
    appendField(fields, 'Slots', stashData.slots or Config.DefaultSlots, true)
    appendField(fields, 'Weight', stashData.weight or Config.DefaultWeight, true)
    appendField(fields, 'Password', stashData.password or false, true)
    appendField(fields, 'Citizen ID', stashData.citizenid or false, true)
    appendField(fields, 'Object', stashData.object or false, false)
end

local function sendDiscordLog(webhook, botName, action, description, extraFields)
    local discordConfig = Config.DiscordLogging

    if not discordConfig or not discordConfig.enabled then
        DebugPrint('Discord logging is disabled for action', action)
        return
    end

    if not webhook or webhook == '' then
        DebugPrint('Discord webhook skipped for action', action, 'because the webhook is blank')
        return
    end

    local embeds = {
        {
            title = ('%s | %s'):format(discordConfig.footerText or 'RS Stashes', action),
            description = description,
            color = discordConfig.embedColor or 3447003,
            fields = extraFields or {},
            footer = { text = discordConfig.footerText or 'RS Stashes' },
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
        }
    }

    DebugPrint('Sending Discord log', action, 'to', webhook, 'as', botName or 'RS Stashes')

    PerformHttpRequest(webhook, function(err, responseText, headers)
        DebugPrint('Discord response for', action, 'status =', tostring(err))
        if err ~= 204 and err ~= 200 then
            print(('[%s] Discord webhook returned status code %s'):format(repoName, err))
            if responseText and responseText ~= '' then
                print(('[%s] Discord webhook response: %s'):format(repoName, responseText))
            end
        end
    end, 'POST', json.encode({
        username = botName or 'RS Stashes',
        avatar_url = discordConfig.botAvatar or '',
        embeds = embeds
    }), { ['Content-Type'] = 'application/json' })
end

local function sendAdminDiscordLog(action, description, extraFields)
    local discordConfig = Config.DiscordLogging or {}
    sendDiscordLog(discordConfig.StashesWebhook, discordConfig.StashesBotName, action, description, extraFields)
end

local function sendTransactionDiscordLog(action, description, extraFields)
    local discordConfig = Config.DiscordLogging or {}
    sendDiscordLog(discordConfig.ActivityWebhook, discordConfig.ActivityBotName, action, description, extraFields)
end

local function buildTransactionFields(source, stashName, direction, itemData, amount, details)
    local fields = getPlayerLogFields(source)
    appendField(fields, 'Stash Name', stashName, true)
    appendField(fields, 'Direction', direction, true)

    if itemData then
        appendField(fields, 'Item Label', itemData.label or itemData.name or 'Unknown', true)
        appendField(fields, 'Item Name', itemData.name or 'unknown', true)
        appendField(fields, 'Amount', amount or itemData.amount or 0, true)
        if itemData.info and next(itemData.info) then
            appendField(fields, 'Metadata', itemData.info, false)
        end
    else
        appendField(fields, 'Amount', amount or 0, true)
    end

    if details then
        for _, field in ipairs(details) do
            appendField(fields, field.name, field.value, field.inline)
        end
    end

    return fields
end

local function loadQBStashSnapshot(stashName)
    if not stashName or stashName == '' then return end

    local row = MySQL.single.await('SELECT `items` FROM `inventories` WHERE `identifier` = ?', { stashName })
    local decoded = {}

    if row and row.items then
        decoded = decodeJson(row.items) or {}
    end

    QBStashSnapshots[stashName] = decoded
    DebugPrint('Loaded qb-inventory snapshot for stash', stashName)
end

local function ensureQBStashSnapshot(stashName)
    if not stashName or stashName == '' then return end
    if QBStashSnapshots[stashName] == nil then
        loadQBStashSnapshot(stashName)
    end
end

local function findItemBySlot(items, slot)
    if not items then return nil end
    slot = tonumber(slot)
    for _, item in pairs(items) do
        if tonumber(item.slot) == slot then
            return item
        end
    end
    return nil
end

local function cloneItem(item, amount, slot)
    if not item then return nil end
    local copy = {}
    for k, v in pairs(item) do
        copy[k] = v
    end
    if amount ~= nil then copy.amount = amount end
    if slot ~= nil then copy.slot = slot end
    return copy
end

local function getPlayerItemsByInventoryId(inventoryId, src)
    if inventoryId == 'player' then
        local player = QBCore.Functions.GetPlayer(src)
        return player and player.PlayerData and player.PlayerData.items or {}
    end

    if type(inventoryId) == 'string' and inventoryId:find('otherplayer%-') then
        local targetId = tonumber(inventoryId:match('otherplayer%-(.+)'))
        local targetPlayer = QBCore.Functions.GetPlayer(targetId)
        return targetPlayer and targetPlayer.PlayerData and targetPlayer.PlayerData.items or {}
    end

    return {}
end

local function getQBInventoryItem(inventoryId, src, slot)
    if type(inventoryId) == 'string' and TrackedStashes[inventoryId] then
        ensureQBStashSnapshot(inventoryId)
        return findItemBySlot(QBStashSnapshots[inventoryId], slot)
    end

    return findItemBySlot(getPlayerItemsByInventoryId(inventoryId, src), slot)
end

local function getQBLiveInventoryItems(inventoryId)
    if not inventoryId or inventoryId == '' then return {} end

    local ok, inventory = pcall(function()
        return exports['qb-inventory']:GetInventory(inventoryId)
    end)

    if not ok or not inventory then
        return {}
    end

    return inventory.items or {}
end

local function getQBLiveStashItem(stashName, slot)
    return findItemBySlot(getQBLiveInventoryItems(stashName), slot)
end

local function syncQBStashSnapshotFromLive(stashName)
    if not stashName or stashName == '' then return end
    QBStashSnapshots[stashName] = getQBLiveInventoryItems(stashName)
end

local function setSnapshotItem(stashName, item, slot, amount)
    ensureQBStashSnapshot(stashName)
    local snapshot = QBStashSnapshots[stashName] or {}
    QBStashSnapshots[stashName] = snapshot

    local replaced = false
    for index, entry in pairs(snapshot) do
        if tonumber(entry.slot) == tonumber(slot) then
            snapshot[index] = cloneItem(item, amount, slot)
            replaced = true
            break
        end
    end

    if not replaced then
        snapshot[#snapshot + 1] = cloneItem(item, amount, slot)
    end
end

local function adjustSnapshotItem(stashName, slot, delta)
    ensureQBStashSnapshot(stashName)
    local snapshot = QBStashSnapshots[stashName] or {}
    QBStashSnapshots[stashName] = snapshot

    for index, entry in pairs(snapshot) do
        if tonumber(entry.slot) == tonumber(slot) then
            local newAmount = (tonumber(entry.amount) or 0) + delta
            if newAmount > 0 then
                entry.amount = newAmount
            else
                table.remove(snapshot, index)
            end
            return
        end
    end
end

local function getOxInventoryId(inventory)
    if type(inventory) == 'table' then
        return inventory.id or inventory.name or inventory.label or inventory.owner
    end

    return inventory
end

local function getOxItemData(slotData)
    if type(slotData) ~= 'table' then return nil end
    return {
        name = slotData.name,
        label = slotData.label,
        amount = slotData.count or slotData.amount or 0,
        info = slotData.metadata or slotData.info or {}
    }
end

local function handleOxTransactionLog(payload)
    local fromId = getOxInventoryId(payload.fromInventory)
    local toId = getOxInventoryId(payload.toInventory)
    local fromTracked = payload.fromType == 'stash' and type(fromId) == 'string' and TrackedStashes[fromId] == true
    local toTracked = payload.toType == 'stash' and type(toId) == 'string' and TrackedStashes[toId] == true

    if not fromTracked and not toTracked then return end

    local fromItem = getOxItemData(payload.fromSlot)
    local toItem = getOxItemData(payload.toSlot)
    local movedCount = payload.count or (fromItem and fromItem.amount) or 0

    if fromTracked and not toTracked then
        if payload.action == 'swap' and toItem then
            local details = {
                { name = 'Swapped With', value = toItem.label or toItem.name or 'Unknown', inline = true },
                { name = 'Swapped Amount', value = toItem.amount or 0, inline = true }
            }
            sendTransactionDiscordLog('Stash Transaction', ('%s swapped an item out of stash **%s**.'):format(GetPlayerName(payload.source) or 'Unknown', fromId), buildTransactionFields(payload.source, fromId, 'Swap Out', fromItem, fromItem and fromItem.amount or movedCount, details))
            return
        end

        sendTransactionDiscordLog('Stash Transaction', ('%s withdrew items from stash **%s**.'):format(GetPlayerName(payload.source) or 'Unknown', fromId), buildTransactionFields(payload.source, fromId, 'Withdraw', fromItem, movedCount))
        return
    end

    if toTracked and not fromTracked then
        if payload.action == 'swap' and toItem then
            local details = {
                { name = 'Swapped Out', value = toItem.label or toItem.name or 'Unknown', inline = true },
                { name = 'Swapped Out Amount', value = toItem.amount or 0, inline = true }
            }
            sendTransactionDiscordLog('Stash Transaction', ('%s swapped an item into stash **%s**.'):format(GetPlayerName(payload.source) or 'Unknown', toId), buildTransactionFields(payload.source, toId, 'Swap In', fromItem, fromItem and fromItem.amount or movedCount, details))
            return
        end

        sendTransactionDiscordLog('Stash Transaction', ('%s deposited items into stash **%s**.'):format(GetPlayerName(payload.source) or 'Unknown', toId), buildTransactionFields(payload.source, toId, 'Deposit', fromItem, movedCount))
        return
    end

    local details = { { name = 'To Stash', value = tostring(toId), inline = true } }
    sendTransactionDiscordLog('Stash Transaction', ('%s moved items between tracked stashes.'):format(GetPlayerName(payload.source) or 'Unknown'), buildTransactionFields(payload.source, fromId, 'Transfer', fromItem, movedCount, details))
end

local function registerOxHooks()
    if OxHookRegistered then return end
    if resolveInventory() ~= 'ox' then return end
    if GetResourceState('ox_inventory') ~= 'started' then return end

    exports.ox_inventory:registerHook('swapItems', function(payload)
        handleOxTransactionLog(payload)
    end)

    OxHookRegistered = true
    DebugPrint('Registered ox_inventory transaction logging hook')
end

CreateThread(function()
    Wait(1000)
    registerOxHooks()
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Wait(1000)
    registerOxHooks()
    refreshTrackedStashes()
end)

local function handleQBTransactionLog(src, fromInventory, toInventory, fromSlot, toSlot, fromAmount, toAmount)
    local fromTracked = type(fromInventory) == 'string' and TrackedStashes[fromInventory] == true
    local toTracked = type(toInventory) == 'string' and TrackedStashes[toInventory] == true

    DebugPrint('QB activity event', 'src=', tostring(src), 'from=', tostring(fromInventory), 'to=', tostring(toInventory), 'fromSlot=', tostring(fromSlot), 'toSlot=', tostring(toSlot), 'fromAmount=', tostring(fromAmount), 'toAmount=', tostring(toAmount), 'fromTracked=', tostring(fromTracked), 'toTracked=', tostring(toTracked))

    if not fromTracked and not toTracked then
        DebugPrint('QB activity ignored because neither inventory is a tracked stash')
        return
    end

    fromSlot = tonumber(fromSlot)
    toSlot = tonumber(toSlot)
    fromAmount = tonumber(fromAmount) or 0
    toAmount = tonumber(toAmount) or 0

    local destinationItem = getQBInventoryItem(toInventory, src, toSlot)
    local sourceItem = getQBInventoryItem(fromInventory, src, fromSlot)
    local loggedItem = destinationItem or sourceItem
    local movedAmount = math.max(toAmount, fromAmount, 0)

    if not loggedItem then
        DebugPrint('QB activity could not resolve an item after move. Retrying from live stash state.')
        if toTracked then
            loggedItem = getQBLiveStashItem(toInventory, toSlot)
        elseif fromTracked then
            loggedItem = getQBLiveStashItem(fromInventory, fromSlot)
        end
    end

    if not loggedItem then
        DebugPrint('QB activity logging aborted because no item data could be resolved')
        return
    end

    if toTracked and not fromTracked then
        sendTransactionDiscordLog('Stash Activity', ('%s added an item to stash **%s**.'):format(GetPlayerName(src) or 'Unknown', toInventory), buildTransactionFields(src, toInventory, 'Added', loggedItem, movedAmount, {
            { name = 'From Inventory', value = tostring(fromInventory), inline = true },
            { name = 'To Slot', value = tostring(toSlot), inline = true }
        }))

        syncQBStashSnapshotFromLive(toInventory)
        return
    end

    if fromTracked and not toTracked then
        sendTransactionDiscordLog('Stash Activity', ('%s removed an item from stash **%s**.'):format(GetPlayerName(src) or 'Unknown', fromInventory), buildTransactionFields(src, fromInventory, 'Removed', loggedItem, movedAmount, {
            { name = 'To Inventory', value = tostring(toInventory), inline = true },
            { name = 'From Slot', value = tostring(fromSlot), inline = true }
        }))

        syncQBStashSnapshotFromLive(fromInventory)
        return
    end

    sendTransactionDiscordLog('Stash Activity', ('%s moved an item between stashes.'):format(GetPlayerName(src) or 'Unknown'), buildTransactionFields(src, fromInventory, 'Moved', loggedItem, movedAmount, {
        { name = 'To Stash', value = tostring(toInventory), inline = true },
        { name = 'From Slot', value = tostring(fromSlot), inline = true },
        { name = 'To Slot', value = tostring(toSlot), inline = true }
    }))

    syncQBStashSnapshotFromLive(fromInventory)
    syncQBStashSnapshotFromLive(toInventory)
end

RegisterNetEvent('qb-inventory:server:SetInventoryData', function(fromInventory, toInventory, fromSlot, toSlot, fromAmount, toAmount)
    if resolveInventory() ~= 'qb' then return end
    if not Config.DiscordLogging or not Config.DiscordLogging.enabled then return end
    if not fromInventory or not toInventory or not fromSlot or not toSlot or not fromAmount or not toAmount then return end

    local src = source
    DebugPrint('Received qb-inventory net event for activity logging from source', tostring(src))
    SetTimeout(50, function()
        handleQBTransactionLog(src, fromInventory, toInventory, fromSlot, toSlot, fromAmount, toAmount)
    end)
end)


lib.addCommand('teststashactivity', {
    help = 'Test Stash Activity Discord Webhook',
    restricted = 'group.admin',
}, function(source, args, raw)
    DebugPrint('/teststashactivity used by source', tostring(source))
    sendTransactionDiscordLog('Stash Activity', 'Manual test message for the stash activity webhook.', getPlayerLogFields(source))
    notify(source, 'Stash activity webhook test sent.', 'success')
end)

lib.addCommand('newstash', {
    help = 'Make A New Stash',
    restricted = 'group.admin',
}, function(source, args, raw)
    local send = lib.callback.await('rs-stashes:client:makeNew', source, key)
    if not send then return end

    DebugPrint('/newstash used by source', tostring(source))
    if Config.DiscordLogging and Config.DiscordLogging.enabled then
        sendAdminDiscordLog('Command Used', '/newstash was used.', getPlayerLogFields(source))
    end
end)

RegisterServerEvent('rs-stashes:server:OpenStash', function(name, weight, slots)
    local src = source
    local inventory = resolveInventory()
    local data = { label = name, maxweight = weight, slots = slots }

    DebugPrint('OpenStash called for', name, 'with inventory =', inventory or 'nil')

    if inventory == 'qb' then
        if TrackedStashes[name] then
            loadQBStashSnapshot(name)
        end
        exports['qb-inventory']:OpenInventory(src, name, data)
        return
    end

    print('^1[qb-inventory] is required when Config.Inventory resolves to qb.^0')
    notify(src, 'qb-inventory is required when Config.Inventory resolves to qb.', 'error')
end)

RegisterServerEvent('rs-stashes:server:makenew', function(loc, name, data)
    local src = source

    if not IsPlayerAceAllowed(src, 'command') then
        notify(src, 'You do not have permission to create stashes.', 'error')
        sendAdminDiscordLog('Unauthorized Attempt', 'A player tried to create a stash without permission.', getPlayerLogFields(src))
        return false
    end

    DebugPrint('Creating stash', tostring(name))
    if Config.Debug then
        DebugPrint('Create SQL payload', tostring(data))
    end

    MySQL.insert.await(('INSERT INTO `%s` (loc, name, data) VALUES (?, ?, ?)'):format(TABLE_NAME), { loc, name, data })
    markTrackedStash(name)
    TriggerClientEvent('rs-stashes:client:makenew', -1)
    notify(src, ('Stash "%s" created successfully.'):format(name), 'success')

    local fields = getPlayerLogFields(src)
    appendStashFields(fields, name, loc, data)
    sendAdminDiscordLog('Stash Created', ('Stash **%s** was created.'):format(name), fields)
end)

lib.callback.register('rs-stashes:server:GetStashes', function(source)
    local result = MySQL.query.await(('SELECT * FROM `%s`'):format(TABLE_NAME), {})

    if not result or not result[1] then
        DebugPrint('No stashes found in table', TABLE_NAME)
        return false
    end

    local inventory = resolveInventory()
    DebugPrint('GetStashes returned', tostring(#result), 'records with inventory =', inventory or 'nil')

    if inventory == 'ox' then
        for i = 1, #result do
            local data = json.decode(result[i].data)
            exports.ox_inventory:RegisterStash(result[i].name, result[i].name, data['slots'], data['weight'])
        end
    end

    return result
end)

lib.callback.register('rs-stashes:server:GetKeys', function(source)
    if not IsPlayerAceAllowed(source, 'command') then return false end
    return key
end)

lib.addCommand('editstash', {
    help = 'Edit Stash Data',
    restricted = 'group.admin',
}, function(source, args, raw)
    if not IsPlayerAceAllowed(source, 'command') then return false end

    DebugPrint('/editstash used by source', tostring(source))
    if Config.DiscordLogging and Config.DiscordLogging.enabled then
        sendAdminDiscordLog('Command Used', '/editstash was used.', getPlayerLogFields(source))
    end
    local data = MySQL.query.await(('SELECT * FROM `%s`'):format(TABLE_NAME))
    lib.callback.await('rs-stashes:client:edit', source, data)
end)

lib.addCommand('deletestash', {
    help = 'Delete A Stash',
    restricted = 'group.admin',
}, function(source, args, raw)
    if not IsPlayerAceAllowed(source, 'command') then return false end

    DebugPrint('/deletestash used by source', tostring(source))
    if Config.DiscordLogging and Config.DiscordLogging.enabled then
        sendAdminDiscordLog('Command Used', '/deletestash was used.', getPlayerLogFields(source))
    end
    local data = MySQL.query.await(('SELECT * FROM `%s`'):format(TABLE_NAME))
    lib.callback.await('rs-stashes:client:deleteSelectedStash', source, data)
end)

RegisterServerEvent('rs-stashes:server:edit', function(new)
    local src = source

    if not IsPlayerAceAllowed(src, 'command') then
        notify(src, 'You do not have permission to edit stashes.', 'error')
        sendAdminDiscordLog('Unauthorized Attempt', 'A player tried to edit a stash without permission.', getPlayerLogFields(src))
        return false
    end

    if not new or not new.name or not new.data then
        DebugPrint('Edit event received malformed payload from source', tostring(src))
        return false
    end

    DebugPrint('Updating stash', tostring(new.name))
    if Config.Debug then
        DebugPrint('Edit SQL payload', tostring(new.data))
    end

    local existing = MySQL.single.await(('SELECT `loc` FROM `%s` WHERE `name` = ?'):format(TABLE_NAME), { new.name })
    MySQL.update.await(('UPDATE `%s` SET data = ? WHERE name = ?'):format(TABLE_NAME), { new.data, new.name })
    TriggerClientEvent('rs-stashes:client:makenew', -1)
    notify(src, ('Stash "%s" updated successfully.'):format(new.name), 'success')

    local fields = getPlayerLogFields(src)
    appendStashFields(fields, new.name, existing and existing.loc or nil, new.data)
    sendAdminDiscordLog('Stash Updated', ('Stash **%s** was updated.'):format(new.name), fields)
end)

RegisterServerEvent('rs-stashes:server:deleteStash', function(name)
    local src = source

    if not IsPlayerAceAllowed(src, 'command') then
        notify(src, 'You do not have permission to delete stashes.', 'error')
        sendAdminDiscordLog('Unauthorized Attempt', 'A player tried to delete a stash without permission.', getPlayerLogFields(src))
        return false
    end

    local existing = MySQL.single.await(('SELECT `loc`, `data` FROM `%s` WHERE `name` = ?'):format(TABLE_NAME), { name })

    DebugPrint('Deleting stash', tostring(name))
    MySQL.query.await(('DELETE FROM `%s` WHERE name = ?'):format(TABLE_NAME), { name })
    unmarkTrackedStash(name)
    TriggerClientEvent('rs-stashes:client:makenew', -1)
    notify(src, ('Stash "%s" deleted successfully.'):format(name), 'success')

    local fields = getPlayerLogFields(src)
    appendStashFields(fields, name, existing and existing.loc or nil, existing and existing.data or nil)
    sendAdminDiscordLog('Stash Deleted', ('Stash **%s** was deleted.'):format(name), fields)
end)

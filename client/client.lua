local QBCore = exports['qb-core']:GetCoreObject()
local objectStash = {}
local zoneStash = {}

local function DebugPrint(...)
    if not Config.Debug then return end
    print(('[RS Stashes][Client] %s'):format(table.concat({ ... }, ' ')))
end

local function clearTargets()
    for _, zoneName in ipairs(zoneStash) do
        RemoveZone(zoneName)
    end

    zoneStash = {}

    for _, stashObject in ipairs(objectStash) do
        if DoesEntityExist(stashObject.object) then
            DeleteEntity(stashObject.object)
        end
    end

    objectStash = {}
end

local function normalizeInputValue(value)
    if value == '' or value == 'false' then
        return false
    end

    return value
end


local function formatLocationVector4(loc)
    local decoded = loc

    if type(decoded) == 'string' then
        local ok, parsed = pcall(json.decode, decoded)
        if ok then
            decoded = parsed
        end
    end

    if type(decoded) ~= 'table' then
        return tostring(loc or 'vector4(0.0, 0.0, 0.0, 0.0)')
    end

    local x = tonumber(decoded.x) or 0.0
    local y = tonumber(decoded.y) or 0.0
    local z = tonumber(decoded.z) or 0.0
    local h = tonumber(decoded.h) or 0.0

    return ('vector4(%.2f, %.2f, %.2f, %.2f)'):format(x, y, z, h)
end

lib.callback.register('rs-stashes:client:makeNew', function(key)
    local keys = lib.callback.await('rs-stashes:server:GetKeys', false)
    if key ~= keys then
        DebugPrint('Key validation failed for makeNew callback')
        return true
    end

    local stashmake, heading, object = StartRay()
    if not stashmake then
        DebugPrint('Stash creation cancelled before placement was completed')
        return true
    end

    local input = lib.inputDialog('Stash Maker', {
        { type = 'input', label = 'name', description = 'Name Of Stash', required = true },
        { type = 'input', label = 'job', description = 'Job Or Blank' },
        { type = 'input', label = 'gang', description = 'Gang Or Blank' },
        { type = 'number', label = 'rank', description = 'Rank Or Blank', default = 0, required = true },
        { type = 'input', label = 'item', description = 'Item or Blank' },
        { type = 'number', label = 'Slot Size', description = 'Slot Size or Blank', default = Config.DefaultSlots, required = true },
        { type = 'number', label = 'Weight', description = 'Weight Size or Blank', default = Config.DefaultWeight, required = true },
        { type = 'input', label = 'Password', description = 'Password Or Blank' },
        { type = 'input', label = 'Citizen ID', description = 'Citizen ID or Blank' },
    })

    if not input then
        DebugPrint('Stash creation cancelled at input dialog')
        return true
    end

    for i = 1, #input do
        input[i] = normalizeInputValue(input[i])
    end

    local loc = json.encode({
        x = math.ceil(stashmake.x * 100 + 0.1) / 100,
        y = math.ceil(stashmake.y * 100 + 0.1) / 100,
        z = math.ceil(stashmake.z * 100 + 0.1) / 100,
        h = heading or nil
    })

    local data = {
        job = input[2],
        gang = input[3],
        rank = input[4],
        item = input[5],
        slots = input[6],
        weight = input[7],
        password = input[8],
        citizenid = input[9],
        object = object,
    }

    DebugPrint('Creating stash', tostring(input[1]))
    if Config.Debug then
        DebugPrint('Create payload', json.encode(data))
    end

    TriggerServerEvent('rs-stashes:server:makenew', loc, input[1], json.encode(data))
    return true
end)

local function CreateTargets()
    local prints = lib.callback.await('rs-stashes:server:GetStashes')
    if type(prints) ~= 'table' then
        DebugPrint('GetStashes did not return a table')
        clearTargets()
        return
    end

    clearTargets()
    DebugPrint('Refreshing targets for', tostring(#prints), 'stashes')

    for i = 1, #prints do
        local v = prints[i]
        local name = v.name
        local loc = json.decode(v.loc)
        local data = json.decode(v.data)
        local options = {
            name = name,
            label = 'Open Stash',
            action = function()
                OpenStash(name, data['weight'], data['slots'], data['password'])
            end,
            canInteract = function()
                return check(data)
            end
        }

        if data['object'] ~= false then
            lib.requestModel(data['object'])
            local obj = CreateObject(data['object'], loc.x, loc.y, loc.z, false, false, false)
            objectStash[#objectStash + 1] = {
                model = data['object'],
                object = obj,
                name = v.name,
                loc = loc,
            }
            SetEntityHeading(obj, loc.h or 0.0)
            FreezeEntityPosition(obj, true)
            AddEntityTarg(obj, options)
        else
            local zoneName = 'rsstashes' .. v.name
            zoneStash[#zoneStash + 1] = zoneName
            AddBoxZone(zoneName, loc, options)
        end
    end
end

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    clearTargets()
end)

RegisterNetEvent('rs-stashes:client:makenew', function()
    CreateTargets()
end)

CreateThread(function()
    CreateTargets()
end)

lib.callback.register('rs-stashes:client:edit', function(data)
    local info = {}

    for _, v in pairs(data) do
        info[#info + 1] = {
            title = v.name,
            description = 'Location: ' .. formatLocationVector4(v.loc),
            onSelect = function()
                local stashData = json.decode(v.data)
                local input = lib.inputDialog('Update: ' .. v.name, {
                    { type = 'input', label = 'job', description = 'Add Job Or Leave False', required = true, placeholder = stashData['job'], default = stashData['job'] },
                    { type = 'input', label = 'gang', description = 'Add Gang Or Leave False', required = true, placeholder = stashData['gang'], default = stashData['gang'] },
                    { type = 'number', label = 'rank', description = 'Add Rank Or Leave 0', required = true, placeholder = stashData['rank'], default = stashData['rank'] },
                    { type = 'input', label = 'item', description = 'Item or false', required = true, placeholder = stashData['item'], default = stashData['item'] },
                    { type = 'number', label = 'Slot Size', description = 'Slot Size or Blank', required = true, placeholder = stashData['slots'], default = stashData['slots'] },
                    { type = 'number', label = 'Weight', description = 'Weight Size or Blank', required = true, placeholder = stashData['weight'], default = stashData['weight'] },
                    { type = 'input', label = 'Password', description = 'Password Or Blank', required = true, placeholder = stashData['password'], default = stashData['password'] },
                    { type = 'input', label = 'Citizen ID', description = 'Citizen ID or Blank', required = true, placeholder = stashData['citizenid'], default = stashData['citizenid'] },
                })

                if not input then
                    DebugPrint('Edit cancelled for stash', v.name)
                    return
                end

                for i = 1, #input do
                    input[i] = normalizeInputValue(input[i])
                end

                local payload = {
                    id = v.id,
                    name = v.name,
                    data = json.encode({
                        job = input[1],
                        gang = input[2],
                        rank = input[3],
                        item = input[4],
                        weight = input[6],
                        slots = input[5],
                        password = input[7],
                        citizenid = input[8],
                        object = stashData['object']
                    })
                }

                DebugPrint('Updating stash', v.name)
                if Config.Debug then
                    DebugPrint('Edit payload', payload.data)
                end

                TriggerServerEvent('rs-stashes:server:edit', payload)
            end
        }
    end

    lib.registerContext({
        id = 'rs-stashes',
        title = 'Edit Stash',
        options = info
    })
    lib.showContext('rs-stashes')
end)

lib.callback.register('rs-stashes:client:deleteSelectedStash', function(data)
    local stashOptions = {}

    for _, stash in ipairs(data) do
        stashOptions[#stashOptions + 1] = {
            title = stash.name,
            description = 'Location: ' .. formatLocationVector4(stash.loc),
            onSelect = function()
                DebugPrint('Deleting stash', stash.name)
                TriggerServerEvent('rs-stashes:server:deleteStash', stash.name)
            end
        }
    end

    lib.registerContext({
        id = 'delete_stash_menu',
        title = 'Delete Stash',
        options = stashOptions
    })
    lib.showContext('delete_stash_menu')
end)

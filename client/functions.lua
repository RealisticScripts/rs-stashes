local QBCore = exports['qb-core']:GetCoreObject()

local function DebugPrint(...)
    if not Config.Debug then return end
    print(('[RS Stashes][Client] %s'):format(table.concat({ ... }, ' ')))
end

local function Notify(description, notifyType, title)
    if not Config.Notifications then return end

    lib.notify({
        title = title or 'RS Stashes',
        description = description,
        type = notifyType or 'inform'
    })
end

RegisterNetEvent('rs-stashes:client:notify', function(data, description, notifyType)
    if type(data) == 'table' then
        Notify(data.description or data.message or 'Notification', data.type, data.title)
        return
    end

    if type(data) == 'string' and description == nil then
        Notify(data)
        return
    end

    Notify(description or 'Notification', notifyType, data)
end)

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

local function resolveTarget()
    if Config.Target == 'ox' then
        return 'ox'
    end

    if Config.Target == 'qb' then
        return 'qb'
    end

    if GetResourceState('ox_target') == 'started' then
        return 'ox'
    end

    if GetResourceState('qb-target') == 'started' then
        return 'qb'
    end

    return nil
end

local function openInventory(name, weight, slots)
    local inventory = resolveInventory()
    DebugPrint('Opening stash', name, 'with inventory =', inventory or 'nil')

    if inventory == 'ox' then
        exports.ox_inventory:openInventory('stash', { id = name })
        return
    end

    if inventory == 'qb' then
        TriggerServerEvent('rs-stashes:server:OpenStash', name, weight, slots)
        return
    end

    DebugPrint('No supported inventory resource is running')
    Notify('No supported inventory resource is running.', 'error')
end

function OpenStash(name, weight, slots, password)
    if password then
        local input = lib.inputDialog('Password', {
            { type = 'input', label = 'Password', description = 'What Is The Password', required = true },
        })

        if not input then
            DebugPrint('Password prompt cancelled for stash', name)
            Notify('Password entry cancelled.', 'inform')
            return
        end

        if password == input[1] then
            openInventory(name, weight, slots)
            return
        end

        DebugPrint('Incorrect password entered for stash', name)
        Notify('Incorrect password.', 'error')
        return
    end

    openInventory(name, weight, slots)
end

function StartRay()
    local run = true
    local input = lib.inputDialog('Object Or Location', {
        {
            type = 'select',
            label = 'Type Of Stash',
            options = {
                { value = true, label = 'Object' },
                { value = false, label = 'Location' }
            }
        },
    })

    if not input then
        DebugPrint('StartRay cancelled at object/location selection')
        return nil
    end

    if input[1] then
        local objects = {}
        for _, stashObject in pairs(Config.Stashes) do
            objects[#objects + 1] = {
                value = stashObject.value,
                label = stashObject.label
            }
        end

        local objectchoice = lib.inputDialog('Object Or Location', {
            { type = 'select', label = 'What Object', options = objects, searchable = true }
        })

        if not objectchoice or not objectchoice[1] then
            DebugPrint('StartRay cancelled at object selection')
            return nil
        end

        local heading = 180.0
        local created = false
        local obj = objectchoice[1]
        local coord = GetEntityCoords(PlayerPedId())
        lib.requestModel(obj, 30000)
        local entity = CreateObject(obj, coord.x, coord.y, coord.z, false, false)

        repeat
            local hit, entityHit, endCoords = lib.raycast.cam(511, 4, 10)
            if not created then
                created = true
                lib.showTextUI('[E] To Place  \n  [DEL] To Cancel  \n  [<-] To Move Left  \n  [->] To Move Right')
            else
                SetEntityCoords(entity, endCoords.x, endCoords.y, endCoords.z)
                SetEntityHeading(entity, heading)
                SetEntityCollision(entity, false, false)
                SetEntityAlpha(entity, 100)
            end

            if IsControlPressed(0, 174) then
                heading = heading - 2
            end

            if IsControlPressed(0, 175) then
                heading = heading + 2
            end

            if IsControlPressed(0, 38) then
                lib.hideTextUI()
                run = false
                DeleteEntity(entity)
                return endCoords, heading, obj
            end

            if IsControlPressed(0, 178) then
                lib.hideTextUI()
                run = false
                DeleteEntity(entity)
                return nil
            end

            Wait(1)
        until run == false
    else
        repeat
            local hit, entityHit, endCoords = lib.raycast.cam(511, 4, 10)
            lib.showTextUI('Raycast Coords:  \n X:  ' ..
                math.floor(endCoords.x * 100) / 100 .. ',  \n Y:  ' .. math.floor(endCoords.y * 100) / 100 .. ',  \n Z:  ' ..
                math.floor(endCoords.z * 100) / 100 .. '  \n[E] to copy  \n[DEL] to cancel')
            DrawMarker(28, endCoords.x, endCoords.y, endCoords.z, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.1, 0.1, 0.1, 255, 255,
                255, 255, false, true, 2, nil, nil, false, false)

            if IsControlPressed(0, 38) then
                lib.hideTextUI()
                run = false
                return endCoords, nil, false
            end

            if IsControlPressed(0, 178) then
                lib.hideTextUI()
                run = false
                return nil
            end

            Wait(1)
        until run == false
    end
end

function AddBoxZone(name, coords, options)
    local target = resolveTarget()
    DebugPrint('Adding box zone', name, 'with target =', target or 'nil')

    if target == 'ox' then
        exports.ox_target:addBoxZone({
            name = name,
            coords = vector3(coords.x, coords.y, coords.z - 1),
            size = vec3(1, 1, 1),
            options = {
                {
                    label = options.label,
                    event = options.event or nil,
                    onSelect = options.action or nil,
                    canInteract = options.canInteract,
                }
            }
        })
        return
    end

    if target == 'qb' then
        exports['qb-target']:AddBoxZone(name, coords, 1.0, 1.0, {
            name = name,
            heading = 156.0,
            minZ = coords.z - 1,
            maxZ = coords.z + 1,
        }, {
            options = {
                {
                    label = options.label,
                    event = options.event or nil,
                    action = options.action or nil,
                    canInteract = options.canInteract,
                }
            },
            distance = 1.5
        })
        return
    end

    DebugPrint('No supported target resource is running')
end

function AddEntityTarg(entity, options)
    local target = resolveTarget()
    DebugPrint('Adding entity target with target =', target or 'nil')

    if target == 'ox' then
        exports.ox_target:addLocalEntity(entity, {
            label = options.label,
            event = options.event or nil,
            onSelect = options.action or nil,
            canInteract = options.canInteract
        })
        return
    end

    if target == 'qb' then
        exports['qb-target']:AddTargetEntity(entity, {
            options = {
                {
                    icon = options.icon,
                    label = options.label,
                    event = options.event or nil,
                    action = options.action or nil,
                    canInteract = options.canInteract,
                }
            },
            distance = 2.5
        })
        return
    end

    DebugPrint('No supported target resource is running')
end

function RemoveZone(name)
    local target = resolveTarget()

    if target == 'ox' then
        exports.ox_target:removeZone(name)
        return
    end

    if target == 'qb' then
        exports['qb-target']:RemoveZone(name)
    end
end

function check(data)
    local playerData = QBCore.Functions.GetPlayerData()

    local hasJob = (data['job'] == false) or (playerData.job.name == data['job'] and playerData.job.grade.level >= data['rank'])
    local hasGang = (data['gang'] == false) or (playerData.gang.name == data['gang'] and playerData.gang.grade.level >= data['rank'])
    local hasCitizenId = (data['citizenid'] == false) or (data['citizenid'] == playerData.citizenid)
    local hasItem = (data['item'] == false) or QBCore.Functions.HasItem(data['item'])

    local allowed = hasJob and hasGang and hasCitizenId and hasItem

    if Config.Debug then
        DebugPrint('Access check job=', tostring(hasJob), 'gang=', tostring(hasGang), 'citizenid=', tostring(hasCitizenId), 'item=', tostring(hasItem), 'allowed=', tostring(allowed))
    end

    return allowed
end

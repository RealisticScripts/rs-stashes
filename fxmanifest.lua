fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Realistic Scripts'
name 'RS Stashes'
description 'A stash resource for QBCore with ox/qb inventory and target support.'
version 'v1.0.0'
repository 'https://github.com/RealisticScripts/rs-stashes'
license 'MIT'

dependency 'ox_lib'

shared_scripts {
    'config.lua',
    '@ox_lib/init.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/server.lua',
}

client_scripts {
    'client/functions.lua',
    'client/client.lua',
}

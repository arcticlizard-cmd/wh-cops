fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Whops'
description 'WH-Cops: Enhances native NPC policing in GTA V'
version '2.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'utils/utils_notify.lua',
    'utils/*.lua'
}

client_scripts {
    'client/reporting.lua',
    'client/cl_main.lua',
    'client/weapon_detection.lua',
    'client/attemptcuff.lua',
    'client/arrested.lua',
    'client/cl_stolenveh.lua',
    'client/police_driving.lua',
    'client/cl_policeveh.lua',
    'client/bolo.lua'
}

server_scripts {
    'server/sv_main.lua',
    'server/sv_bolo.lua'
}

dependencies {
    'qbx_core',
    'ox_lib'
}
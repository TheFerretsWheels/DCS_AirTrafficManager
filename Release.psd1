# The installer and release builder share this exact payload.
@{
    Candidate = '1.0'
    Runtime = 'R1.0'
    Frozen = @{
        'Scripts\AirTraffic.lua' = '8b71fe4c16e1abe73640ffeb4bbe32c6f4f6642202deb88a85aa36898ce7f20a'
        'Scripts\AirTrafficData.Lua' = '79ea01bd6e8d1df46fd253d5a67818d933c15b62da4dc6756cce21dc85f984e3'
    }
    Files = @(
        'Images\traffic.png'
        'Images\traffic_active.png'
        'Scripts\AirTraffic.lua'
        'Scripts\AirTrafficData.Lua'
        'aircraft.lua'
        'airports.lua'
        'compatibility.lua'
        'configuration.lua'
        'init.lua'
        'menu.lua'
        'panels\advanced.lua'
        'panels\aircraft.lua'
        'panels\airports.lua'
        'panels\comms.lua'
        'panels\flights.lua'
        'panels\general.lua'
        'panels\review.lua'
        'panels\zones.lua'
        'persistence.lua'
        'radioAudio.lua'
        'runtime.lua'
        'ui.lua'
        'units.lua'
        'validation.lua'
        'window.lua'
        'zones.lua'
    )
}

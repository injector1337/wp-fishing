local QBCore = nil
local eventNames, rateLimit = {}, {}
local failCount, cooldownUntil = 0, 0
local pedSpawned, targetAdded, isFishing, cancelFishing = false, false, false, false
local fisherPed = nil
local fishingRodProp = nil
local lastPlayerData = nil

_G.failCount = 0

Citizen.CreateThread(function()
    while not Config do
        Wait(100)
    end
    QBCore = exports['qb-core']:GetCoreObject()
end)


Citizen.CreateThread(function()
    while true do
        Citizen.Wait(0)
        
        if isFishing and not cancelFishing then
            if IsControlJustPressed(0, 38) then 
                CancelFishing()
            end
        else
            Citizen.Wait(500) 
        end
    end
end)

AddEventHandler('onClientResourceStart', function(res)
    if res == GetCurrentResourceName() then
        if not Config then
            return
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then
        SetNuiFocus(false, false)
        SendNUIMessage({action = 'hideUI'})
        SendNUIMessage({action = 'hideMinigame'})
    end
end)

local FISHING_CONTROLS = {
    21, 22, 24, 25, 23, 32, 33, 34, 35, 44, 45, 140, 142, 263, 264, 257, 41
}

Citizen.CreateThread(function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function GetEventName(name)
    if Config.EventObfuscate and Config.EventNames and Config.EventNames[name] then
        return Config.EventNames[name]
    else
        return name
    end
end

local function CanTrigger(event)
    if not Config or not Config.RateLimit then
        return true
    end
    
    local now = GetGameTimer()
    rateLimit[event] = rateLimit[event] or {times = {}}
    local data = rateLimit[event]
    
    local perSeconds = Config.RateLimit.PerSeconds or 1
    local maxActions = Config.RateLimit.MaxActions or 5
    
    for i=#data.times,1,-1 do
        if now - data.times[i] > perSeconds*1000 then 
            table.remove(data.times, i) 
        end
    end
    if #data.times >= maxActions then 
        return false 
    end
    table.insert(data.times, now)
    return true
end

local function IsInFishingZone()
    if not Config or not Config.FishingZones then
        return true
    end
    
    local pos = GetEntityCoords(PlayerPedId())
    for _, zone in ipairs(Config.FishingZones) do
        if zone and zone.center and zone.radius then
            if #(pos - zone.center) <= zone.radius then 
                return true 
            end
        end
    end
    return false
end

local function PlayFishingAnim()
    local player = PlayerPedId()
    RequestAnimDict('amb@world_human_stand_fishing@idle_a')
    while not HasAnimDictLoaded('amb@world_human_stand_fishing@idle_a') do Wait(10) end
    TaskPlayAnim(player, 'amb@world_human_stand_fishing@idle_a', 'idle_c', 8.0, -8.0, -1, 1, 0, false, false, false)
    if not fishingRodProp then
        local propHash = GetHashKey('prop_fishing_rod_01')
        RequestModel(propHash)
        while not HasModelLoaded(propHash) do Wait(10) end
        local bone = GetPedBoneIndex(player, 18905) 
        fishingRodProp = CreateObject(propHash, 0, 0, 0, true, true, false)
        
        AttachEntityToEntity(fishingRodProp, player, bone, 0.15, 0.20, -0.02, -80.0, 160.0, 10.0, true, true, false, true, 1, true)
    end
end

local function FreezePlayer(state)
    local player = PlayerPedId()
    FreezeEntityPosition(player, state)
    if state then SetCurrentPedWeapon(player, `WEAPON_UNARMED`, true) end
end

local function ResetFishingState()
    isFishing, cancelFishing = false, false
    FreezePlayer(false)
    ClearPedTasks(PlayerPedId())
    SetNuiFocus(false, false)
    if fishingRodProp then
        DeleteEntity(fishingRodProp)
        fishingRodProp = nil
    end
end

function CancelFishing()
    if isFishing then
        cancelFishing = true
        ResetFishingState()
        if fishingRodProp then
            DeleteEntity(fishingRodProp)
            fishingRodProp = nil
        end
        ShowNotify('Balık tutma iptal edildi.')
    end
end

function GetBestRod()
    local owned = {}
    for _, rod in ipairs(Config.Rods) do
        if HasItem(rod.name) then table.insert(owned, rod) end
    end
    table.sort(owned, function(a, b) return (a.rareChance or 0) > (b.rareChance or 0) end)
    return owned[1] or Config.Rods[1]
end

function GetBestBait()
    local owned = {}
    for _, bait in ipairs(Config.Baits) do
        if HasItem(bait.name) then table.insert(owned, bait) end
    end
    table.sort(owned, function(a, b) return (a.rareChance or 0) > (b.rareChance or 0) end)
    return owned[1] or Config.Baits[1]
end

function HasItem(item)
    if Config.InventorySystem == 'ox' then
        local count = exports.ox_inventory:Search('count', item)
        return (count or 0) > 0
    else
        local Player = QBCore.Functions.GetPlayerData()
        if Player and Player.items then
            for _, v in pairs(Player.items) do
                if v and v.name == item and ((v.amount or v.count or 0) > 0) then
                    return true
                end
            end
        end
    end
    return false
end

function StartFishing()
    if not Config then return end
    if not Config.Fishing then return end
    if not IsInFishingZone() then ShowNotify('Bu bölgede balık tutamazsın!') return end
    if not IsLookingAtWater() then ShowNotify('Denize doğru bakmalısın!') return end
    if not HasItem(Config.LicenseItem) then ShowNotify('Balıkçılık ruhsatın yok!') return end
    local rod = GetBestRod()
    local bait = GetBestBait()
    
    if not HasItem(rod.name) then ShowNotify('Balık tutmak için olta gerekli!') return end
    if not HasItem(bait.name) then ShowNotify('Balık tutmak için yem (bait) gerekli!') return end
    
    PlayFishingAnim()
    FreezePlayer(true)
    isFishing, cancelFishing = true, false
    ShowNotify('Balık tutmaya başladın! E tuşu ile iptal edebilirsin.')
    StartFishingLoop(rod, bait)
end

function StartFishingLoop(rod, bait)
    if not isFishing or cancelFishing then return end
    local baseMin = Config.Fishing.MinWait or 5000
    local baseMax = Config.Fishing.MaxWait or 10000
    local waitTime = math.random(math.floor(baseMin * (rod.speed or 1)), math.floor(baseMax * (rod.speed or 1)))
    ShowNotify('Bekle, balık oltaya gelmek üzere...')
    Citizen.SetTimeout(waitTime, function()
        if not isFishing or cancelFishing then return end
        StartCustomMinigame(rod, bait)
    end)
end

function StartCustomMinigame(rod, bait)
    
    local difficulty = GetSkillCheckDifficulty(rod, bait)
    local duration = GetSkillCheckDuration(rod, bait)
    exports['qb-skillbar']:StartSkillBar(difficulty, duration, function(success)
        print('[wp-fishing] Skillbar callback! success:', success)
        HandleMinigameResult(success, rod, bait)
    end)
end

function GetSkillCheckDifficulty(rod, bait)
    
    local rodQuality = rod.rareChance or 0
    local baitQuality = bait.rareChance or 0
    local totalQuality = rodQuality + baitQuality
    
    local thresholds = Config.Fishing.SkillCheck.QualityThresholds
    local advancedSettings = Config.Fishing.SkillCheck.AdvancedSettings
    
    if totalQuality >= thresholds.Easy then
       
        return {
            'easy',
            'easy', 
            advancedSettings.Easy 
        }
    elseif totalQuality >= thresholds.Medium then
        
        return {
            'easy',
            advancedSettings.Custom,
            'medium'
        }
    else
        
        return {
            'easy',
            advancedSettings.Medium,
            advancedSettings.Hard,
            'hard'
        }
    end
end

function GetSkillCheckKeys(rod, bait)
    
    local rodQuality = rod.rareChance or 0
    local keyCombinations = Config.Fishing.SkillCheck.KeyCombinations
    
    if rodQuality >= 15 then
        
        return keyCombinations.Premium
    elseif rodQuality >= 5 then
        
        return keyCombinations.Advanced
    else
        
        return keyCombinations.Basic
    end
end

function GetSkillCheckDuration(rod, bait)
    
    local baseDuration = Config.Fishing.SkillCheck.BaseDuration
    local rodSpeed = rod.speed or 1.0
    local multiplier = Config.Fishing.SkillCheck.DifficultyMultiplier
    return math.floor(baseDuration * rodSpeed * multiplier)
end

function HandleMinigameResult(success, rod, bait)
    print('[wp-fishing] HandleMinigameResult çağrıldı! success:', success)
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'hideMinigame'})
    
    if success then
        print('[wp-fishing] Skill check BAŞARILI!')
        TriggerServerEvent(GetEventName('wpfish:catchFish'), rod, bait)
        ShowNotify('Balık yakalandı!')
        
        
        if isFishing and not cancelFishing then
            Citizen.SetTimeout(2000, function() 
                if isFishing and not cancelFishing then
                    StartFishingLoop(rod, bait)
                end
            end)
        end
    else
        print('[wp-fishing] Skill check BAŞARISIZ!')
        ShowNotify('Balık kaçtı!')
        
        if _G.failCount then
            _G.failCount = _G.failCount + 1
        else
            _G.failCount = 1
        end
        
        cooldownUntil = GetGameTimer() + 5000
        
       
        if isFishing and not cancelFishing then
            Citizen.SetTimeout(3000, function() 
                if isFishing and not cancelFishing then
                    StartFishingLoop(rod, bait)
                end
            end)
        end
    end
end

function DrawMinigameUI(data)
    local screenW, screenH = GetActiveScreenResolution()
    local centerX = screenW / 2
    local centerY = screenH / 2
    
    local barWidth = 400
    local barHeight = 20
    local barX = centerX - barWidth / 2
    local barY = centerY + 100
    
    DrawRect(barX + barWidth / 2, barY + barHeight / 2, barWidth, barHeight, 50, 50, 50, 200)
    
    local progress = (GetGameTimer() % 2000) / 2000
    local barPos = barX + (barWidth - 40) * progress
    DrawRect(barPos + 20, barY + barHeight / 2, 40, barHeight, 0, 255, 0, 255)
    
    local targetZone = GetMinigameTargetZone(data.currentAttempt)
    local targetX = barX + (barWidth - 40) * targetZone
    DrawRect(targetX + 20, barY + barHeight / 2, 40, barHeight, 255, 0, 0, 150)
    
    SetTextScale(0.5, 0.5)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 255)
    SetTextEntry("STRING")
    SetTextCentre(1)
    AddTextComponentString("E tuşuna basarak yeşil barı kırmızı bölgeye getir! (" .. data.currentAttempt .. "/" .. data.attempts .. ")")
    DrawText(centerX, barY - 30)
    
    SetTextScale(0.4, 0.4)
    AddTextComponentString("Başarı: " .. data.successCount .. "/" .. data.attempts)
    DrawText(centerX, barY + 40)
end

function GetMinigameTargetZone(attempt)
    local zones = {0.2, 0.5, 0.8}
    return zones[attempt] or 0.5
end

function CheckMinigameSuccess(data)
    local progress = (GetGameTimer() % 2000) / 2000
    local targetZone = GetMinigameTargetZone(data.currentAttempt)
    local tolerance = 0.1
    
    return math.abs(progress - targetZone) <= tolerance
end

function ShowNotify(msg)
    TriggerEvent('QBCore:Notify', msg, 'primary')
end


function OpenFisherUI()
    if not lastPlayerData then
        TriggerServerEvent(GetEventName('wpfish:getPlayerData'))
        return
    end
    local data = lastPlayerData
    local xpPercent = math.min(100, math.floor((data.xp / data.maxXp) * 100))
    local barColor = '#2ecc40' 
    local availableFish, lockedFish = {}, {}
    for _, fish in ipairs(Config.Fish) do
        if (not fish.requiredLevel or data.level >= fish.requiredLevel) then
            table.insert(availableFish, fish)
        else
            table.insert(lockedFish, fish)
        end
    end
    local fishSection = {
        title = 'Available Fish',
        description = table.concat(
            (function()
                local t = {}
                for _, f in ipairs(availableFish) do table.insert(t, f.label) end
                return t
            end)(), ', '
        ),
        icon = 'fa-solid fa-fish',
        disabled = true
    }
    local lockedSection = nil
    if #lockedFish > 0 then
        lockedSection = {
            title = 'Locked Fish',
            description = table.concat(
                (function()
                    local t = {}
                    for _, f in ipairs(lockedFish) do table.insert(t, f.label .. ' (Lvl ' .. (f.requiredLevel or '?') .. ')') end
                    return t
                end)(), ', '
            ),
            icon = 'fa-solid fa-lock',
            disabled = true
        }
    end
    local options = {
        {
            title = 'Current level: '..data.level,
            description = string.format('You need %d XP to get to the next level.', data.maxXp - data.xp),
            progress = xpPercent,
            colorScheme = barColor,
            icon = 'fa-solid fa-chart-line',
            disabled = true
        },
        fishSection
    }
    if lockedSection then table.insert(options, lockedSection) end
    table.insert(options, {
        title = 'Buy fishing rods',
        description = 'Click to view our range of fishing rods.',
        icon = 'fa-solid fa-fish',
        onSelect = function() TriggerEvent('wp-fishing:buyRods') end
    })
    table.insert(options, {
        title = 'Buy fishing baits',
        description = 'Click to buy new fishing baits.',
        icon = 'fa-solid fa-bug',
        onSelect = function() TriggerEvent('wp-fishing:buyBaits') end
    })
    table.insert(options, {
        title = 'Sell fish',
        description = 'Click to sell your caught fish.',
        icon = 'fa-solid fa-dollar-sign',
        onSelect = function() TriggerEvent('wp-fishing:sellFish') end
    })
    table.insert(options, {
        title = 'Fish Collection',
        description = 'View your caught fish collection.',
        icon = 'fa-solid fa-book',
        onSelect = function() TriggerEvent('wp-fishing:showCollection') end
    })
    table.insert(options, {
        title = 'Leaderboard',
        description = 'View the weekly fishing leaderboard.',
        icon = 'fa-solid fa-trophy',
        onSelect = function() TriggerEvent('wp-fishing:showLeaderboard') end
    })
    table.insert(options, {
        title = 'Tournament Status',
        description = 'View current fishing tournament status.',
        icon = 'fa-solid fa-flag-checkered',
        onSelect = function() TriggerEvent('wp-fishing:showTournament') end
    })
    table.insert(options, {
        title = 'Tasks',
        description = 'View your daily and weekly fishing tasks.',
        icon = 'fa-solid fa-list-check',
        onSelect = function() TriggerEvent('wp-fishing:showTasks') end
    })
    table.insert(options, {
        title = 'My Equipment',
        description = 'View your owned rods and baits.',
        icon = 'fa-solid fa-toolbox',
        onSelect = function() TriggerEvent('wp-fishing:showEquipment') end
    })
    table.insert(options, {
        title = 'NPC Quest',
        description = 'View or accept a special quest from the fisherman.',
        icon = 'fa-solid fa-user-tie',
        onSelect = function() TriggerEvent('wp-fishing:showNPCQuest') end
    })
    exports.ox_lib:registerContext({
        id = 'fishing_menu',
        title = 'SeaTrade Corp.',
        options = options
    })
    exports.ox_lib:showContext('fishing_menu')
end



RegisterNetEvent(GetEventName('wpfish:openUI'), function(playerData)
    lastPlayerData = playerData
    OpenFisherUI()
end)

RegisterNetEvent(GetEventName('wpfish:playerData'), function(data)
    lastPlayerData = data
    SendNUIMessage({
        action = 'updateData',
        playerName = data.playerName,
        charId = data.charId,
        level = data.level,
        xp = data.xp,
        maxXp = data.maxXp,
        lastCatch = data.lastCatch,
        rodLevel = data.rodLevel
    })
    if data.tasks then
        SendNUIMessage({
            action = 'updateTasks',
            tasks = data.tasks
        })
    end
end)

RegisterNUICallback('closeUI', function(data, cb)
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'hideUI'})
    cb('ok')
end)

RegisterNUICallback('catchFish', function(data, cb)
    StartFishing()
    cb('ok')
end)

RegisterNUICallback('fishList', function(data, cb)
    TriggerServerEvent(GetEventName('wpfish:getFishList'))
    SetNuiFocus(true, true)
    cb('ok')
end)

RegisterNUICallback('buyFish', function(data, cb)
    ShowNotify('Balık satın alma özelliği yakında!')
    cb('ok')
end)

RegisterNUICallback('sellFish', function(data, cb)
    if not CanTrigger('sell') then 
        cb('rate') 
        return 
    end
    TriggerServerEvent(GetEventName('wpfish:sellFish'), data)
    cb('ok')
end)

RegisterNUICallback('minigameResult', function(data, cb)
    HandleMinigameResult(data.allSuccessful)
    cb('ok')
end)

RegisterNUICallback('closeFishList', function(data, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('closeLeaderboard', function(data, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('getLeaderboard', function(data, cb)
    TriggerServerEvent(GetEventName('wpfish:getLeaderboard'))
    cb('ok')
end)

RegisterNUICallback('openShop', function(data, cb)
    ShowNotify('Balıkçı dükkanı yakında açılacak!')
    cb('ok')
end)

RegisterNUICallback('setNuiFocus', function(data, cb)
    SetNuiFocus(data.focus or false, data.cursor or false)
    cb('ok')
end)

RegisterNetEvent(GetEventName('wpfish:leaderboard'), function(leaderboard)
    
    SendNUIMessage({
        action = 'showLeaderboard',
        leaderboard = leaderboard
    })
    
end)

RegisterNetEvent(GetEventName('wpfish:fishList'), function(fishList)
    
    SendNUIMessage({
        action = 'showFishList',
        fishList = fishList
    })
    
end)

RegisterNetEvent(GetEventName('wpfish:notify'), function(msg)
    ShowNotify(msg)
end)

RegisterNetEvent('wp-fishing:useFishingRod', function()
    local looking = IsLookingAtWater()
    if not looking then
        ShowNotify('Denize doğru bakmalısın!')
        return
    end
    StartFishing()
end)

RegisterNUICallback('getShopItems', function(data, cb)
    TriggerServerEvent(GetEventName('wpfish:getShopItems'))
    cb('ok')
end)

RegisterNUICallback('buyShopItem', function(data, cb)
    TriggerServerEvent(GetEventName('wpfish:buyShopItem'), data)
    cb('ok')
end)

RegisterNetEvent(GetEventName('wpfish:shopItems'), function(items)
    SendNUIMessage({ action = 'showShop', items = items })
end)

RegisterCommand('testfishing', function()
    print('[wp-fishing] Test command executed')
    OpenFisherUI()
end, false)

RegisterCommand('startfish', function()
    print('[wp-fishing] Starting fishing...')
    StartFishing()
end, false)

RegisterCommand('testconfig', function()
    print('[wp-fishing] Config check:')
    print('- Config exists:', Config ~= nil)
    if Config then
        print('- Framework:', Config.Framework)
        print('- FisherPed exists:', Config.FisherPed ~= nil)
        if Config.FisherPed then
            print('- Ped model:', Config.FisherPed.model)
            print('- Ped coords:', Config.FisherPed.coords)
            print('- Interaction type:', Config.FisherPed.interactionType)
        end
    end
end, false)

Citizen.CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    
    
    while not Config do
        Wait(100)
    end
    
    if not Config.FisherPed then
        print('[wp-fishing] FisherPed config not found')
        return
    end
    
    if pedSpawned then return end
    local pedData = Config.FisherPed
    
    if not pedData.model or not pedData.coords then
        print('[wp-fishing] FisherPed model or coords not found')
        return
    end
    
    print('[wp-fishing] Creating fisher ped at:', pedData.coords.x, pedData.coords.y, pedData.coords.z)
    
    RequestModel(pedData.model)
    while not HasModelLoaded(pedData.model) do Wait(100) end
    fisherPed = CreatePed(4, pedData.model, pedData.coords.x, pedData.coords.y, pedData.coords.z-1, pedData.heading or 0.0, false, true)
    SetEntityInvincible(fisherPed, true)
    SetBlockingOfNonTemporaryEvents(fisherPed, true)
    FreezeEntityPosition(fisherPed, true)
    
    if pedData.blip and pedData.blip.enabled then
        local blip = AddBlipForCoord(pedData.coords.x, pedData.coords.y, pedData.coords.z)
        SetBlipSprite(blip, pedData.blip.sprite or 1)
        SetBlipColour(blip, pedData.blip.color or 3)
        SetBlipScale(blip, pedData.blip.scale or 0.8)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(pedData.blip.label or 'Balıkçı')
        EndTextCommandSetBlipName(blip)
    end
    
    pedSpawned = true
    print('[wp-fishing] Fisher ped created successfully')
    
    if pedData.interactionType == 'qb-target' and not targetAdded then
        exports['qb-target']:AddTargetEntity(fisherPed, {
            options = {
                {
                    icon = 'fa-solid fa-fish',
                    label = pedData.targetLabel or 'Balıkçı ile konuş',
                    action = OpenFisherUI
                }
            },
            distance = 2.5
        })
        targetAdded = true
        print('[wp-fishing] qb-target interaction added')
    elseif pedData.interactionType == 'ox-target' and not targetAdded then
        exports['ox_target']:addLocalEntity(fisherPed, {
            {
                icon = 'fa-solid fa-fish',
                label = pedData.targetLabel or 'Balıkçı ile konuş',
                onSelect = OpenFisherUI
            }
        })
        targetAdded = true
        print('[wp-fishing] ox-target interaction added')
    end
end)

Citizen.CreateThread(function()
    
    while not Config do
        Wait(100)
    end
    
    if not Config.FisherPed then
        return
    end
    
    local pedData = Config.FisherPed
    while true do
        Wait(0)
        if not fisherPed then Wait(500) goto continue end
        if pedData.interactionType == 'qb-target' or pedData.interactionType == 'ox-target' then
            Wait(1000)
        elseif pedData.interactionType == 'drawtext' then
            local player, pos = PlayerPedId(), GetEntityCoords(PlayerPedId())
            if #(pos - pedData.coords) < 2.0 then
                DrawText3D(pedData.coords.x, pedData.coords.y, pedData.coords.z+1.0, '~g~[E]~s~ '..(pedData.targetLabel or 'Balıkçı ile konuş'))
                if IsControlJustReleased(0, 38) then OpenFisherUI() end
            end
        elseif pedData.interactionType == 'textui' then
            local player, pos = PlayerPedId(), GetEntityCoords(PlayerPedId())
            if #(pos - pedData.coords) < 2.0 then
                exports['qb-core']:DrawText((pedData.targetLabel or 'Balıkçı ile konuş'), 'left')
                if IsControlJustReleased(0, 38) then OpenFisherUI() end
            else
                exports['qb-core']:HideText()
            end
        else
            local player, pos = PlayerPedId(), GetEntityCoords(PlayerPedId())
            if #(pos - pedData.coords) < 2.0 then
                SetTextComponentFormat('STRING')
                AddTextComponentString('~g~[E]~s~ Balıkçı ile etkileşime geç')
                DisplayHelpTextFromStringLabel(0, 0, 1, -1)
                if IsControlJustReleased(0, 38) then OpenFisherUI() end
            end
        end
        ::continue::
    end
end)

Citizen.CreateThread(function()
    while true do
        if isFishing then
            Wait(0)
            for _, control in ipairs(FISHING_CONTROLS) do
                DisableControlAction(0, control, true)
            end
            if IsControlJustReleased(0, 200) or IsControlJustReleased(0, 177) then
                CancelFishing()
            end
        else
            Wait(250)
        end
    end
end)

Citizen.CreateThread(function()
    while true do
        Wait(300)
        if isFishing then
            local ped = PlayerPedId()
            if IsEntityPlayingAnim(ped, "missminuteman_1ig_2", "handsup_base", 3) then
                CancelFishing()
            end
        else
            Wait(700)
        end
    end
end)

function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    SetTextEntry("STRING")
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    ClearDrawOrigin()
end 

function IsLookingAtWater()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local forward = GetEntityForwardVector(ped)
    for dist = 6.0, 25.0, 2.0 do
        for zOffset = -2.0, -20.0, -2.0 do
            local startZ = pos.z + 1.0
            local endZ = pos.z + zOffset
            local checkPos = vec3(
                pos.x + forward.x * dist,
                pos.y + forward.y * dist,
                endZ
            )
            local water, waterZ = TestProbeAgainstWater(pos.x, pos.y, startZ, checkPos.x, checkPos.y, checkPos.z, 0)
            if water then return true end
        end
    end
    return false
end 

function PlaySound(sound)
    
    if sound == 'success' then
        PlaySoundFrontend(-1, 'PICK_UP', 'HUD_LIQUOR_STORE_SOUNDSET', false)
    elseif sound == 'fail' then
        PlaySoundFrontend(-1, 'ERROR', 'HUD_LIQUOR_STORE_SOUNDSET', false)
    elseif sound == 'rare' then
        PlaySoundFrontend(-1, 'WIN', 'HUD_AWARDS', false)
    end
end

RegisterNetEvent('wp-fishing:buyRods', function()
    local rodOptions = {}
    for _, rod in ipairs(Config.Rods) do
        table.insert(rodOptions, {
            title = rod.label .. string.format(' ($%d)', rod.price),
            description = string.format('Avantajlar: Hız: %.1fx, Nadir Şans: +%d%%, XP Bonus: +%d', rod.speed, rod.rareChance, rod.xpBonus),
            icon = 'fa-solid fa-fish',
            onSelect = function()
                TriggerServerEvent(GetEventName('wpfish:buyShopItem'), {item = rod.name, amount = 1})
            end
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_rods_menu',
        title = 'Fishing Rods',
        options = rodOptions
    })
    exports.ox_lib:showContext('fishing_rods_menu')
end)

RegisterNetEvent('wp-fishing:buyBaits', function()
    local baitOptions = {}
    for _, bait in ipairs(Config.Baits) do
        table.insert(baitOptions, {
            title = bait.label .. string.format(' ($%d)', bait.price),
            description = string.format('Nadir Balık Şansı: +%d%%', bait.rareChance),
            icon = 'fa-solid fa-bug',
            onSelect = function()
                TriggerServerEvent(GetEventName('wpfish:buyShopItem'), {item = bait.name, amount = 1})
            end
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_baits_menu',
        title = 'Fishing Baits',
        options = baitOptions
    })
    exports.ox_lib:showContext('fishing_baits_menu')
end)

RegisterNetEvent('wp-fishing:sellFish', function()
    
    TriggerServerEvent(GetEventName('wpfish:getFishList'))
end)

RegisterNetEvent(GetEventName('wpfish:fishList'), function(fishList)
    local options = {}
    for _, fish in ipairs(fishList) do
        table.insert(options, {
            title = fish.label .. ' x' .. fish.count,
            description = 'Sell for $' .. (fish.price * fish.count),
            icon = 'fa-solid fa-fish',
            onSelect = function()
                TriggerServerEvent(GetEventName('wpfish:sellFish'), {fish = fish.name, count = fish.count})
            end
        })
    end
    if #options == 0 then
        table.insert(options, {
            title = 'No fish to sell',
            description = 'You have no fish in your inventory.',
            icon = 'fa-solid fa-fish',
            disabled = true
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_sell_menu',
        title = 'Sell Fish',
        options = options
    })
    exports.ox_lib:showContext('fishing_sell_menu')
end) 

RegisterNetEvent('wp-fishing:showCollection', function()
    TriggerServerEvent(GetEventName('wpfish:getCollection'))
end)

RegisterNetEvent(GetEventName('wpfish:collectionData'), function(collection)
    local fishList = {}
    local allHave = true
    for _, fish in ipairs(Config.Fish) do
        local count = collection[fish.name] or 0
        local isLegendary = (fish.rarity == 'legendary')
        if count < 1 then allHave = false end
        table.insert(fishList, {
            title = fish.label .. (isLegendary and ' (Efsanevi)' or '') .. (count > 0 and (': x'..count) or ' (Not caught)'),
            icon = isLegendary and 'fa-solid fa-crown' or 'fa-solid fa-fish',
            disabled = true
        })
    end
    if allHave then
        table.insert(fishList, {title = 'TÜM BALIKLARI TUTTUN! 🏆', icon = 'fa-solid fa-trophy', disabled = true})
        ShowNotify('Tebrikler! Tüm balıkları tuttun!')
    end
    exports.ox_lib:registerContext({
        id = 'fishing_collection_menu',
        title = 'Fish Collection',
        options = fishList
    })
    exports.ox_lib:showContext('fishing_collection_menu')
end) 

RegisterNetEvent('wp-fishing:showLeaderboard', function()
    TriggerServerEvent(GetEventName('wpfish:getLeaderboard'))
end)

RegisterNetEvent(GetEventName('wpfish:leaderboard'), function(leaderboard)
    local lbOptions = {}
    for i, entry in ipairs(leaderboard) do
        table.insert(lbOptions, {
            title = string.format('%d. %s', i, entry.playerName),
            description = string.format('Total Caught: %d | Level: %d | XP: %d', entry.totalCaught, entry.level, entry.xp),
            icon = 'fa-solid fa-fish',
            disabled = true
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_leaderboard_menu',
        title = 'Weekly Leaderboard',
        options = lbOptions
    })
    exports.ox_lib:showContext('fishing_leaderboard_menu')
end) 

RegisterNetEvent('wp-fishing:showTournament', function()
    TriggerServerEvent(GetEventName('wpfish:getTournamentStatus'))
end)

RegisterNetEvent(GetEventName('wpfish:tournamentStatus'), function(status)
    local options = {}
    if status.active then
        table.insert(options, {
            title = 'Tournament is ACTIVE!',
            description = string.format('Time left: %d seconds', status.timeLeft),
            icon = 'fa-solid fa-hourglass-half',
            disabled = true
        })
        
        local sorted = {}
        for id, score in pairs(status.scores) do
            table.insert(sorted, {id = id, score = score})
        end
        table.sort(sorted, function(a, b) return a.score > b.score end)
        for i, entry in ipairs(sorted) do
            table.insert(options, {
                title = string.format('%d. Player ID: %s', i, entry.id),
                description = string.format('Fish caught: %d', entry.score),
                icon = 'fa-solid fa-fish',
                disabled = true
            })
        end
    else
        table.insert(options, {
            title = 'No active tournament.',
            description = 'Wait for the next tournament to start.',
            icon = 'fa-solid fa-clock',
            disabled = true
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_tournament_menu',
        title = 'Tournament Status',
        options = options
    })
    exports.ox_lib:showContext('fishing_tournament_menu')
end) 

RegisterNetEvent('wp-fishing:showTasks', function()
    TriggerServerEvent(GetEventName('wpfish:getTasks'))
end)

RegisterNetEvent(GetEventName('wpfish:tasksData'), function(data)
    local options = {}
    table.insert(options, {title = 'Daily Tasks', icon = 'fa-solid fa-calendar-day', disabled = true})
    for i, task in pairs(Config.DailyTasks) do
        local progress = (data.daily and data.daily[i]) or 0
        table.insert(options, {
            title = task.label,
            description = string.format('Progress: %d / %d', progress, task.count),
            icon = 'fa-solid fa-fish',
            disabled = progress >= task.count
        })
    end
    table.insert(options, {title = 'Weekly Tasks', icon = 'fa-solid fa-calendar-week', disabled = true})
    for i, task in pairs(Config.WeeklyTasks) do
        local progress = (data.weekly and data.weekly[i]) or 0
        table.insert(options, {
            title = task.label,
            description = string.format('Progress: %d / %d', progress, task.count),
            icon = 'fa-solid fa-fish',
            disabled = progress >= task.count
        })
    end
    exports.ox_lib:registerContext({
        id = 'fishing_tasks_menu',
        title = 'Fishing Tasks',
        options = options
    })
    exports.ox_lib:showContext('fishing_tasks_menu')
end) 

RegisterNetEvent('wp-fishing:showEquipment', function()
    local eqOptions = {}
    table.insert(eqOptions, {title = 'Owned Rods', icon = 'fa-solid fa-fish', disabled = true})
    for _, rod in ipairs(Config.Rods) do
        if HasItem(rod.name) then
            table.insert(eqOptions, {
                title = rod.label,
                description = string.format('Avantajlar: Hız: %.1fx, Nadir Şans: +%d%%, XP Bonus: +%d', rod.speed, rod.rareChance, rod.xpBonus),
                icon = 'fa-solid fa-fish',
                disabled = true
            })
        end
    end
    table.insert(eqOptions, {title = 'Owned Baits', icon = 'fa-solid fa-bug', disabled = true})
    for _, bait in ipairs(Config.Baits) do
        if HasItem(bait.name) then
            table.insert(eqOptions, {
                title = bait.label,
                description = string.format('Nadir Balık Şansı: +%d%%', bait.rareChance),
                icon = 'fa-solid fa-bug',
                disabled = true
            })
        end
    end
    exports.ox_lib:registerContext({
        id = 'fishing_equipment_menu',
        title = 'My Equipment',
        options = eqOptions
    })
    exports.ox_lib:showContext('fishing_equipment_menu')
end) 

RegisterNetEvent(GetEventName('wpfish:rareCatch'), function(fish)
    PlaySound('rare')
    ShowNotify('NADİR BALIK YAKALADIN! '..(fish.label or ''))
end) 

RegisterNetEvent('wp-fishing:showNPCQuest', function()
    TriggerServerEvent('wpfish:npcQuest:get')
end)

RegisterNetEvent('wpfish:npcQuest:data', function(quest)
    local opts = {}
    if quest and quest.id then
        local def = Config.NPCQuests[quest.id]
        table.insert(opts, {
            title = def.label,
            description = def.description .. string.format(' (%d/%d)', quest.progress or 0, def.count),
            icon = 'fa-solid fa-user-tie',
            disabled = quest.completed
        })
        if quest.completed then
            table.insert(opts, {title = 'Görev tamamlandı! Ödülünü aldın.', icon = 'fa-solid fa-trophy', disabled = true})
        end
    else
        table.insert(opts, {title = 'Aktif görevin yok. Alabileceğin görevler:', icon = 'fa-solid fa-user-tie', disabled = true})
        for _, def in pairs(Config.NPCQuests) do
            table.insert(opts, {
                title = def.label,
                description = def.description,
                icon = 'fa-solid fa-user-tie',
                onSelect = function() TriggerServerEvent('wpfish:npcQuest:accept', def.id) end
            })
        end
    end
    exports.ox_lib:registerContext({
        id = 'fishing_npcquest_menu',
        title = 'NPC Quest',
        options = opts
    })
    exports.ox_lib:showContext('fishing_npcquest_menu')
end) 
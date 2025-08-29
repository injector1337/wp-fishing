
Citizen.CreateThread(function()
    while not Config or not Config.Fish do
        Config = Config or {}
        Wait(100)
    end
    print('[wp-fishing] Config loaded successfully')
end)

local fishAddTimestamps = {}

local QBCore = nil
local MySQL
if Config.MySQLExport == 'mysql-async' then
    MySQL = exports['mysql-async']
else
    MySQL = nil
end
local eventNames = {}
local leaderboard = {}
local playerFish = {}
local lastReset = os.date('%Y-%m-%d')
local playerProgress = {}
local json = json or require('json')

function SQLQuery(query, params)
    if Config.MySQLExport == 'oxmysql' then
        local result = nil
        exports.oxmysql:fetch(query, params, function(res) result = res end)
        while result == nil do Citizen.Wait(0) end
        return result
    elseif Config.MySQLExport == 'mysql-async' then
        if MySQL and MySQL.Async and MySQL.Async.fetchAll then
            local res
            MySQL.Async.fetchAll(query, params, function(result) res = result end)
            while res == nil do Citizen.Wait(0) end
            return res
        else
            return nil
        end
    else
        return nil
    end
end

local LEVEL_FILE = Config.LevelFile or 'player_levels.json'

QBCore = exports['qb-core']:GetCoreObject()


QBCore.Functions.CreateUseableItem("basicrod", function(source, item)
    TriggerClientEvent('wp-fishing:useFishingRod', source)
end)

QBCore.Functions.CreateUseableItem("advrod", function(source, item)
    TriggerClientEvent('wp-fishing:useFishingRod', source)
end)

QBCore.Functions.CreateUseableItem("goldrod", function(source, item)
    TriggerClientEvent('wp-fishing:useFishingRod', source)
end)

QBCore.Functions.CreateUseableItem("fishingrod", function(source, item)
    TriggerClientEvent('wp-fishing:useFishingRod', source)
end)

function LoadPlayerProgress()
    local file = LoadResourceFile(GetCurrentResourceName(), LEVEL_FILE)
    if file then
        playerProgress = json.decode(file) or {}
    else
        playerProgress = {}
    end

    for id, data in pairs(playerProgress) do
        if not data.citizenid then
            local Player = QBCore.Functions.GetPlayer(tonumber(id))
            if Player and Player.PlayerData and Player.PlayerData.citizenid then
                data.citizenid = Player.PlayerData.citizenid
            end
        end
    end
end

function SavePlayerProgress()
    SaveResourceFile(GetCurrentResourceName(), LEVEL_FILE, json.encode(playerProgress), -1)
end

function GetLevelByXP(xp)
    for level, range in ipairs(Config.LevelSystem.levels) do
        if xp >= range.min and xp <= range.max then
            return level
        end
    end
    return 1
end

function GetRandomFishForLevel(level, extraRareChance, zoneName)
    local availableFish = {}
    local hour = tonumber(os.date('%H'))
    for _, fish in ipairs(Config.Fish) do
        local hourOk = true
        if fish.onlyHour and type(fish.onlyHour) == 'table' then
            hourOk = false
            for _, h in ipairs(fish.onlyHour) do
                if h == hour then hourOk = true break end
            end
        end
        local zoneOk = true
        if fish.zones and type(fish.zones) == 'table' and zoneName then
            zoneOk = false
            for _, z in ipairs(fish.zones) do
                if z == zoneName then zoneOk = true break end
            end
        end
        if (not fish.requiredLevel or level >= fish.requiredLevel) and hourOk and zoneOk then
            table.insert(availableFish, fish)
        end
    end
    if #availableFish == 0 then
        return Config.Fish[1]
    end
    
    local total = 0
    for _, fish in ipairs(availableFish) do
        local chance = fish.chance or 1
        if fish.rarity == 'rare' or fish.rarity == 'epic' then
            chance = chance + (extraRareChance or 0)
        end
        fish._effectiveChance = chance
        total = total + chance
    end
    local random = math.random(1, total)
    local current = 0
    for _, fish in ipairs(availableFish) do
        current = current + (fish._effectiveChance or fish.chance or 1)
        if random <= current then
            local xp = math.random(fish.minXp or 5, fish.maxXp or 15)
            return {
                name = fish.name,
                label = fish.label,
                price = fish.price,
                xp = xp,
                rarity = fish.rarity
            }
        end
    end
    return availableFish[1]
end

function AddXP(src, amount)
    local id = tostring(src)
    if not playerProgress[id] then
        playerProgress[id] = {
            xp = 0,
            level = 1,
            daily = {},
            lastReset = os.date('%Y-%m-%d')
        }
    end
    playerProgress[id].xp = playerProgress[id].xp or 0
    playerProgress[id].level = playerProgress[id].level or 1
    local oldLevel = playerProgress[id].level
    playerProgress[id].xp = playerProgress[id].xp + amount
    playerProgress[id].level = GetLevelByXP(playerProgress[id].xp)
    SavePlayerProgress()
    TriggerClientEvent(GetEventName('wpfish:notify'), src, ('+'..amount..' XP kazandın!'))
    local progress = playerProgress[id]
    
    if progress.level > oldLevel and Config.LevelRewards and Config.LevelRewards[progress.level] then
        local reward = Config.LevelRewards[progress.level]
        if reward.money and reward.money > 0 then
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then Player.Functions.AddMoney('cash', reward.money) end
        end
        if reward.item then
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then Player.Functions.AddItem(reward.item, 1) end
        end
        if reward.notify then
            TriggerClientEvent(GetEventName('wpfish:notify'), src, reward.notify)
        end
    end
    TriggerClientEvent(GetEventName('wpfish:playerData'), src, {
        playerName = GetPlayerName(src) or 'Unknown',
        level = progress.level,
        xp = progress.xp,
        maxXp = Config.LevelSystem.levels[progress.level] and Config.LevelSystem.levels[progress.level].max or 100,
        lastCatch = 'NONE',
        rodLevel = 1
    })
end

function CheckDailyTasks(src, type, fish, count)
    local id = tostring(src)
    if not playerProgress[id] then return end
    
    local today = os.date('%Y-%m-%d')
    if playerProgress[id].lastReset ~= today then
        playerProgress[id].daily = {}
        playerProgress[id].lastReset = today
    end
    
    local tasks = Config.LevelSystem.dailyTasks[tonumber(os.date('%w')) + 1] or {}
    for i, task in ipairs(tasks) do
        local prog = playerProgress[id].daily[i] or 0
        if task.type == type and task.fish == fish and prog < task.count then
            playerProgress[id].daily[i] = prog + count
            if playerProgress[id].daily[i] >= task.count then
                AddXP(src, task.xp)
                if Config.LevelSystem.dailyTasks[tonumber(os.date('%w')) + 1] then
                    local Player = QBCore.Functions.GetPlayer(src)
                    if Player then Player.Functions.AddMoney('cash', task.money) end
                end
                TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Günlük görev tamamlandı: '..task.label..' +$'..task.money..' +'..task.xp..'XP')
            end
        end
    end
    SavePlayerProgress()
end


function UpdateTaskProgress(src, taskType, fish, count)
    local id = tostring(src)
    if not playerProgress[id] then
        playerProgress[id] = { dailyTasks = {}, weeklyTasks = {} }
    end
    playerProgress[id].dailyTasks = playerProgress[id].dailyTasks or {}
    playerProgress[id].weeklyTasks = playerProgress[id].weeklyTasks or {}

    for i, task in pairs(Config.DailyTasks) do
        if task.type == taskType and task.fish == fish then
            playerProgress[id].dailyTasks[i] = (playerProgress[id].dailyTasks[i] or 0) + count
            if playerProgress[id].dailyTasks[i] >= task.count then
                AddXP(src, task.xp)
                local Player = QBCore.Functions.GetPlayer(src)
                if Player then Player.Functions.AddMoney('cash', task.money) end
                TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Günlük görev tamamlandı: '..task.label..' +$'..task.money..' +'..task.xp..'XP')
            end
        end
    end

    for i, task in pairs(Config.WeeklyTasks) do
        if task.type == taskType and task.fish == fish then
            playerProgress[id].weeklyTasks[i] = (playerProgress[id].weeklyTasks[i] or 0) + count
            if playerProgress[id].weeklyTasks[i] >= task.count then
                AddXP(src, task.xp)
                local Player = QBCore.Functions.GetPlayer(src)
                if Player then Player.Functions.AddMoney('cash', task.money) end
                TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Haftalık görev tamamlandı: '..task.label..' +$'..task.money..' +'..task.xp..'XP')
            end
        end
    end
    SavePlayerProgress()
end

local BAN_FILE = 'banned_players.json'
local bannedPlayers = {}

local function LoadBans()
    local file = LoadResourceFile(GetCurrentResourceName(), BAN_FILE)
    if file then
        bannedPlayers = json.decode(file) or {}
    else
        bannedPlayers = {}
    end
end

local function SaveBans()
    SaveResourceFile(GetCurrentResourceName(), BAN_FILE, json.encode(bannedPlayers), -1)
end

function AddBan(src, reason)
    local identifiers = GetPlayerIdentifiers(src)
    local banData = {
        reason = reason,
        time = os.date('%d.%m.%Y %H:%M:%S'),
        name = GetPlayerName(src) or 'Unknown',
        ids = identifiers
    }
    for _, id in ipairs(identifiers) do
        bannedPlayers[id] = banData
    end
    SaveBans()
    if Config.DiscordWebhook and Config.DiscordWebhook ~= '' then
        local embed = {
            {
                ["color"] = 13632027,
                ["title"] = "Kalıcı Ban (BATHUWAN-FIX)",
                ["fields"] = {
                    {name = "Oyuncu", value = banData.name, inline = false},
                    {name = "Sebep", value = reason, inline = false},
                    {name = "Tarih", value = banData.time, inline = false},
                    {name = "Identifiers", value = table.concat(identifiers, '\n'), inline = false},
                },
                ["footer"] = { text = os.date("%d.%m.%Y %H:%M:%S") }
            }
        }
        PerformHttpRequest(Config.DiscordWebhook, function() end, 'POST', json.encode({embeds = embed}), {['Content-Type']='application/json'})
    end
end

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    LoadBans()
    local ids = GetPlayerIdentifiers(source)
    for _, id in ipairs(ids) do
        if bannedPlayers[id] then
            setKickReason('Kalıcı banlandınız!\nSebep: '..(bannedPlayers[id].reason or 'Bilinmiyor'))
            CancelEvent()
            return
        end
    end
end)

function BanPlayer(src, reason)
    AddBan(src, reason)
    DropPlayer(src, reason)
end

function GetEventName(name)
    if Config.EventObfuscate then
        if Config.EventNames and Config.EventNames[name] then
            return Config.EventNames[name]
        end
    end
    return name
end

function IsInFishingZone(src)
    if not Config or not Config.FishingZones then
        return true
    end
    
    local player = GetPlayerPed(src)
    if not player then return false end
    
    local pos = GetEntityCoords(player)
    for _, zone in ipairs(Config.FishingZones) do
        if zone and zone.center and zone.radius then
            if #(pos - zone.center) <= zone.radius then 
                return true 
            end
        end
    end
    return false
end

function GetZoneName(src)
    if not Config or not Config.FishingZones then return nil end
    local player = GetPlayerPed(src)
    if not player then return nil end
    local pos = GetEntityCoords(player)
    for _, zone in ipairs(Config.FishingZones) do
        if zone and zone.center and zone.radius then
            if #(pos - zone.center) <= zone.radius then
                return zone.label
            end
        end
    end
    return nil
end

local rateLimit = {}
function CanTrigger(src, event)
    local now = os.time()
    if not rateLimit[src] then rateLimit[src] = {} end
    local data = rateLimit[src][event] or {}
    data.times = data.times or {}
    for i=#data.times,1,-1 do
        if now - data.times[i] > Config.RateLimit.PerSeconds then table.remove(data.times, i) end
    end
    if #data.times >= Config.RateLimit.MaxActions then return false end
    table.insert(data.times, now)
    rateLimit[src][event] = data
    return true
end

function LogDiscord(src, action, detail, extra)
    if not Config.DiscordWebhook or Config.DiscordWebhook == '' then return end
    local name = src > 0 and GetPlayerName(src) or 'SYSTEM'
    local identifiers = src > 0 and GetPlayerIdentifiers(src) or {}
    local steam, discord, license, ip = 'N/A', 'N/A', '-', '-'
    for _, id in ipairs(identifiers) do
        if id:find("steam:") then steam = id end
        if id:find("discord:") then discord = id:gsub("discord:", "") end
        if id:find("license:") then license = id end
        if id:find("ip:") then ip = id:gsub("ip:", "") end
    end
    local citizenid = nil
    local rpname = nil
    if extra then
        if extra.citizenid then citizenid = extra.citizenid end
        if extra.rpname then rpname = extra.rpname end
    end
    if not citizenid or not rpname then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player and Player.PlayerData then
            if not citizenid then citizenid = Player.PlayerData.citizenid end
            if not rpname then rpname = Player.PlayerData.charinfo and (Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname) or nil end
        end
    end
    local embed = {
        {
            ["color"] = 3447003,
            ["title"] = (action == 'sell' and "Balık Satışı") or (action == 'catch' and "Balık Yakalama") or (action == 'reset' and "Leaderboard Reset") or (action or "Log"),
            ["fields"] = {
                {name = "👤 Oyuncu", value = string.format("%s (ID: %s)", name, src), inline = false},
                {name = "🧑‍💼 RP Adı", value = rpname or '-', inline = false},
                {name = "🆔 CitizenID", value = citizenid or '-', inline = false},
                (action == 'sell' or action == 'catch') and {name = (action == 'sell' and (extra and string.format("%s x %s", extra.fishLabel or '-', extra.count or '-')) or (detail and detail or '-')), inline = false} or nil,
                (action == 'sell') and {name = "💰 Kazanç", value = "$"..(extra and (extra.price or 0) or 0), inline = false} or nil,
                {name = "⏰ Zaman", value = os.date("%d.%m.%Y - %H:%M:%S"), inline = false},
                {name = "🆔 Steam Hex", value = steam or 'N/A', inline = false},
                {name = "🔑 Lisans", value = license or '-', inline = false},
                {name = "🟡 Discord", value = discord ~= 'N/A' and ('<@'..discord..'>') or '-', inline = false},
                {name = "🌐 IP Adresi", value = ip or '-', inline = false},
            },
            ["footer"] = { text = os.date("%d.%m.%Y %H:%M:%S") }
        }
    }

    local cleanFields = {}
    for _, v in ipairs(embed[1].fields) do if v then table.insert(cleanFields, v) end end
    embed[1].fields = cleanFields
    PerformHttpRequest(Config.DiscordWebhook, function(err, text, headers)
    end, 'POST', json.encode({embeds = embed}), {['Content-Type']='application/json'})
end

function getDayName(day)
    local days = {
        [1] = 'Pazar',
        [2] = 'Pazartesi',
        [3] = 'Salı',
        [4] = 'Çarşamba',
        [5] = 'Perşembe',
        [6] = 'Cuma',
        [7] = 'Cumartesi'
    }
    return days[day] or 'Bilinmeyen'
end

function GetRandomFish()
    local total = 0
    for _, fish in ipairs(Config.Fish) do
        total = total + fish.chance
    end
    
    local random = math.random(1, total)
    local current = 0
    
    for _, fish in ipairs(Config.Fish) do
        current = current + fish.chance
        if random <= current then
            local xp = math.random(fish.minXp or 5, fish.maxXp or 15)
            return {
                name = fish.name,
                label = fish.label,
                price = fish.price,
                xp = xp,
                rarity = fish.rarity
            }
        end
    end
    
    return Config.Fish[1]
end


function AddItemToPlayer(src, item, amount)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player then
        return Player.Functions.AddItem(item, amount or 1)
    end
    return false
end

function RemoveItemFromPlayer(src, item, amount)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player then
        return Player.Functions.RemoveItem(item, amount or 1)
    end
    return false
end

function GetItemCount(src, item)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player and Player.Functions.GetItemByName then
        local i = Player.Functions.GetItemByName(item)
        return (i and (i.amount or i.count or 0)) or 0
    end
    return 0
end



function UpdateFishCollection(src, fishName)
    local id = tostring(src)
    if not playerProgress[id] then return end
    playerProgress[id].collection = playerProgress[id].collection or {}
    playerProgress[id].collection[fishName] = (playerProgress[id].collection[fishName] or 0) + 1
 
    if not playerProgress[id].collectionRewarded then
        local allHave = true
        for _, fish in ipairs(Config.Fish) do
            if (playerProgress[id].collection[fish.name] or 0) < 1 then
                allHave = false
                break
            end
        end
        if allHave then
            playerProgress[id].collectionRewarded = true
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then Player.Functions.AddMoney('cash', 2000) end
            TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Tebrikler! Tüm balıkları tuttun ve 2000$ ödül kazandın!')
        end
    end
    SavePlayerProgress()
end



function UpdateTotalCaught(src)
    local id = tostring(src)
    if not playerProgress[id] then return end
    playerProgress[id].totalCaught = (playerProgress[id].totalCaught or 0) + 1
    SavePlayerProgress()
end


local tournamentActive = false
local tournamentScores = {}
local tournamentEndTime = 0

function StartTournament()
    if tournamentActive then return end
    tournamentActive = true
    tournamentScores = {}
    tournamentEndTime = os.time() + (Config.TournamentConfig.durationMinutes * 60)
    TriggerClientEvent(GetEventName('wpfish:notify'), -1, Config.TournamentConfig.notifyStart)
    print('[wp-fishing] Tournament started!')
end

function EndTournament()
    if not tournamentActive then return end
    tournamentActive = false
    local sorted = {}
    for id, score in pairs(tournamentScores) do
        table.insert(sorted, {id = id, score = score})
    end
    table.sort(sorted, function(a, b) return a.score > b.score end)
    for i = 1, 3 do
        local entry = sorted[i]
        local reward = Config.TournamentRewards[i]
        if entry and reward then
            local src = tonumber(entry.id)
            if reward.money and reward.money > 0 then
                local Player = QBCore.Functions.GetPlayer(src)
                if Player then Player.Functions.AddMoney('cash', reward.money) end
            end
            if reward.item then
                local Player = QBCore.Functions.GetPlayer(src)
                if Player then Player.Functions.AddItem(reward.item, 1) end
            end
            if reward.notify then
                TriggerClientEvent(GetEventName('wpfish:notify'), src, reward.notify)
            end
        end
    end
    TriggerClientEvent(GetEventName('wpfish:notify'), -1, Config.TournamentConfig.notifyEnd)
    print('[wp-fishing] Tournament ended!')
    tournamentScores = {}
    tournamentEndTime = 0
end

function TournamentTick()
    if Config.TournamentConfig.enabled then
        Citizen.CreateThread(function()
            while true do
                Citizen.Wait(10000)
                if tournamentActive and os.time() >= tournamentEndTime then
                    EndTournament()
                end
            end
        end)
        Citizen.CreateThread(function()
            while true do
                Citizen.Wait(Config.TournamentConfig.intervalMinutes * 60 * 1000)
                if not tournamentActive then
                    StartTournament()
                end
            end
        end)
    end
end

TournamentTick()

function UpdateTournamentScore(src)
    if not tournamentActive then return end
    local id = tostring(src)
    tournamentScores[id] = (tournamentScores[id] or 0) + 1
end

RegisterNetEvent(GetEventName('wpfish:catchFish'), function(rodData, baitData)
    local src = source
    
    if not CanTrigger(src, 'catch') then
        BanPlayer(src, 'Rate limit aşıldı (catch)')
        return
    end
    
    local now = os.time()
    if not fishAddTimestamps[src] then fishAddTimestamps[src] = {} end
    
    table.insert(fishAddTimestamps[src], now)
    
    for i = #fishAddTimestamps[src], 1, -1 do
        if now - fishAddTimestamps[src][i] > 5 then
            table.remove(fishAddTimestamps[src], i)
        end
    end
    
    if #fishAddTimestamps[src] >= 2 then
        BanPlayer(src, 'Anti Trigger Server Event brother :=)')
        return
    end
    
    if not IsInFishingZone(src) then
        BanPlayer(src, 'Balık tutma bölgesi dışında balık tutma denemesi')
        return
    end

    local id = tostring(src)
    local level = playerProgress[id] and playerProgress[id].level or 1

    local rareChance = (rodData and rodData.rareChance or 0) + (baitData and baitData.rareChance or 0)
    local xpBonus = (rodData and rodData.xpBonus or 0)
    local fish = GetRandomFishForLevel(level, rareChance, GetZoneName(src))

    print('[wp-fishing] Fish caught: ' .. fish.name .. ' by player ' .. src .. ' (Level: ' .. level .. ')')

    if QBCore then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then
            local itemAdded = AddItemToPlayer(src, fish.name, 1)
            if itemAdded then
                print('[wp-fishing] Item successfully added to player ' .. src)
                if fish.rarity == 'rare' or fish.rarity == 'epic' then
                    TriggerClientEvent(GetEventName('wpfish:rareCatch'), src, fish)
                end
            else
                print('[wp-fishing] Failed to add item to player ' .. src)
            end
        else
            print('[wp-fishing] Player not found: ' .. src)
        end
    end

    UpdateFishCollection(src, fish.name)
    UpdateTotalCaught(src)
    UpdateTournamentScore(src)
    UpdateTaskProgress(src, 'catch', fish.name, 1)
    AddXP(src, (fish.xp or 10) + xpBonus)

    LogDiscord(src, 'catch', fish.name, {fishLabel = fish.label, count = 1})
   
    TriggerClientEvent(GetEventName('wpfish:notify'), src, ('Tebrikler! Bir '..fish.label..' tuttun.'))
end)

RegisterNetEvent(GetEventName('wpfish:getCollection'), function()
    local src = source
    local id = tostring(src)
    local collection = playerProgress[id] and playerProgress[id].collection or {}
    TriggerClientEvent(GetEventName('wpfish:collectionData'), src, collection)
end)

RegisterNetEvent(GetEventName('wpfish:getShopItems'), function()
    local src = source
    TriggerClientEvent(GetEventName('wpfish:shopItems'), src, Config.ShopItems)
end)

RegisterNetEvent(GetEventName('wpfish:buyShopItem'), function(data)
    local src = source
    if not CanTrigger(src, 'buy') then return end
    
    local item = data.item
    local amount = tonumber(data.amount) or 1
    
    if not item or amount < 1 then return end
    
    local shopItem
    for _, v in ipairs(Config.ShopItems) do
        if v.name == item then
            shopItem = v
            break
        end
    end
    
    if not shopItem then 
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Bu item satılmıyor!')
        return 
    end
    
    local totalPrice = shopItem.price * amount
    
    if QBCore then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player and Player.Functions.RemoveMoney('cash', totalPrice) then
            AddItemToPlayer(src, item, amount)
            TriggerClientEvent(GetEventName('wpfish:notify'), src, amount..'x '..shopItem.label..' satın aldın!')
        else
            TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Yeterli paran yok!')
        end
    end
end)

RegisterNetEvent(GetEventName('wpfish:getPlayerData'), function()
    local src = source
    local id = tostring(src)

    if not playerProgress[id] then
        playerProgress[id] = {
            xp = 0,
            level = 1,
            daily = {},
            lastReset = os.date('%Y-%m-%d')
        }
    end

    local progress = playerProgress[id]
    local tasks = Config.LevelSystem.dailyTasks[tonumber(os.date('%w')) + 1] or {}

    local charName, charId = 'Bilinmeyen', '-'
    if QBCore then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player and Player.PlayerData then
            charName = (Player.PlayerData.charinfo and (Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname)) or 'Bilinmeyen'
            charId = Player.PlayerData.citizenid or '-'
        end
    end

    TriggerClientEvent(GetEventName('wpfish:openUI'), src, {
        playerName = charName,
        charId = charId,
        level = progress.level,
        xp = progress.xp,
        maxXp = Config.LevelSystem.levels[progress.level] and Config.LevelSystem.levels[progress.level].max or 100,
        lastCatch = 'NONE',
        rodLevel = 1,
        tasks = tasks
    })
end)

RegisterNetEvent(GetEventName('wpfish:getFishList'), function()
    local src = source
    if not CanTrigger(src, 'fishlist') then return end
    
    local fishList = {}
    for _, fish in ipairs(Config.Fish) do
        local count = GetItemCount(src, fish.name)
        if count > 0 then
            table.insert(fishList, {
                name = fish.name,
                label = fish.label,
                count = count,
                price = fish.price,
                rarity = fish.rarity
            })
        end
    end
    
    TriggerClientEvent(GetEventName('wpfish:fishList'), src, fishList)
end)

local dynamicFishPrices = {}

function GetDynamicFishPrice(fishName, basePrice)
    if not dynamicFishPrices[fishName] then
        dynamicFishPrices[fishName] = basePrice
    end
    return dynamicFishPrices[fishName]
end

function UpdateDynamicFishPrice(fishName, soldCount)
    if not dynamicFishPrices[fishName] then return end
    if soldCount >= 10 then
        dynamicFishPrices[fishName] = math.max(1, math.floor(dynamicFishPrices[fishName] * 0.9))
    elseif soldCount <= 2 then
        dynamicFishPrices[fishName] = math.floor(dynamicFishPrices[fishName] * 1.1)
    end
end

function ResetDynamicFishPrices()
    for _, fish in ipairs(Config.Fish) do
        dynamicFishPrices[fish.name] = fish.price
    end
end


RegisterNetEvent(GetEventName('wpfish:getLeaderboard'), function()
    local src = source
    if not CanTrigger(src, 'leaderboard') then return end
    local today = os.date('%Y-%m-%d')
    local weekDay = tonumber(os.date('%w'))
    if weekDay == (Config.LeaderboardUpdateDay or 1) and lastReset ~= today then
        local leaderboard = GetLeaderboard()
        GiveWeeklyLeaderboardRewards(leaderboard)
        for id, data in pairs(playerProgress) do
            data.totalCaught = 0
        end
        SavePlayerProgress()
        lastReset = today
        ResetDynamicFishPrices()
    end
    local leaderboard = GetLeaderboard()
    TriggerClientEvent(GetEventName('wpfish:leaderboard'), src, leaderboard)
end)


RegisterNetEvent(GetEventName('wpfish:sellFish'), function(data)
    local src = source
    if not CanTrigger(src, 'sell') then return end
    local fishName = data.fish
    local count = tonumber(data.count) or 1
    if not fishName or count < 1 then return end
    local fishConfig
    for _, fish in ipairs(Config.Fish) do
        if fish.name == fishName then
            fishConfig = fish
            break
        end
    end
    if not fishConfig or not fishConfig.sellable then
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Bu balık satılamaz!')
        return
    end
    local price = GetDynamicFishPrice(fishName, fishConfig.price)
    local totalPrice = price * count
    if QBCore then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then
            local item = Player.Functions.GetItemByName(fishName)
            if item and item.amount >= count then
                RemoveItemFromPlayer(src, fishName, count)
                Player.Functions.AddMoney('cash', totalPrice)
                TriggerClientEvent(GetEventName('wpfish:notify'), src, count..'x '..fishConfig.label..' sattın! +$'..totalPrice)
                UpdateTaskProgress(src, 'sell', fishName, count)
                LogDiscord(src, 'sell', fishName, {fishLabel = fishConfig.label, count = count, price = totalPrice})

                UpdateDynamicFishPrice(fishName, count)
            else
                TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Yeterli balığın yok!')
            end
        end
    end
end)

function GetLeaderboard()
    local leaderboard = {}
    for id, data in pairs(playerProgress) do
        local playerName = 'ID:'..id
        local Player = QBCore.Functions.GetPlayer(tonumber(id))
        if Player and Player.PlayerData and Player.PlayerData.charinfo then
            playerName = (Player.PlayerData.charinfo.firstname or '') .. ' ' .. (Player.PlayerData.charinfo.lastname or '')
        end
        table.insert(leaderboard, {
            playerName = playerName,
            totalCaught = data.totalCaught or 0,
            level = data.level or 1,
            xp = data.xp or 0
        })
    end
    table.sort(leaderboard, function(a, b) return a.totalCaught > b.totalCaught end)
    return leaderboard
end

local lastRewardedWeek = nil

function GiveWeeklyLeaderboardRewards(leaderboard)
    if not Config.LeaderboardRewards then return end
    for i = 1, 3 do
        local entry = leaderboard[i]
        local reward = Config.LeaderboardRewards[i]
        if entry and reward then
            local src = nil

            for id, data in pairs(playerProgress) do
                if GetPlayerName(tonumber(id)) == entry.playerName then
                    src = tonumber(id)
                    break
                end
            end
            if src then
                if reward.money and reward.money > 0 then
                    local Player = QBCore.Functions.GetPlayer(src)
                    if Player then Player.Functions.AddMoney('cash', reward.money) end
                end
                if reward.item then
                    local Player = QBCore.Functions.GetPlayer(src)
                    if Player then Player.Functions.AddItem(reward.item, 1) end
                end
                if reward.notify then
                    TriggerClientEvent(GetEventName('wpfish:notify'), src, reward.notify)
                end
            end
        end
    end
end

RegisterNetEvent(GetEventName('wpfish:getTournamentStatus'), function()
    local src = source
    local status = {
        active = tournamentActive,
        timeLeft = tournamentActive and (tournamentEndTime - os.time()) or 0,
        scores = tournamentScores
    }
    TriggerClientEvent(GetEventName('wpfish:tournamentStatus'), src, status)
end)

RegisterNetEvent(GetEventName('wpfish:getTasks'), function()
    local src = source
    local id = tostring(src)
    local daily = playerProgress[id] and playerProgress[id].dailyTasks or {}
    local weekly = playerProgress[id] and playerProgress[id].weeklyTasks or {}
    TriggerClientEvent(GetEventName('wpfish:tasksData'), src, {daily = daily, weekly = weekly})
end)


local bannedPlayers = {}
local banIdCounter = 1
local BAN_FILE = 'fishing_bans.json'

function LoadBans()
    local file = LoadResourceFile(GetCurrentResourceName(), BAN_FILE)
    if file then
        local data = json.decode(file) or {}
        bannedPlayers = data.bans or {}
        banIdCounter = data.counter or 1
    else
        bannedPlayers = {}
        banIdCounter = 1
    end
    print('[wp-fishing] Ban listesi yüklendi: ' .. GetTableLength(bannedPlayers) .. ' kayıt')
end

function SaveBans()
    local data = {
        bans = bannedPlayers,
        counter = banIdCounter
    }
    SaveResourceFile(GetCurrentResourceName(), BAN_FILE, json.encode(data), -1)
end

function SaveBans()
    SaveResourceFile(GetCurrentResourceName(), BAN_FILE, json.encode(bannedPlayers), -1)
end

function GetTableLength(t)
    local count = 0
    for _ in pairs(t) do count = count + 1 end
    return count
end

function BanPlayer(src, reason, duration)
    local identifier = nil
    local playerName = 'Unknown'
    
    if src and src > 0 then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then
            identifier = Player.PlayerData.license
            playerName = GetPlayerName(src)
        end
    end
    
    if not identifier then
        print('[wp-fishing] Ban işlemi başarısız: Oyuncu bulunamadı')
        return false
    end
    
    local expireTime = duration and (os.time() + duration) or 2147483647 -
    local expireDate = os.date('%Y-%m-%d %H:%M:%S', expireTime)
    
    local banId = banIdCounter
    banIdCounter = banIdCounter + 1
    
    bannedPlayers[identifier] = {
        id = banId,
        name = playerName,
        reason = reason,
        banned = true,
        expire = expireDate,
        bannedby = 'wp-fishing-system',
        bannedAt = os.date('%Y-%m-%d %H:%M:%S'),
        duration = duration,
        license = identifier
    }
    
    SaveBans()
    

    if src and src > 0 then
        DropPlayer(src, 'Anti-Cheat: ' .. reason)
    end
    
    print('[wp-fishing] Oyuncu banlandı: ID#' .. banId .. ' - ' .. playerName .. ' (' .. identifier .. ') - Sebep: ' .. reason)
    return true
end

function UnbanPlayer(identifier)

    if tonumber(identifier) then
        local banId = tonumber(identifier)
        for license, ban in pairs(bannedPlayers) do
            if ban.id == banId then
                local playerName = ban.name
                bannedPlayers[license] = nil
                SaveBans()
                print('[wp-fishing] Ban kaldırıldı: ID#' .. banId .. ' - ' .. playerName)
                return true
            end
        end
        print('[wp-fishing] Ban ID bulunamadı: ' .. banId)
        return false
    end
    

    if bannedPlayers[identifier] then
        local banId = bannedPlayers[identifier].id
        local playerName = bannedPlayers[identifier].name
        bannedPlayers[identifier] = nil
        SaveBans()
        print('[wp-fishing] Ban kaldırıldı: ID#' .. banId .. ' - ' .. playerName)
        return true
    end
    
    print('[wp-fishing] Ban bulunamadı: ' .. identifier)
    return false
end

function IsPlayerBanned(identifier)
    if not bannedPlayers[identifier] then return false end
    
    local ban = bannedPlayers[identifier]
    if not ban.banned then return false end
    

    if ban.expire and ban.expire ~= '2147483647' then
        local expireTime = os.time({
            year = tonumber(string.sub(ban.expire, 1, 4)),
            month = tonumber(string.sub(ban.expire, 6, 7)),
            day = tonumber(string.sub(ban.expire, 9, 10)),
            hour = tonumber(string.sub(ban.expire, 12, 13)),
            min = tonumber(string.sub(ban.expire, 15, 16)),
            sec = tonumber(string.sub(ban.expire, 18, 19))
        })
        
        if os.time() > expireTime then

            UnbanPlayer(identifier)
            return false
        end
    end
    
    return true
end


RegisterCommand('fishingban', function(source, args, raw)
    if source ~= 0 then 
        return
    end
    
    if not args[1] then
        print('Kullanım: fishingban [license] [süre_saniye] [sebep]')
        return
    end
    
    local license = args[1]
    local duration = tonumber(args[2]) or 3600 
    local reason = table.concat(args, ' ', 3) or 'wp-fishing cheat'
    
    local expireTime = duration and (os.time() + duration) or 2147483647
    local expireDate = os.date('%Y-%m-%d %H:%M:%S', expireTime)
    
    local banId = banIdCounter
    banIdCounter = banIdCounter + 1
    
    bannedPlayers[license] = {
        id = banId,
        name = 'Manual Ban',
        reason = reason,
        banned = true,
        expire = expireDate,
        bannedby = 'wp-fishing-admin',
        bannedAt = os.date('%Y-%m-%d %H:%M:%S'),
        duration = duration,
        license = license
    }
    
    SaveBans()
    print('[wp-fishing] Oyuncu banlandı: ID#' .. banId .. ' - ' .. license .. ' - Sebep: ' .. reason)
end, true)

RegisterCommand('fishingunban', function(source, args, raw)
    if source ~= 0 then 
        return
    end
    
    if not args[1] then
        print('Kullanım: fishingunban [ban_id] veya fishingunban [license]')
        return
    end
    
    local identifier = args[1]
    
    if UnbanPlayer(identifier) then
        print('[wp-fishing] Ban kaldırma işlemi başarılı!')
    else
        print('[wp-fishing] Ban kaldırma işlemi başarısız!')
    end
end, true)

RegisterCommand('fishingbans', function(source, args, raw)
    if source ~= 0 then 
        return
    end
    
    print('[wp-fishing] Aktif Banlar:')
    local count = 0
    for license, ban in pairs(bannedPlayers) do
        if ban.banned then
            count = count + 1
            print(count .. '. ID#' .. ban.id .. ' - ' .. (ban.name or 'Unknown') .. ' (' .. license .. ') - ' .. ban.reason)
            print('   Banlayan: ' .. ban.bannedby .. ' | Tarih: ' .. ban.bannedAt .. ' | Süre: ' .. (ban.duration or 'Kalıcı'))
        end
    end
    
    if count == 0 then
        print('Aktif ban bulunmuyor.')
    end
end, true)


AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    
    if Player then
        local identifier = Player.PlayerData.license
        
        if IsPlayerBanned(identifier) then
            local ban = bannedPlayers[identifier]
            setKickReason('Banlandınız: ' .. ban.reason .. ' - Banlayan: ' .. ban.bannedby)
            CancelEvent()
        end
    end
end)

Citizen.CreateThread(function()
    LoadPlayerProgress()
    LoadBans()
    

    while true do
        Citizen.Wait(300000) -- 5 dakika
        
        local removedCount = 0
        for license, ban in pairs(bannedPlayers) do
            if ban.banned and ban.expire and ban.expire ~= '2147483647' then
                local expireTime = os.time({
                    year = tonumber(string.sub(ban.expire, 1, 4)),
                    month = tonumber(string.sub(ban.expire, 6, 7)),
                    day = tonumber(string.sub(ban.expire, 9, 10)),
                    hour = tonumber(string.sub(ban.expire, 12, 13)),
                    min = tonumber(string.sub(ban.expire, 15, 16)),
                    sec = tonumber(string.sub(ban.expire, 18, 19))
                })
                
                if os.time() > expireTime then
                    bannedPlayers[license] = nil
                    removedCount = removedCount + 1
                end
            end
        end
        
        if removedCount > 0 then
            SaveBans()
            print('[wp-fishing] ' .. removedCount .. ' ban süresi doldu ve kaldırıldı.')
        end
    end
end) 

RegisterCommand('balıkruhsatı', function(source, args, raw)
    local src = source
    if not args[1] then
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Kullanım: /balıkruhsatı [oyuncu id]')
        return
    end
    local target = tonumber(args[1])
    if not target then
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Geçersiz oyuncu id!')
        return
    end
    local hasLicense = GetItemCount(target, Config.LicenseItem) > 0
    if hasLicense then
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Oyuncunun balıkçılık ruhsatı VAR.')
    else
        TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Oyuncunun balıkçılık ruhsatı YOK.')
    end
end, false) 

RegisterNetEvent('wpfish:npcQuest:accept', function(questId)
    local src = source
    local id = tostring(src)
    playerProgress[id].npcQuest = { id = questId, progress = 0, completed = false }
    SavePlayerProgress()
    TriggerClientEvent(GetEventName('wpfish:notify'), src, 'Görev alındı!')
end)

function UpdateNPCQuestProgress(src, type, fish, count)
    local id = tostring(src)
    local quest = playerProgress[id].npcQuest
    if not quest or quest.completed then return end
    local questDef = Config.NPCQuests[quest.id]
    if questDef and questDef.type == type and questDef.fish == fish then
        quest.progress = (quest.progress or 0) + count
        if quest.progress >= questDef.count then
            quest.completed = true
            local Player = QBCore.Functions.GetPlayer(src)
            if Player and questDef.reward.money then Player.Functions.AddMoney('cash', questDef.reward.money) end
            if Player and questDef.reward.item then Player.Functions.AddItem(questDef.reward.item, 1) end
            TriggerClientEvent(GetEventName('wpfish:notify'), src, 'NPC görevi tamamlandı! Ödül kazandın.')
        end
        SavePlayerProgress()
    end
end

RegisterNetEvent('wpfish:npcQuest:progress', function(type, fish, count)
    UpdateNPCQuestProgress(source, type, fish, count)
end)

RegisterNetEvent('wpfish:npcQuest:get', function()
    local src = source
    local id = tostring(src)
    local quest = playerProgress[id] and playerProgress[id].npcQuest or nil
    TriggerClientEvent('wpfish:npcQuest:data', src, quest)
end) 
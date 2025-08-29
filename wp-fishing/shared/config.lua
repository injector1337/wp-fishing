Config = {}


Config.LevelFile = 'player_levels.json' 
-- Envanter sistemi seçimi: 'qb', 'ox', 'qb-ox'
-- 'qb': QBCore qb-inventory
-- 'ox': ox_inventory
-- 'qb-ox': QBCore + ox_inventory converter
Config.InventorySystem = 'ox'
Config.MySQLExport = 'oxmysql' -- veya 'mysql-async' 


-- Envanter sistemi seçimi: 'qbcore', 'esx', 'ox', 'qb-inventory', 'qb-core', 'qb-ox'
-- qbcore: Standart QBCore envanter sistemi (v.amount) - Eski QBCore sürümleri
-- esx: Standart ESX envanter sistemi (v.count) - ESX framework
-- ox: ox_inventory sistemi (v.count) - ox_inventory scripti
-- qb-inventory: qb-inventory sistemi (v.amount) - QBCore + qb-inventory
-- qb-core: QBCore core envanter sistemi (v.count) - Yeni QBCore sürümleri
-- qb-ox: QBCore + ox_inventory converter (v.count) - QBCore framework + ox_inventory


Config.DiscordWebhook = nil
Config.EventNames = nil

Config.FishingRodItem = 'fishingrod' -- Balık tutmak için gerekli item kodu 
Config.BaitItem = "fishbait" 
Config.LicenseItem = 'fishinglicense' -- Balıkçılık ruhsatı itemi

Config.FishingZones = {
    { label = 'Liman', center = vector3(-1840.0, -1200.0, 0.0), radius = 50.0 },
    { label = 'Kumsal', center = vector3(-1600.0, -1000.0, 0.0), radius = 60.0 },
}


Config.Fish = {
    { name = "catfish", label = "Kedi Balığı", price = 50, chance = 20, sellable = true, minXp = 8, maxXp = 15, rarity = "rare", requiredLevel = 1, zones = {"Liman", "Kumsal"} },
    { name = "perch", label = "Levrek", price = 50, chance = 20, sellable = true, minXp = 8, maxXp = 15, rarity = "epic", requiredLevel = 2, zones = {"Kumsal"} },
    { name = "r_white_sturgeon", label = "Mersin Balığı", price = 10, chance = 40, sellable = true, minXp = 3, maxXp = 7, rarity = "common", requiredLevel = 1, zones = {"Liman"} },
    { name = "rbluegill", label = "Somon", price = 60, chance = 15, sellable = true, minXp = 12, maxXp = 18, rarity = "rare", requiredLevel = 3, zones = {"Kumsal"} },
    { name = "owhiteseabass", label = "Palamut", price = 30, chance = 25, sellable = true, minXp = 6, maxXp = 12, rarity = "common", requiredLevel = 2, zones = {"Liman", "Kumsal"} },
    { name = "bonitosfish", label = "Bonitos Balığı", price = 30, chance = 10, sellable = true, minXp = 6, maxXp = 12, rarity = "rare", requiredLevel = 4, zones = {"Kumsal"} },
}

table.insert(Config.Fish, { name = "legendaryfish", label = "Efsanevi Balık", price = 1000, chance = 2, sellable = true, minXp = 50, maxXp = 100, rarity = "legendary", requiredLevel = 4, onlyHour = {22,23,0,1,2} })

Config.LevelRewards = {
    [2] = { money = 250, item = nil, notify = "Seviye 2! 250$ ödül kazandın." },
    [3] = { money = 500, item = "fishbait", notify = "Seviye 3! 500$ ve 1 yem kazandın." },
    [4] = { money = 1000, item = "fishingrod", notify = "Seviye 4! 1000$ ve yeni olta kazandın." },
    [5] = { money = 2000, item = nil, notify = "Seviye 5! 2000$ ödül kazandın." },
}

-- Balık tutma ayarları
Config.Fishing = {
    MinWait = 5000, -- ms Don't touch this now
    MaxWait = 10000, -- ms Don't touch this now
    MiniGameTime = 5000, -- ms, balık vurduğunda tepki süresi
    LoseChance = 15, -- %
    UseMinigame = true, -- true: scriptin kendi minigame'i, false: harici event
    UseNotifyUI = false, -- true: scriptin kendi notify UI'si, false: harici event
    CustomMinigameEvent = '', -- harici minigame event adı (örn: 'myminigame:start')
    CustomNotifyEvent = 'QBCore:Notify', -- harici notify event adı (örn: 'my_notify:show')
    -- Minigame sistemi seçimi: 'custom', 'ox_lib', 'qb-skillbar'
    MinigameSystem = 'ox_lib',
    -- Skill check ayarları
    SkillCheck = {
        BaseDuration = 1500, -- Temel süre (ms)
        DifficultyMultiplier = 1.0, -- Zorluk çarpanı
        QualityThresholds = {
            Easy = 20, -- Bu değer ve üzeri = kolay
            Medium = 10, -- Bu değer ve üzeri = orta
            Hard = 0 -- Bu değer ve altı = zor
        },
        -- Gelişmiş ox_lib ayarları
        AdvancedSettings = {
            Easy = {areaSize = 80, speedMultiplier = 1.0},
            Medium = {areaSize = 60, speedMultiplier = 1.5},
            Hard = {areaSize = 40, speedMultiplier = 2.0},
            Custom = {areaSize = 50, speedMultiplier = 1.8}
        },
        -- Tuş kombinasyonları
        KeyCombinations = {
            Basic = {'w', 'a', 's', 'd'}, -- Basit olta
            Advanced = {'w', 'a'}, -- Gelişmiş olta
            Premium = {'w'} -- Altın olta
        }
    }
}

-- Lider tablosu güncelleme (haftalık)
Config.LeaderboardUpdateDay = 1

-- Rate Limiting
Config.RateLimit = {
    MaxActions = 10,
    PerSeconds = 30
}

-- Event Name Obfuscation 
Config.EventObfuscate = false

-- Ped ayarları
Config.FisherPed = {
    model = 'a_m_m_eastsa_02',
    coords = vector3(-1845.0, -1196.0, 19.2),
    heading = 120.0,
    scenario = 'WORLD_HUMAN_STAND_FISHING',
    blip = {
        enabled = true,
        sprite = 68,
        color = 3,
        scale = 0.8,
        label = 'Balıkçı'
    },
    interactionType = 'default', -- 'qb-target', 'ox-target', 'drawtext', 'textui', 'default'
    targetLabel = 'Balıkçı ile konuş', -- target sistemleri için gösterilecek yazıyı ayarlayabilirsiniz.
}

-- Lider tablosu haftalık ödülleri için LeaderboardRewards tablosu ekle. İlk 3 için para ve/veya item ödülleri tanımlanacak.
Config.LeaderboardRewards = {
    [1] = { money = 2000, item = "fishingrod", notify = "Haftanın 1.si oldun! 2000$ ve yeni olta kazandın." },
    [2] = { money = 1000, item = "fishbait", notify = "Haftanın 2.si oldun! 1000$ ve yem kazandın." },
    [3] = { money = 500, item = nil, notify = "Haftanın 3.sü oldun! 500$ ödül kazandın." },
}

-- Seviye sistemi ve günlük görevler
Config.LevelSystem = {
    levels = {
        [1] = { min = 0,   max = 300 },
        [2] = { min = 301, max = 700 },
        [3] = { min = 701, max = 1000 },
        [4] = { min = 1001, max = 1400 },
        [5] = { min = 1401, max = 2000 }
    },
    dailyRewardMoney = 500, -- Günlük görev tamamlanınca verilen para
    dailyRewardXP = 25, -- Günlük görev tamamlanınca verilen XP
    dailyTasks = {
        -- Her gün için görevler (örnek)
        [1] = { -- Pazartesi
            { type = 'catch', fish = 'catfish', count = 3, xp = 10, money = 100, label = '3 Kedi Balığı Yakala' },
            { type = 'sell', fish = 'catfish', count = 5, xp = 8, money = 80, label = '5 Kedi Balığı Sat' }
        },

    }
} 

Config.ShopItems = {
    -- FISHING RODS
    { name = "fishingrod", label = "Balık Olta", price = 50 },
    { name = "basicrod", label = "Basit Olta", price = 100 },
    { name = "advrod", label = "Gelişmiş Olta", price = 500 },
    { name = "goldrod", label = "Altın Olta", price = 2000 },
    
    -- FISHING BAITS
    { name = "fishbait", label = "Balık Yemi", price = 25 },
    { name = "basicbait", label = "Standart Yem", price = 20 },
    { name = "premiumbait", label = "Premium Yem", price = 100 },
    
    -- LICENSE
    { name = "fishinglicense", label = "Balıkçılık Ruhsatı", price = 200 },
    
    -- OTHER ITEMS
    { name = "water", label = "Su Şişesi", price = 10 }
}

Config.TournamentConfig = {
    enabled = true,
    intervalMinutes = 60, -- Kaç dakikada bir otomatik başlasın
    durationMinutes = 10, -- Turnuva süresi (dk)
    notifyStart = "Balıkçılık turnuvası başladı! En çok balığı tut, ödülü kap!",
    notifyEnd = "Turnuva sona erdi! Kazananlar ödüllerini aldı.",
}
Config.TournamentRewards = {
    [1] = { money = 1500, item = "fishbait", notify = "Turnuva 1.si oldun! 1500$ ve yem kazandın." },
    [2] = { money = 750, item = nil, notify = "Turnuva 2.si oldun! 750$ ödül kazandın." },
    [3] = { money = 300, item = nil, notify = "Turnuva 3.sü oldun! 300$ ödül kazandın." },
} 

Config.DailyTasks = {
    [1] = { type = 'catch', fish = 'catfish', count = 3, xp = 10, money = 100, label = '3 Kedi Balığı Yakala' },
    [2] = { type = 'sell', fish = 'perch', count = 2, xp = 8, money = 80, label = '2 Levrek Sat' },
}
Config.WeeklyTasks = {
    [1] = { type = 'catch', fish = 'bonitosfish', count = 10, xp = 30, money = 300, label = '10 Bonitos Balığı Yakala' },
    [2] = { type = 'sell', fish = 'catfish', count = 15, xp = 25, money = 200, label = '15 Kedi Balığı Sat' },
} 

Config.Rods = {
    { name = "basicrod", label = "Basit Olta", price = 100, speed = 1.0, rareChance = 0, xpBonus = 0 },
    { name = "advrod", label = "Gelişmiş Olta", price = 500, speed = 0.8, rareChance = 5, xpBonus = 2 },
    { name = "goldrod", label = "Altın Olta", price = 2000, speed = 0.6, rareChance = 15, xpBonus = 5 }
}
Config.Baits = {
    { name = "basicbait", label = "Standart Yem", price = 20, rareChance = 0 },
    { name = "premiumbait", label = "Premium Yem", price = 100, rareChance = 10 }
} 

Config.NPCQuests = {
    [1] = { id = 1, label = 'Balıkçıdan Sipariş', type = 'catch', fish = 'catfish', count = 5, reward = { money = 500, item = nil }, description = 'Balıkçı senden 5 Kedi Balığı istiyor.' },
    [2] = { id = 2, label = 'Efsanevi Av', type = 'catch', fish = 'legendaryfish', count = 1, reward = { money = 2000, item = 'premiumbait' }, description = 'Bir efsanevi balık yakala ve getir.' }
} 




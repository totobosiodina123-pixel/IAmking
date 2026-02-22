--!strict
-- ================================================
-- INIT
-- ================================================

local Players         = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local RunService        = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService      = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Player    = Players.LocalPlayer
local Character = Player.Character or Player.CharacterAdded:Wait()
local Humanoid  = Character:WaitForChild("Humanoid")
local HRP       = Character:WaitForChild("HumanoidRootPart")
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ================================================
-- CONSTANTS
-- ================================================

local COLORS = {
    Main = Color3.fromRGB(12, 12, 14),
    Secondary = Color3.fromRGB(20, 20, 25),
    Accent = Color3.fromRGB(110, 80, 255),
    Text = Color3.fromRGB(240, 240, 240),
    TextDim = Color3.fromRGB(150, 150, 160),
    Success = Color3.fromRGB(80, 220, 120),
    Danger = Color3.fromRGB(255, 70, 70),
    Red = Color3.fromRGB(231, 76, 60),
    Green = Color3.fromRGB(46, 204, 113),
    Blue = Color3.fromRGB(0, 170, 255),
    Orange = Color3.fromRGB(255, 165, 0),
    DarkToggle = Color3.fromRGB(45, 40, 60),
    ToggleOff = Color3.fromRGB(40, 40, 45),
    ToggleOff2 = Color3.fromRGB(30, 30, 35),
    DropdownHover = Color3.fromRGB(35, 35, 40),
    DropdownSelected = Color3.fromRGB(80, 60, 120),
    DropdownBg = Color3.fromRGB(20, 20, 25),
    DarkButton = Color3.fromRGB(30, 25, 50),
}

local BOSS_NAMES = {}
local BOSS_FOLDERS = {}
local COLLECTOR_PATH = "Base.Collector_Floor1_0.Collector"
local PURCHASES_NAMES = {"Purshases", "Purchases"}
local TARGET_COLOR = BrickColor.new("Lime green")

local TIMINGS = {
    REBIRTH_WAIT = 2,
    UPDATE_DELAY = 0.1,
    TWEEN_DURATION = 0.3,
    BOSS_UPDATE = 0.5,
    LB_INTERVAL = 3,
}

local UI_CONFIG = {
    NAME = "aaaaaaaaa",
    CORNER_RADIUS = UDim.new(0, 10),
    CORNER_RADIUS_SM = UDim.new(0, 8),
    CORNER_ROUND = UDim.new(0, 6),
}

-- ================================================
-- REMOTE CACHING
-- ================================================

local REMOTES = {}

local function GetRemote(path)
    local obj = ReplicatedStorage:FindFirstChild("Assets")
    if not obj then return nil end
    obj = obj:FindFirstChild("Remotes")
    if not obj then return nil end
    for _, key in ipairs(path) do
        obj = obj:FindFirstChild(key)
        if not obj then return nil end
    end
    return obj
end

-- // cache all remotes
REMOTES.LimitBreak = GetRemote({"LimitBreaker", "LimitBreak"})
REMOTES.Rebirth = GetRemote({"Tycoon", "Rebirth"})
REMOTES.Speed = GetRemote({"Movements", "Speed"})
REMOTES.M1 = GetRemote({"Skills", "M1", "M1Attack"})
REMOTES.Skill = GetRemote({"Skills", "SKill"})
REMOTES.Awakening = GetRemote({"Skills", "Awakening", "ActivateAwakening"})

-- // cache path to tycoon
local TYCOONS_PATH = workspace:WaitForChild("Map"):WaitForChild("Tycoons")
local MapFolder = workspace:WaitForChild("Map"):WaitForChild("Boss")
local NPCFolder = workspace:WaitForChild("Map"):WaitForChild("NPCs"):WaitForChild("Spawns")
BOSS_FOLDERS = {
    WorldBosses = MapFolder:WaitForChild("WorldBoss"):WaitForChild("Bosses"),
    MetroBosses = MapFolder:WaitForChild("Metro"):WaitForChild("Bosses"),
    ShibuyaBosses = MapFolder:WaitForChild("Shibuya"):WaitForChild("Bosses"),
    LakeBosses = MapFolder:WaitForChild("Lac"):WaitForChild("Bosses"),
}

-- // find all NPCs folders under NPCFolder (structure: NPCFolder -> Spawn1/Spawn2/... -> NPC)
local function GetAllNPCFolders()
    local npcFolders = {}
    if NPCFolder then
        for _, child in ipairs(NPCFolder:GetChildren()) do
            local npc = child:FindFirstChild("NPC")
            if npc then
                table.insert(npcFolders, npc)
            end
        end
    end
    return npcFolders
end

-- ================================================
-- UTILITIES
-- ================================================

local function findDescendant(parent, path)
    if not parent then return nil end
    for part in path:gmatch("[^.]+") do
        parent = parent:FindFirstChild(part)
        if not parent then return nil end
    end
    return parent
end

local function extractPrice(priceText)
    if not priceText or priceText == "" then return 0 end
    local cleaned = tostring(priceText):gsub("[^%d]", "")
    return tonumber(cleaned) or 0
end

local function formatNumber(num)
    if not num then return "0" end
    local str = tostring(num)
    return str:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

local function IterateBossFolders(callback)
    for _, folder in ipairs({BOSS_FOLDERS.WorldBosses, BOSS_FOLDERS.MetroBosses, BOSS_FOLDERS.ShibuyaBosses, BOSS_FOLDERS.LakeBosses}) do
        callback(folder)
    end
end

-- ================================================
-- BOSS DISCOVERY
-- ================================================

local function DiscoverBosses()
    local discoveredBosses = {}
    local bossNameSet = {} -- // track unique names to avoid duplicates
    
    IterateBossFolders(function(folder)
        for _, model in ipairs(folder:GetChildren()) do
            if model:FindFirstChildOfClass("Humanoid") then
                -- // extract boss name and remove random number prefix (format: "123_BossName" -> "BossName")
                local cleanedName = model.Name:match("_(.+)") or model.Name
                
                -- // only add if we haven't seen this name before
                if not bossNameSet[cleanedName] then
                    table.insert(discoveredBosses, cleanedName)
                    bossNameSet[cleanedName] = true
                end
            end
        end
    end)
    
    return discoveredBosses
end

BOSS_NAMES = DiscoverBosses()

-- ================================================
-- GLOBAL STATE
-- ================================================

-- // initialize State globally to persist across reloads
if not _G.SorcState then
    _G.SorcState = {
        -- combat
        Flying = false,
        Noclip = false,
        InfJump = false,
        SpeedHack = false,
        FlySpeed = 80,
        WalkSpeed = 200,
        OriginalWalkSpeed = 16,

        -- farming
        AutoFarm = false,
        AutoFarmNPC = false,
        SelectedNPC = "none",
        SelectedBoss = BOSS_NAMES[1] or "none",
        LastDetectedNPCs = {},

        -- auto awakening
        AutoLB = false,
        AutoLBHealthThreshold = 50,
        AutoLBActivateDelay = 0.5,
        AutoLBCooldown = 60,
        AutoLBThresholdMetTime = 0,
        AutoLBLastActivation = 0,
        
        -- tycoon
        AutoRebirth = false,
        AutoCollect = false,
        AutoPurchase = false,
        FastCollect = false,
        CollectDelay = TIMINGS.UPDATE_DELAY,
        Timer = 0,

        -- ui
        Visible = true,
        IsMinimized = false,

        -- game state
        ActiveTycoon = nil,
        CurrentTarget = "None",
        YenStat = nil,
        CursedStat = nil,
        PromptConnection = nil,
        HumanoidRootPart = nil,
        LeaderStats = nil,
        LastDetectedBosses = {},
    }
end
local State = _G.SorcState

-- // reset tycoon on script reload to force reinitalization
State.ActiveTycoon = nil

-- // store original walkspeed on first run
if Humanoid then
    State.OriginalWalkSpeed = Humanoid.WalkSpeed
end

-- // initialize Auto Awakening settings if nil (for script reloads)
if State.AutoLBHealthThreshold == nil then State.AutoLBHealthThreshold = 50 end
if State.AutoLBActivateDelay == nil then State.AutoLBActivateDelay = 0.5 end
if State.AutoLBCooldown == nil then State.AutoLBCooldown = 60 end
if State.AutoLBThresholdMetTime == nil then State.AutoLBThresholdMetTime = 0 end
if State.AutoLBLastActivation == nil then State.AutoLBLastActivation = 0 end

local FlyVelocity, FlyGyro
local farmThread = nil

-- // disconnect all previous connections on reload
if _G.SorcConnections then
    for _, conn in ipairs(_G.SorcConnections) do
        if conn then
            pcall(function()
                if typeof(conn) == "RBXScriptConnection" and conn.Connected then
                    conn:Disconnect()
                end
            end)
        end
    end
end

_G.SorcConnections = {} -- // track all connections for cleanup
local connections = _G.SorcConnections

-- ================================================
-- BOSS DETECTION & NOTIFICATION
-- ================================================

local NotificationColors = {
    Spawn = Color3.fromRGB(46, 204, 113),      -- green
    Death = Color3.fromRGB(231, 76, 60),       -- red
    Respawn = Color3.fromRGB(52, 152, 219),    -- blue
}

local NotificationQueue = {}
local NotificationOffset = 0
local MAX_NOTIFICATIONS = 5

local function ShowNotification(message, notificationType)
    table.insert(NotificationQueue, {message = message, type = notificationType})
end

local function ProcessNotificationQueue()
    if #NotificationQueue == 0 then return end
    
    local notifData = table.remove(NotificationQueue, 1)
    local message = notifData.message
    local notificationType = notifData.type
    local color = NotificationColors[notificationType] or NotificationColors.Spawn
    
    local notifGui = Instance.new("ScreenGui")
    notifGui.Name = "ToastNotification"
    notifGui.ResetOnSpawn = false
    notifGui.DisplayOrder = 1000
    notifGui.IgnoreGuiInset = true
    notifGui.Parent = PlayerGui

    local notifFrame = Instance.new("Frame")
    notifFrame.Size = UDim2.new(0, 0, 0, 50)
    notifFrame.Position = UDim2.new(1, 0, 0, 10 + NotificationOffset)
    notifFrame.BackgroundColor3 = COLORS.Secondary
    notifFrame.BorderSizePixel = 0
    notifFrame.ZIndex = 100
    notifFrame.Parent = notifGui
    Instance.new("UICorner", notifFrame).CornerRadius = UDim.new(0, 8)

    local accentBar = Instance.new("Frame")
    accentBar.Size = UDim2.new(0, 3, 1, 0)
    accentBar.Position = UDim2.new(0, 0, 0, 0)
    accentBar.BackgroundColor3 = color
    accentBar.BorderSizePixel = 0
    accentBar.Parent = notifFrame
    Instance.new("UICorner", accentBar).CornerRadius = UDim.new(0, 2)

    local icon = Instance.new("TextLabel")
    icon.Size = UDim2.new(0, 30, 1, 0)
    icon.Position = UDim2.new(0, 10, 0, 0)
    icon.BackgroundTransparency = 1
    icon.Text = "[*]"
    icon.TextColor3 = color
    icon.TextSize = 16
    icon.Font = Enum.Font.GothamBold
    icon.TextXAlignment = Enum.TextXAlignment.Center
    icon.ZIndex = 101
    icon.Parent = notifFrame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -50, 1, 0)
    label.Position = UDim2.new(0, 45, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = message
    label.TextColor3 = COLORS.Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamMedium
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.ZIndex = 101
    label.Parent = notifFrame

    -- slide in
    task.spawn(function()
        TweenService:Create(notifFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quart), {
            Size = UDim2.new(0, 280, 0, 50),
            Position = UDim2.new(1, -290, 0, 10 + NotificationOffset)
        }):Play()

        task.wait(2.5)

        -- slide out
        TweenService:Create(notifFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quart), {
            Position = UDim2.new(1, 0, 0, 10 + NotificationOffset)
        }):Play()

        task.wait(0.3)
        notifGui:Destroy()
        
        -- reduce offset after notification is removed
        NotificationOffset = math.max(0, NotificationOffset - 60)
    end)
    
    -- increase offset for next notification
    NotificationOffset = NotificationOffset + 60
end

local BossState = {} -- // track boss states: "alive", "dead", "initial" (indexed on run)

local function CheckBossRespawn()
    local currentBosses = {}

    IterateBossFolders(function(folder)
        for _, boss in ipairs(folder:GetChildren()) do
            if boss:FindFirstChildOfClass("Humanoid") then
                local cleanedName = boss.Name:match("_(.+)") or boss.Name
                currentBosses[cleanedName] = true
            end
        end
    end)

    -- // check for spawned/respawned bosses
    for bossName in pairs(currentBosses) do
        if not State.LastDetectedBosses[bossName] then
            -- boss just spawned (was not in last detection)
            if BossState[bossName] == "dead" then
                -- boss respawned (was indexed, died, and now recreated)
                ShowNotification(bossName .. " has respawned!", "BossRespawn")
            else
                -- boss spawned (new boss, not indexed before)
                ShowNotification(bossName .. " has spawned!", "BossSpawn")
            end
            State.LastDetectedBosses[bossName] = true
            BossState[bossName] = "alive"

            -- add to BOSS_NAMES if not already there
            if not table.find(BOSS_NAMES, bossName) then
                table.insert(BOSS_NAMES, bossName)
                table.sort(BOSS_NAMES) -- keep sorted alphabetically
                -- refresh the dropdown to show new boss
                if buildDropdownOptions then
                    buildDropdownOptions()
                end
            end
        end
    end

    -- // check for dead bosses
    for bossName in pairs(State.LastDetectedBosses) do
        if not currentBosses[bossName] then
            -- boss died (was in last detection but not in current)
            if BossState[bossName] ~= "dead" then
                BossState[bossName] = "dead"
                State.LastDetectedBosses[bossName] = nil
                ShowNotification(bossName .. " has died!", "BossDeath")
            end
        end
    end
end

-- // initialize detected bosses on first run to avoid false spawn notifications
local function initializeDetectedBosses()
    local foundNewBoss = false
    IterateBossFolders(function(folder)
        for _, boss in ipairs(folder:GetChildren()) do
            if boss:FindFirstChildOfClass("Humanoid") then
                local cleanedName = boss.Name:match("_(.+)") or boss.Name
                State.LastDetectedBosses[cleanedName] = true
                BossState[cleanedName] = "initial" -- mark as initially detected to prevent spawn notification
                -- add to BOSS_NAMES if not already there
                if not table.find(BOSS_NAMES, cleanedName) then
                    table.insert(BOSS_NAMES, cleanedName)
                    foundNewBoss = true
                    table.sort(BOSS_NAMES) -- keep sorted alphabetically
                    -- refresh the dropdown to show new boss
                    task.wait(0.1)
                    ShowNotification(cleanedName .. " has spawned!", "BossSpawn")
                end
            end
        end
    end)
    -- // refresh dropdown if new bosses were found
    if foundNewBoss and buildDropdownOptions then
        buildDropdownOptions()
    end
end
local CurrentBossCache = {boss = nil, hum = nil, hrp = nil, time = 0}

local function GetTargetBoss()
    -- // cache boss search results to avoid excessive iteration
    local now = tick()
    if CurrentBossCache.time and (now - CurrentBossCache.time) < 0.1 and CurrentBossCache.boss then
        if CurrentBossCache.hum.Health > 0 then
            return CurrentBossCache.boss, CurrentBossCache.hum, CurrentBossCache.hrp
        end
    end

    local targetName = State.SelectedBoss:lower()
    local found = false
    IterateBossFolders(function(folder)
        if found then return end
        for _, boss in ipairs(folder:GetChildren()) do
            if boss.Name:lower():find(targetName) then
                local hum = boss:FindFirstChildOfClass("Humanoid")
                local hrp = boss:FindFirstChild("HumanoidRootPart")
                if hum and hum.Health > 0 and hrp then
                    CurrentBossCache = {boss = boss, hum = hum, hrp = hrp, time = now}
                    found = true
                    break
                end
            end
        end
    end)
    return found and CurrentBossCache.boss, found and CurrentBossCache.hum, found and CurrentBossCache.hrp
end

local function SelectBoss(bossName)
    State.SelectedBoss = bossName
    CurrentBossCache = {boss = nil, hum = nil, hrp = nil, time = 0} -- Invalidate cache
    return State.SelectedBoss
end

local function FindBossModel(bossName)
    -- // find boss model without health checks (includes unrendered bosses)
    local targetName = bossName:lower()
    local found = false
    local result = nil
    IterateBossFolders(function(folder)
        if found then return end
        for _, boss in ipairs(folder:GetChildren()) do
            if boss.Name:lower():find(targetName) and boss:FindFirstChildOfClass("Humanoid") then
                result = boss
                found = true
                break
            end
        end
    end)
    return result
end

local function TeleportToBoss(bossName)
    local boss = FindBossModel(bossName)
    if boss and HRP then
        local targetCFrame = boss:GetPivot()
        HRP.CFrame = targetCFrame * CFrame.new(0, 0, 10)
        return true
    end
    return false
end

local function SpamSkills(boss, bossHum, bossHRP)
    pcall(function()
        for _, key in ipairs({Enum.KeyCode.One, Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C, Enum.KeyCode.V, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.T}) do
            VirtualInputManager:SendKeyEvent(true, key, false, game)
            task.defer(function() VirtualInputManager:SendKeyEvent(false, key, false, game) end)
        end
    end)
    if REMOTES.M1 then pcall(function() REMOTES.M1:FireServer(bossHRP) REMOTES.M1:FireServer(boss) end) end
    if REMOTES.Skill then pcall(function() REMOTES.Skill:FireServer(boss) REMOTES.Skill:FireServer(bossHRP) end) end
end

-- ================================================
-- NPC DETECTION & FARMING
-- ================================================
local NPC_NAMES = {}

-- // extract NPC name from HealthGUI (format: "CharacterName (model name)")
local function GetNPCName(npc)
    local head = npc:FindFirstChild("Head")
    if head then
        local healthGUI = head:FindFirstChild("HealthGUI")
        if healthGUI then
            local charName = healthGUI:FindFirstChild("CharacterName")
            if charName and charName:IsA("TextLabel") then
                local modelName = npc.Name:match("_(.+)") or npc.Name
                return charName.Text .. " (" .. modelName .. ")"
            end
        end
    end
    return nil
end

-- // discover all NPCs in the game by iterating through NPC folders and extracting names from HealthGUIs
local function DiscoverNPCs()
    local discoveredNPCs = {}
    local npcFolders = GetAllNPCFolders()

    for _, npcFolder in ipairs(npcFolders) do
        for _, npc in ipairs(npcFolder:GetChildren()) do
            if npc:FindFirstChildOfClass("Humanoid") then
                local name = GetNPCName(npc)
                if name then
                    table.insert(discoveredNPCs, name)
                end
            end
        end
    end

    return discoveredNPCs
end

NPC_NAMES = DiscoverNPCs()

-- // set default selected NPC to first in list on initial load
if #NPC_NAMES > 0 then
    State.SelectedNPC = NPC_NAMES[1]
else
    State.SelectedNPC = "None"
end

-- // iterate through all NPC folders and their NPCs
local function IterateNPCFolders(callback)
    local npcFolders = GetAllNPCFolders()
    for _, npcFolder in ipairs(npcFolders) do
        callback(npcFolder)
    end
end

-- // cached for performance since this is called every frame during NPC farming
-- // cache is invalidated when SelectedNPC changes or after 0.1s to ensure we don't target dead NPCs or miss newly spawned ones
local NPCCache = {npc = nil, hum = nil, hrp = nil, time = 0}

-- // extract model name from display name (format: "CharacterName (model name)" -> "model name") 
-- // for better matching since some NPCs have same display name but different models 
-- // If format doesn't match, return original display name for backward compatibility
local function ExtractModelName(displayName)
    local modelName = displayName:match("%(([^)]+)%)")
    return modelName or displayName
end

local function GetTargetNPC()
    local now = tick()
    if NPCCache.time and (now - NPCCache.time) < 0.1 and NPCCache.npc then
        if NPCCache.hum.Health > 0 then
            return NPCCache.npc, NPCCache.hum, NPCCache.hrp
        end
    end

    local targetName = State.SelectedNPC:lower()
    local targetModelName = ExtractModelName(State.SelectedNPC):lower()
    local found = false
    IterateNPCFolders(function(infoFolder)
        if found then return end
        for _, npc in ipairs(infoFolder:GetChildren()) do
            if npc:FindFirstChildOfClass("Humanoid") then
                local name = GetNPCName(npc)
                local npcModelName = npc.Name:match("_(.+)") or npc.Name
                -- match by display name or model name
                local matches = (name and name:lower():find(targetName)) or 
                                (npcModelName:lower():find(targetModelName))
                if matches then
                    local hum = npc:FindFirstChildOfClass("Humanoid")
                    local hrp = npc:FindFirstChild("HumanoidRootPart")
                    if hum and hum.Health > 0 and hrp then
                        NPCCache = {npc = npc, hum = hum, hrp = hrp, time = now}
                        found = true
                        break
                    end
                end
            end
        end
    end)
    return found and NPCCache.npc, found and NPCCache.hum, found and NPCCache.hrp
end

local function SelectNPC(npcName)
    State.SelectedNPC = npcName
    NPCCache = {npc = nil, hum = nil, hrp = nil, time = 0}
    return State.SelectedNPC
end

local function FindNPCModel(npcName)
    local targetName = npcName:lower()
    local targetModelName = ExtractModelName(npcName):lower()
    local found = false
    local result = nil
    IterateNPCFolders(function(infoFolder)
        if found then return end
        for _, npc in ipairs(infoFolder:GetChildren()) do
            if npc:FindFirstChildOfClass("Humanoid") then
                local name = GetNPCName(npc)
                local npcModelName = npc.Name:match("_(.+)") or npc.Name
                -- match by display name or model name
                local matches = (name and name:lower():find(targetName)) or 
                                (npcModelName:lower():find(targetModelName))
                if matches then
                    result = npc
                    found = true
                    break
                end
            end
        end
    end)
    return result
end

local function TeleportToNPC(npcName)
    local npc = FindNPCModel(npcName)
    if npc and HRP then
        local targetCFrame = npc:GetPivot()
        HRP.CFrame = targetCFrame * CFrame.new(0, 0, 10)
        return true
    end
    return false
end

local function StartFarmNPC()
    if farmThread then return end
    farmThread = task.spawn(function()
        local npcIndex = 1
        while State.AutoFarmNPC do
            local npc, npcHum, npcHRP = GetTargetNPC()
            if npc and npcHRP then
                if HRP then
                    HRP.CFrame = npcHRP.CFrame * CFrame.new(0, 0, 4)
                    HRP.CFrame = CFrame.lookAt(HRP.Position, npcHRP.Position)
                end
                SpamSkills(npc, npcHum, npcHRP)
            else
                -- try to find next available NPC
                local foundNext = false
                for i = npcIndex, #NPC_NAMES do
                    local nextNPCName = NPC_NAMES[i]
                    local nextNPC = FindNPCModel(nextNPCName)
                    if nextNPC and nextNPC:FindFirstChildOfClass("Humanoid") then
                        local hum = nextNPC:FindFirstChildOfClass("Humanoid")
                        if hum and hum.Health > 0 then
                            -- found a valid NPC, switch to it
                            SelectNPC(nextNPCName)
                            npcIndex = i
                            foundNext = true
                            break
                        end
                    end
                end
                
                -- // if no NPC found from current index, wrap around and search from beginning
                if not foundNext then
                    for i = 1, npcIndex - 1 do
                        local nextNPCName = NPC_NAMES[i]
                        local nextNPC = FindNPCModel(nextNPCName)
                        if nextNPC and nextNPC:FindFirstChildOfClass("Humanoid") then
                            local hum = nextNPC:FindFirstChildOfClass("Humanoid")
                            if hum and hum.Health > 0 then
                                SelectNPC(nextNPCName)
                                npcIndex = i
                                foundNext = true
                                break
                            end
                        end
                    end
                end
                
                -- // if still no NPC found, wait before retrying
                if not foundNext then
                    task.wait(1)
                end
            end
            task.wait(0.1)
        end
        farmThread = nil
    end)
end

local function StopFarmNPC()
    State.AutoFarmNPC = false
    if farmThread then farmThread = nil end
end


-- ================================================
-- TYCOON FEATURES
-- ================================================
local function toggleFastCollect(enabled)
    if enabled then
        State.PromptConnection = ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
            fireproximityprompt(prompt)
        end)
        table.insert(connections, State.PromptConnection)
    elseif State.PromptConnection then
        State.PromptConnection:Disconnect()
        State.PromptConnection = nil
    end
end

local function handleAutoCollect()
    if not State.AutoCollect or not State.HumanoidRootPart or not State.ActiveTycoon then return end
    local collector = findDescendant(State.ActiveTycoon, COLLECTOR_PATH)
    if collector and collector.BrickColor == TARGET_COLOR and collector:FindFirstChild("TouchInterest") then
        firetouchinterest(collector, State.HumanoidRootPart, 0)
        firetouchinterest(collector, State.HumanoidRootPart, 1)
    end
end

local function categorizePurchases()
    if not State.ActiveTycoon or not State.YenStat then return nil, 0 end
    local purchases = State.ActiveTycoon:FindFirstChild(PURCHASES_NAMES[1]) 
        or State.ActiveTycoon:FindFirstChild(PURCHASES_NAMES[2])
    if not purchases then return nil, 0 end
    
    local tiers = {yen = {}, cursed = {}, normal = {}}
    local totalButtons = 0
    
    for _, folder in pairs(purchases:GetChildren()) do
        local folderNameLower = folder.Name:lower()
        for _, model in pairs(folder:GetChildren()) do
            local base = model:FindFirstChild("base")
            if base and base:FindFirstChild("TouchInterest") then
                totalButtons = totalButtons + 1
                local priceObj = model:FindFirstChild("buttonPrice") and model.buttonPrice:FindFirstChild("price")
                local price = extractPrice(priceObj and (priceObj.Text or priceObj.Value))
                
                if State.YenStat.Value >= price then
                    local data = {Part = base, Name = model.Name}
                    if folderNameLower:find("dropper_yen") then
                        table.insert(tiers.yen, data)
                    elseif folderNameLower:find("dropper") then
                        table.insert(tiers.cursed, data)
                    else
                        table.insert(tiers.normal, data)
                    end
                end
            end
        end
    end
    return tiers, totalButtons
end

local function handleAutoPurchase(targetLabel)
    if not State.HumanoidRootPart or not State.ActiveTycoon then return end
    local tiers, totalButtons = categorizePurchases()
    if not tiers then return end
    
    local target = tiers.yen[1] or tiers.cursed[1] or tiers.normal[1]
    if target then
        State.CurrentTarget = target.Name
        -- // only actually purchase if auto purchase is enabled
        if State.AutoPurchase then
            firetouchinterest(target.Part, State.HumanoidRootPart, 0)
            firetouchinterest(target.Part, State.HumanoidRootPart, 1)
        end
    else
        State.CurrentTarget = totalButtons > 0 and "none" or "maxed out"
    end
    
    targetLabel.Text = "next: " .. State.CurrentTarget
    if totalButtons == 0 and State.AutoRebirth and REMOTES.Rebirth then
        REMOTES.Rebirth:FireServer()
        task.wait(TIMINGS.REBIRTH_WAIT)
    end
end

-- ================================================
-- FARMING LOGIC
-- ================================================
local function StartFarm()
    if farmThread then return end
    farmThread = task.spawn(function()
        while State.AutoFarm do
            local boss, bossHum, bossHRP = GetTargetBoss()
            if boss and bossHRP then
                if HRP then
                    HRP.CFrame = bossHRP.CFrame * CFrame.new(0, 0, 4)
                    HRP.CFrame = CFrame.lookAt(HRP.Position, bossHRP.Position)
                end
                SpamSkills(boss, bossHum, bossHRP)
            else
                task.wait(1)
            end
            task.wait(0.1)
        end
        farmThread = nil
    end)
end

local function StopFarm()
    State.AutoFarm = false
    if farmThread then farmThread = nil end
end

-- ================================================
-- MOVEMENT LOGIC
-- ================================================
local FLIGHT_KEYS = {
    W = Enum.KeyCode.W, S = Enum.KeyCode.S,
    A = Enum.KeyCode.A, D = Enum.KeyCode.D,
    Space = Enum.KeyCode.Space, Control = Enum.KeyCode.LeftControl
}

local function StartFly()
    Character = Player.Character
    if not Character then return end
    HRP = Character:FindFirstChild("HumanoidRootPart")
    Humanoid = Character:FindFirstChildOfClass("Humanoid")
    if Humanoid then Humanoid.PlatformStand = true end
    
    FlyVelocity = Instance.new("BodyVelocity")
    FlyVelocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    FlyVelocity.Velocity = Vector3.zero
    FlyVelocity.Parent = HRP
    
    FlyGyro = Instance.new("BodyGyro")
    FlyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
    FlyGyro.D = 100
    FlyGyro.Parent = HRP
    
    RunService:BindToRenderStep("SorcFly", 200, function()
        if not State.Flying or not HRP then return end
        local cam = workspace.CurrentCamera
        local dir = Vector3.zero
        
        if UserInputService:IsKeyDown(FLIGHT_KEYS.W) then dir += cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(FLIGHT_KEYS.S) then dir -= cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(FLIGHT_KEYS.A) then dir -= cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(FLIGHT_KEYS.D) then dir += cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(FLIGHT_KEYS.Space) then dir += Vector3.new(0, 1, 0) end
        if UserInputService:IsKeyDown(FLIGHT_KEYS.Control) then dir -= Vector3.new(0, 1, 0) end
        
        FlyVelocity.Velocity = dir.Magnitude > 0 and dir.Unit * State.FlySpeed or Vector3.zero
        FlyGyro.CFrame = cam.CFrame
    end)
end

local function StopFly()
    State.Flying = false
    RunService:UnbindFromRenderStep("SorcFly")
    if FlyVelocity then FlyVelocity:Destroy() end
    if FlyGyro then FlyGyro:Destroy() end
    if Humanoid then Humanoid.PlatformStand = false end
end

-- ================================================
-- EVENTS & GAME LOOP
-- ================================================
local function setupEventHandlers()
    table.insert(connections, RunService.Stepped:Connect(function()
        if State.Noclip and Character then
            for _, p in ipairs(Character:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end
        if State.SpeedHack and Humanoid and Humanoid.WalkSpeed ~= State.WalkSpeed then
            Humanoid.WalkSpeed = State.WalkSpeed
        end
    end))

    table.insert(connections, UserInputService.JumpRequest:Connect(function()
        if State.InfJump and Character then
            local hum = Character:FindFirstChildOfClass("Humanoid")
            if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
        end
    end))

    -- // auto awakening
    table.insert(connections, task.spawn(function()
        while true do
            task.wait(0.1)
            if State.AutoLB then
                pcall(function()
                    local char = Player.Character
                    if not char then return end
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if not hum or hum.Health <= 0 then return end

                    local healthPercent = (hum.Health / hum.MaxHealth) * 100
                    if healthPercent > State.AutoLBHealthThreshold then
                        State.AutoLBThresholdMetTime = 0
                        return
                    end

                    local now = tick()

                    if (now - State.AutoLBLastActivation) < State.AutoLBCooldown then
                        return
                    end

                    if State.AutoLBThresholdMetTime == 0 then
                        State.AutoLBThresholdMetTime = now
                    end

                    if (now - State.AutoLBThresholdMetTime) < State.AutoLBActivateDelay then
                        return
                    end

                    if REMOTES.Awakening then
                        REMOTES.Awakening:FireServer()
                        State.AutoLBLastActivation = now
                        State.AutoLBThresholdMetTime = 0
                    end
                end)
            end
        end
    end))

    table.insert(connections, Player.CharacterAdded:Connect(function(char)
        Character = char
        Humanoid = char:WaitForChild("Humanoid")
        HRP = char:WaitForChild("HumanoidRootPart")
        if State.AutoFarm then StartFarm() end
    end))
end

-- ================================================
-- TYCOON DETECTION & STATS
-- ================================================
local function initializeTycoon()
    
    -- // 1: check for attribute
    local charName = Player:GetAttribute("ActiveCharacter")
    if charName then
        State.ActiveTycoon = TYCOONS_PATH:FindFirstChild("Tycoon" .. charName)
        if State.ActiveTycoon then return true end
    end
    
    -- // 2: look for tycoon owned by player (by checking owner properties)
    for _, tycoon in ipairs(TYCOONS_PATH:GetChildren()) do
        local owner = tycoon:GetAttribute("Owner") or tycoon:GetAttribute("PlayerName") or tycoon:GetAttribute("UserId")
        if owner == Player.Name or owner == Player.UserId then
            State.ActiveTycoon = tycoon
            return true
        end
        
        local playerNamePart = tycoon:FindFirstChild("PlayerName")
        if playerNamePart and (playerNamePart:IsA("StringValue") or playerNamePart:IsA("TextLabel")) then
            if playerNamePart.Value == Player.Name or tostring(playerNamePart.Value) == Player.Name then
                State.ActiveTycoon = tycoon
                return true
            end
        end
    end
    
    -- // 3: if player has UserId, try Tycoon{UserId}
    State.ActiveTycoon = TYCOONS_PATH:FindFirstChild("Tycoon" .. tostring(Player.UserId))
    if State.ActiveTycoon then return true end
    
    -- // 4: if there's only one tycoon, assume it's the player's
    local children = TYCOONS_PATH:GetChildren()
    if #children == 1 then
        State.ActiveTycoon = children[1]
        return true
    end
    
    return false
end

local function updatePlayerCache()
    State.HumanoidRootPart = Character and Character:FindFirstChild("HumanoidRootPart")
    if not State.HumanoidRootPart then return false end
    State.LeaderStats = Player:FindFirstChild("leaderstats")
    if not State.LeaderStats then return false end
    State.YenStat = State.LeaderStats:FindFirstChild("Yen")
    State.CursedStat = State.LeaderStats:FindFirstChild("Cursed Energy")
    return State.YenStat ~= nil
end

-- ================================================
-- GUI
-- ================================================
pcall(function() if Player.PlayerGui:FindFirstChild("aaaaaaaaa") then Player.PlayerGui.aaaaaaaaa:Destroy() end end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "aaaaaaaaa"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = Player.PlayerGui

local Border = Instance.new("Frame")
Border.Name = "Border"
Border.Size = UDim2.new(0, 262, 0, 482)
Border.Position = UDim2.new(0, 70, 0.5, -241)
Border.BackgroundColor3 = COLORS.Accent
Border.BorderSizePixel = 0
Border.Parent = ScreenGui
Instance.new("UICorner", Border).CornerRadius = UDim.new(0, 12)

local Main = Instance.new("Frame")
Main.Name = "Main"
Main.Size = UDim2.new(1, -2, 1, -2)
Main.Position = UDim2.new(0, 1, 0, 1)
Main.BackgroundColor3 = COLORS.Main
Main.BorderSizePixel = 0
Main.Parent = Border
Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 11)

-- Header
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 50)
Header.BackgroundTransparency = 1
Header.Parent = Main

-- Rotating Image beside title
local ICON_ASSET_ID = 0 -- Replace with your Roblox image asset ID (e.g., 123456789012345)

local IconImage = Instance.new("ImageLabel")
IconImage.Size = UDim2.new(0, 28, 0, 28)
IconImage.Position = UDim2.new(0, 12, 0.5, -14)
IconImage.BackgroundTransparency = 1
IconImage.Image = ICON_ASSET_ID > 0 and "rbxassetid://" .. ICON_ASSET_ID or ""
IconImage.Parent = Header

-- Rotation animation
task.spawn(function()
    local angle = 0
    local rotationSpeed = 2 -- radians per second
    
    while IconImage and IconImage.Parent do
        angle = angle + rotationSpeed * RunService.Heartbeat:Wait()
        IconImage.Rotation = math.deg(angle)
        task.wait()
    end
end)

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(1, -60, 1, 0)
TitleLbl.Position = UDim2.new(0, 15, 0, 0)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Text = "qualityslop tycoon"
TitleLbl.RichText = true
TitleLbl.TextColor3 = COLORS.Text
TitleLbl.TextSize = 14
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 30, 0, 30)
MinBtn.Position = UDim2.new(1, -75, 0.5, -15)
MinBtn.BackgroundColor3 = COLORS.Secondary
MinBtn.BorderSizePixel = 0
MinBtn.Text = "-"
MinBtn.TextColor3 = COLORS.TextDim
MinBtn.TextSize = 18
MinBtn.Font = Enum.Font.GothamBold
MinBtn.Parent = Header
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 8)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -40, 0.5, -15)
CloseBtn.BackgroundColor3 = COLORS.Secondary
CloseBtn.BorderSizePixel = 0
CloseBtn.Text = "x"
CloseBtn.TextColor3 = COLORS.TextDim
CloseBtn.TextSize = 18
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.Parent = Header
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 8)

-- // dragging
local dragging, dragStart, startPos
Header.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true dragStart = i.Position startPos = Border.Position end end)
Header.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
UserInputService.InputChanged:Connect(function(i) if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then local d = i.Position - dragStart Border.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y) end end)


MinBtn.MouseButton1Click:Connect(function()
    State.IsMinimized = not State.IsMinimized
    local targetSize = State.IsMinimized and UDim2.new(0, 262, 0, 50) or UDim2.new(0, 262, 0, 482)
    TweenService:Create(Border, TweenInfo.new(0.3, Enum.EasingStyle.Quart), { Size = targetSize }):Play()
    MinBtn.Text = State.IsMinimized and "+" or "-"
end)

CloseBtn.MouseButton1Click:Connect(function() Border.Visible = false end)

local SF = Instance.new("ScrollingFrame")
SF.Size = UDim2.new(1, 0, 1, -55)
SF.Position = UDim2.new(0, 0, 0, 55)
SF.BackgroundTransparency = 1
SF.BorderSizePixel = 0
SF.ScrollBarThickness = 0
SF.CanvasSize = UDim2.new(0, 0, 0, 600)
SF.Parent = Main

local Y = 5

local statsCard = Instance.new("Frame")
statsCard.Size = UDim2.new(1, -20, 0, 90)
statsCard.Position = UDim2.new(0, 10, 0, Y)
statsCard.BackgroundColor3 = COLORS.Secondary
statsCard.BorderSizePixel = 0
statsCard.Parent = SF
Instance.new("UICorner", statsCard).CornerRadius = UDim.new(0, 8)

local tycoonLabel = Instance.new("TextLabel")
tycoonLabel.Size = UDim2.new(1, -20, 0, 16)
tycoonLabel.Position = UDim2.new(0, 10, 0, 6)
tycoonLabel.BackgroundTransparency = 1
tycoonLabel.Text = "Tycoon: Waiting..."
tycoonLabel.TextColor3 = COLORS.TextDim
tycoonLabel.TextSize = 13
tycoonLabel.Font = Enum.Font.GothamMedium
tycoonLabel.TextXAlignment = Enum.TextXAlignment.Left
tycoonLabel.Parent = statsCard

local yenLabel = Instance.new("TextLabel")
yenLabel.Size = UDim2.new(1, -20, 0, 16)
yenLabel.Position = UDim2.new(0, 10, 0, 27)
yenLabel.BackgroundTransparency = 1
yenLabel.Text = "Yen: 0"
yenLabel.TextColor3 = COLORS.Success
yenLabel.TextSize = 13
yenLabel.Font = Enum.Font.GothamMedium
yenLabel.TextXAlignment = Enum.TextXAlignment.Left
yenLabel.Parent = statsCard

local cursedLabel = Instance.new("TextLabel")
cursedLabel.Size = UDim2.new(1, -20, 0, 16)
cursedLabel.Position = UDim2.new(0, 10, 0, 48)
cursedLabel.BackgroundTransparency = 1
cursedLabel.Text = "Cursed Energy: 0"
cursedLabel.TextColor3 = COLORS.Blue
cursedLabel.TextSize = 13
cursedLabel.Font = Enum.Font.GothamMedium
cursedLabel.TextXAlignment = Enum.TextXAlignment.Left
cursedLabel.Parent = statsCard

local targetLabel = Instance.new("TextLabel")
targetLabel.Size = UDim2.new(1, -20, 0, 16)
targetLabel.Position = UDim2.new(0, 10, 0, 69)
targetLabel.BackgroundTransparency = 1
targetLabel.Text = "Next button: none"
targetLabel.TextColor3 = COLORS.Orange
targetLabel.TextSize = 13
targetLabel.Font = Enum.Font.GothamMedium
targetLabel.TextXAlignment = Enum.TextXAlignment.Left
targetLabel.Parent = statsCard

Y += 105

local function AddStatus()
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, -20, 0, 100)
    card.Position = UDim2.new(0, 10, 0, Y)
    card.BackgroundColor3 = COLORS.Secondary
    card.BorderSizePixel = 0
    card.Parent = SF
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

    local indicator = Instance.new("Frame")
    indicator.Size = UDim2.new(0, 4, 0, 30)
    indicator.Position = UDim2.new(0, 10, 0.5, -15)
    indicator.BackgroundColor3 = COLORS.Danger
    indicator.BorderSizePixel = 0
    indicator.Parent = card
    Instance.new("UICorner", indicator)

    local bossName = Instance.new("TextLabel")
    bossName.Size = UDim2.new(1, -30, 0, 20)
    bossName.Position = UDim2.new(0, 20, 0, 8)
    bossName.BackgroundTransparency = 1
    bossName.Text = "Idle"
    bossName.TextColor3 = COLORS.TextDim
    bossName.TextSize = 13
    bossName.Font = Enum.Font.GothamBold
    bossName.TextXAlignment = Enum.TextXAlignment.Left
    bossName.Parent = card

    local healthText = Instance.new("TextLabel")
    healthText.Size = UDim2.new(1, -30, 0, 16)
    healthText.Position = UDim2.new(0, 20, 0, 30)
    healthText.BackgroundTransparency = 1
    healthText.Text = "hp: nil"
    healthText.TextColor3 = COLORS.TextDim
    healthText.TextSize = 11
    healthText.Font = Enum.Font.GothamMedium
    healthText.TextXAlignment = Enum.TextXAlignment.Left
    healthText.Parent = card

    local distText = Instance.new("TextLabel")
    distText.Size = UDim2.new(1, -30, 0, 16)
    distText.Position = UDim2.new(0, 20, 0, 48)
    distText.BackgroundTransparency = 1
    distText.Text = "dist: nil"
    distText.TextColor3 = COLORS.TextDim
    distText.TextSize = 11
    distText.Font = Enum.Font.GothamMedium
    distText.TextXAlignment = Enum.TextXAlignment.Left
    distText.Parent = card

    local statusText = Instance.new("TextLabel")
    statusText.Size = UDim2.new(0, 70, 0, 16)
    statusText.Position = UDim2.new(1, -95, 0, 8)
    statusText.BackgroundTransparency = 1
    statusText.Text = "IDLE"
    statusText.TextColor3 = COLORS.TextDim
    statusText.TextSize = 10
    statusText.Font = Enum.Font.GothamBold
    statusText.TextXAlignment = Enum.TextXAlignment.Right
    statusText.Parent = card

    local teleportBtn = Instance.new("TextButton")
    teleportBtn.Name = "TeleportBtn"
    teleportBtn.Size = UDim2.new(0, 65, 0, 18)
    teleportBtn.Position = UDim2.new(1, -75, 0, 50)
    teleportBtn.BackgroundColor3 = COLORS.Accent
    teleportBtn.BorderSizePixel = 0
    teleportBtn.Text = "TELEPORT"
    teleportBtn.TextColor3 = COLORS.Main
    teleportBtn.TextSize = 8
    teleportBtn.Font = Enum.Font.GothamBold
    teleportBtn.Parent = card
    teleportBtn.ZIndex = 2
    Instance.new("UICorner", teleportBtn).CornerRadius = UDim.new(0, 4)

    teleportBtn.MouseButton1Click:Connect(function()
        TeleportToBoss(State.SelectedBoss)
    end)

    task.spawn(function()
        while task.wait(0.5) do
            local boss, bossHum, bossHRP = GetTargetBoss()
            if boss and bossHum and bossHRP then
                bossName.Text = State.SelectedBoss:upper()
                bossName.TextColor3 = COLORS.Success
                healthText.Text = "hp: " .. math.floor(bossHum.Health) .. " / " .. math.floor(bossHum.MaxHealth)
                healthText.TextColor3 = COLORS.Text
                local distance = (HRP.Position - bossHRP.Position).Magnitude
                distText.Text = "dist: " .. math.floor(distance) .. " studs"
                distText.TextColor3 = COLORS.Text
                indicator.BackgroundColor3 = COLORS.Success
                statusText.TextColor3 = COLORS.Success
                statusText.Text = State.AutoFarm and "FARMING" or "FOUND"
                teleportBtn.Visible = true
            else
                -- check if boss model exists but is not rendered
                local bossModel = FindBossModel(State.SelectedBoss)
                if bossModel then
                    bossName.Text = State.SelectedBoss:upper()
                    bossName.TextColor3 = COLORS.Orange
                    healthText.Text = "hp: not rendered"
                    healthText.TextColor3 = COLORS.Orange
                    local pos = bossModel:GetPivot().Position
                    local distance = (HRP.Position - pos).Magnitude
                    distText.Text = "dist: " .. math.floor(distance) .. " studs"
                    distText.TextColor3 = COLORS.Text
                    indicator.BackgroundColor3 = COLORS.Orange
                    statusText.TextColor3 = COLORS.Orange
                    statusText.Text = "NOT RENDERED"
                    teleportBtn.Visible = true
                else
                    bossName.Text = State.SelectedBoss:upper()
                    bossName.TextColor3 = COLORS.TextDim
                    healthText.Text = "hp: nil"
                    healthText.TextColor3 = COLORS.Danger
                    distText.Text = "dist: nil"
                    distText.TextColor3 = COLORS.TextDim
                    indicator.BackgroundColor3 = COLORS.Danger
                    statusText.TextColor3 = COLORS.Danger
                    statusText.Text = "NOT FOUND"
                    teleportBtn.Visible = false
                end
            end
        end
    end)
    Y += 110
end

local function AddNPCStatus()
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, -20, 0, 100)
    card.Position = UDim2.new(0, 10, 0, Y)
    card.BackgroundColor3 = COLORS.Secondary
    card.BorderSizePixel = 0
    card.Parent = SF
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

    local indicator = Instance.new("Frame")
    indicator.Size = UDim2.new(0, 4, 0, 30)
    indicator.Position = UDim2.new(0, 10, 0.5, -15)
    indicator.BackgroundColor3 = COLORS.Danger
    indicator.BorderSizePixel = 0
    indicator.Parent = card
    Instance.new("UICorner", indicator)

    local npcNameLabel = Instance.new("TextLabel")
    npcNameLabel.Size = UDim2.new(1, -30, 0, 20)
    npcNameLabel.Position = UDim2.new(0, 20, 0, 8)
    npcNameLabel.BackgroundTransparency = 1
    npcNameLabel.Text = "Idle"
    npcNameLabel.TextColor3 = COLORS.TextDim
    npcNameLabel.TextSize = 13
    npcNameLabel.Font = Enum.Font.GothamBold
    npcNameLabel.TextXAlignment = Enum.TextXAlignment.Left
    npcNameLabel.Parent = card

    local healthText = Instance.new("TextLabel")
    healthText.Size = UDim2.new(1, -30, 0, 16)
    healthText.Position = UDim2.new(0, 20, 0, 30)
    healthText.BackgroundTransparency = 1
    healthText.Text = "hp: nil"
    healthText.TextColor3 = COLORS.TextDim
    healthText.TextSize = 11
    healthText.Font = Enum.Font.GothamMedium
    healthText.TextXAlignment = Enum.TextXAlignment.Left
    healthText.Parent = card

    local distText = Instance.new("TextLabel")
    distText.Size = UDim2.new(1, -30, 0, 16)
    distText.Position = UDim2.new(0, 20, 0, 48)
    distText.BackgroundTransparency = 1
    distText.Text = "dist: nil"
    distText.TextColor3 = COLORS.TextDim
    distText.TextSize = 11
    distText.Font = Enum.Font.GothamMedium
    distText.TextXAlignment = Enum.TextXAlignment.Left
    distText.Parent = card

    local statusText = Instance.new("TextLabel")
    statusText.Size = UDim2.new(0, 70, 0, 16)
    statusText.Position = UDim2.new(1, -95, 0, 8)
    statusText.BackgroundTransparency = 1
    statusText.Text = "IDLE"
    statusText.TextColor3 = COLORS.TextDim
    statusText.TextSize = 10
    statusText.Font = Enum.Font.GothamBold
    statusText.TextXAlignment = Enum.TextXAlignment.Right
    statusText.Parent = card

    local teleportBtn = Instance.new("TextButton")
    teleportBtn.Name = "NPCTeleportBtn"
    teleportBtn.Size = UDim2.new(0, 65, 0, 18)
    teleportBtn.Position = UDim2.new(1, -75, 0, 50)
    teleportBtn.BackgroundColor3 = COLORS.Accent
    teleportBtn.BorderSizePixel = 0
    teleportBtn.Text = "TELEPORT"
    teleportBtn.TextColor3 = COLORS.Main
    teleportBtn.TextSize = 8
    teleportBtn.Font = Enum.Font.GothamBold
    teleportBtn.Parent = card
    teleportBtn.ZIndex = 2
    Instance.new("UICorner", teleportBtn).CornerRadius = UDim.new(0, 4)

    teleportBtn.MouseButton1Click:Connect(function()
        TeleportToNPC(State.SelectedNPC)
    end)

    task.spawn(function()
        while task.wait(0.5) do
            local npc, npcHum, npcHRP = GetTargetNPC()
            if npc and npcHum and npcHRP then
                npcNameLabel.Text = State.SelectedNPC:upper()
                npcNameLabel.TextColor3 = COLORS.Success
                healthText.Text = "hp: " .. math.floor(npcHum.Health) .. " / " .. math.floor(npcHum.MaxHealth)
                healthText.TextColor3 = COLORS.Text
                local distance = (HRP.Position - npcHRP.Position).Magnitude
                distText.Text = "dist: " .. math.floor(distance) .. " studs"
                distText.TextColor3 = COLORS.Text
                indicator.BackgroundColor3 = COLORS.Success
                statusText.TextColor3 = COLORS.Success
                statusText.Text = State.AutoFarmNPC and "FARMING" or "FOUND"
                teleportBtn.Visible = true
            else
                local npcModel = FindNPCModel(State.SelectedNPC)
                if npcModel then
                    npcNameLabel.Text = State.SelectedNPC:upper()
                    npcNameLabel.TextColor3 = COLORS.Orange
                    healthText.Text = "hp: not rendered"
                    healthText.TextColor3 = COLORS.Orange
                    local pos = npcModel:GetPivot().Position
                    local distance = (HRP.Position - pos).Magnitude
                    distText.Text = "dist: " .. math.floor(distance) .. " studs"
                    distText.TextColor3 = COLORS.Text
                    indicator.BackgroundColor3 = COLORS.Orange
                    statusText.TextColor3 = COLORS.Orange
                    statusText.Text = "NOT RENDERED"
                    teleportBtn.Visible = true
                else
                    npcNameLabel.Text = State.SelectedNPC:upper()
                    npcNameLabel.TextColor3 = COLORS.TextDim
                    healthText.Text = "hp: nil"
                    healthText.TextColor3 = COLORS.Danger
                    distText.Text = "dist: nil"
                    distText.TextColor3 = COLORS.TextDim
                    indicator.BackgroundColor3 = COLORS.Danger
                    statusText.TextColor3 = COLORS.Danger
                    statusText.Text = "NOT FOUND"
                    teleportBtn.Visible = false
                end
            end
        end
    end)
    Y += 110
end

local function AddSection(text)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -20, 0, 25)
    l.Position = UDim2.new(0, 15, 0, Y)
    l.BackgroundTransparency = 1
    l.Text = text:upper()
    l.TextColor3 = COLORS.Accent
    l.TextSize = 10
    l.Font = Enum.Font.GothamBold
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = SF
    Y += 25
end

local function AddToggle(name, desc, stateKey, onE, onD)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 50)
    btn.Position = UDim2.new(0, 10, 0, Y)
    btn.BackgroundColor3 = COLORS.Secondary
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.Parent = SF
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -60, 0, 20)
    title.Position = UDim2.new(0, 12, 0, 8)
    title.BackgroundTransparency = 1
    title.Text = name
    title.TextColor3 = COLORS.Text
    title.TextSize = 12
    title.Font = Enum.Font.GothamMedium
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = btn

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.new(1, -60, 0, 15)
    sub.Position = UDim2.new(0, 12, 0, 26)
    sub.BackgroundTransparency = 1
    sub.Text = desc
    sub.TextColor3 = COLORS.TextDim
    sub.TextSize = 10
    sub.Font = Enum.Font.Gotham
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Parent = btn

    local switchBase = Instance.new("Frame")
    switchBase.Size = UDim2.new(0, 34, 0, 18)
    switchBase.Position = UDim2.new(1, -44, 0.5, -9)
    switchBase.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
    switchBase.BorderSizePixel = 0
    switchBase.Parent = btn
    Instance.new("UICorner", switchBase).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size = UDim2.new(0, 12, 0, 12)
    dot.Position = UDim2.new(0, 3, 0.5, -6)
    dot.BackgroundColor3 = Color3.fromRGB(100, 100, 105)
    dot.BorderSizePixel = 0
    dot.Parent = switchBase
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local function update()
        local enabled = State[stateKey]
        dot:TweenPosition(enabled and UDim2.new(1, -15, 0.5, -6) or UDim2.new(0, 3, 0.5, -6), "Out", "Quart", 0.2, true)
        dot.BackgroundColor3 = enabled and COLORS.Accent or Color3.fromRGB(100, 100, 105)
        switchBase.BackgroundColor3 = enabled and COLORS.DarkToggle or COLORS.ToggleOff
        btn.BackgroundColor3 = enabled and COLORS.DarkButton or COLORS.Secondary
    end

    btn.MouseButton1Click:Connect(function()
        State[stateKey] = not State[stateKey]
        if State[stateKey] then pcall(onE) else pcall(onD) end
        update()
    end)
    update()
    Y += 56
end

local function AddButton(name, desc, fn)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 45)
    btn.Position = UDim2.new(0, 10, 0, Y)
    btn.BackgroundColor3 = COLORS.Secondary
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.Parent = SF
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -20, 0, 45)
    title.Position = UDim2.new(0, 12, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = name .. " <font color='#808080'>»</font> " .. desc
    title.RichText = true
    title.TextColor3 = COLORS.Text
    title.TextSize = 11
    title.Font = Enum.Font.GothamMedium
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = btn

    btn.MouseButton1Click:Connect(function()
        btn.BackgroundColor3 = COLORS.DropdownSelected
        task.wait(0.1)
        btn.BackgroundColor3 = COLORS.Secondary
        local res = fn()
        if res then title.Text = name .. " <font color='#808080'>»</font> " .. tostring(res) end
    end)
    Y += 51
end

local function AddInput(name, desc, stateKey, minVal, maxVal, step)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, -20, 0, 50)
    container.Position = UDim2.new(0, 10, 0, Y)
    container.BackgroundColor3 = COLORS.Secondary
    container.BorderSizePixel = 0
    container.Parent = SF
    Instance.new("UICorner", container).CornerRadius = UDim.new(0, 8)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -100, 0, 20)
    title.Position = UDim2.new(0, 12, 0, 8)
    title.BackgroundTransparency = 1
    title.Text = name
    title.TextColor3 = COLORS.Text
    title.TextSize = 12
    title.Font = Enum.Font.GothamMedium
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = container

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.new(1, -100, 0, 15)
    sub.Position = UDim2.new(0, 12, 0, 26)
    sub.BackgroundTransparency = 1
    sub.Text = desc
    sub.TextColor3 = COLORS.TextDim
    sub.TextSize = 10
    sub.Font = Enum.Font.Gotham
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Parent = container

    local inputBg = Instance.new("Frame")
    inputBg.Size = UDim2.new(0, 80, 0, 28)
    inputBg.Position = UDim2.new(1, -90, 0.5, -14)
    inputBg.BackgroundColor3 = COLORS.ToggleOff2
    inputBg.BorderSizePixel = 0
    inputBg.Parent = container
    Instance.new("UICorner", inputBg).CornerRadius = UDim.new(0, 6)

    local inputField = Instance.new("TextBox")
    inputField.Size = UDim2.new(1, 0, 1, 0)
    inputField.Position = UDim2.new(0, 0, 0, 0)
    inputField.BackgroundTransparency = 1
    inputField.Text = tostring(State[stateKey])
    inputField.TextColor3 = COLORS.Text
    inputField.TextSize = 12
    inputField.Font = Enum.Font.GothamMedium
    inputField.ClearTextOnFocus = false
    inputField.Parent = inputBg

    local function update()
        inputField.Text = tostring(State[stateKey])
    end

    inputField.FocusLost:Connect(function(enterPressed)
        if enterPressed then
            local value = tonumber(inputField.Text)
            if value then
                value = math.clamp(value, minVal or 0, maxVal or math.huge)
                State[stateKey] = value
                update()
            end
        end
    end)

    Y += 56
end

-- // boss dropdown
local AddBossDropdown
local dropButton, dropdownMenu, isOpen, dropdownScrollFrame
local function buildDropdownOptions()
    if not dropdownScrollFrame then return end
    
    for _, child in ipairs(dropdownScrollFrame:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    local yOffset = 0
    for _, bossName in ipairs(BOSS_NAMES) do
        local option = Instance.new("TextButton")
        option.Size = UDim2.new(1, 0, 0, 28)
        option.Position = UDim2.new(0, 0, 0, yOffset)
        option.BackgroundColor3 = bossName == State.SelectedBoss and COLORS.DropdownSelected or Color3.fromRGB(25, 25, 30)
        option.BorderSizePixel = 0
        option.Text = bossName
        option.TextColor3 = COLORS.Text
        option.TextSize = 11
        option.Font = Enum.Font.GothamMedium
        option.Parent = dropdownScrollFrame
        option.ZIndex = 101

        option.MouseButton1Click:Connect(function()
            SelectBoss(bossName)
            dropButton.Text = bossName
            option.BackgroundColor3 = COLORS.DropdownSelected
            for _, opt in ipairs(dropdownScrollFrame:GetChildren()) do
                if opt ~= option and opt:IsA("TextButton") then
                    opt.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
                end
            end
            isOpen = false
        end)

        option.MouseEnter:Connect(function()
            if option.BackgroundColor3 ~= COLORS.DropdownSelected then
                option.BackgroundColor3 = COLORS.DropdownHover
            end
        end)

        option.MouseLeave:Connect(function()
            if option.Text ~= State.SelectedBoss then
                option.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
            end
        end)

        yOffset += 28
    end

    -- // update canvas size for scrolling
    dropdownScrollFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(yOffset, 28))
    
    -- // update info text to match current selection
    if dropButton then
        dropButton.Text = State.SelectedBoss
    end
end

AddBossDropdown = function()
    local dropdownContainer = Instance.new("Frame")
    dropdownContainer.Size = UDim2.new(1, -20, 0, 40)
    dropdownContainer.Position = UDim2.new(0, 10, 0, Y)
    dropdownContainer.BackgroundColor3 = COLORS.Secondary
    dropdownContainer.BorderSizePixel = 0
    dropdownContainer.Parent = SF
    dropdownContainer.ZIndex = 1
    Instance.new("UICorner", dropdownContainer).CornerRadius = UDim.new(0, 8)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0, 100, 0, 40)
    label.Position = UDim2.new(0, 12, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = "TARGET BOSS"
    label.TextColor3 = COLORS.Accent
    label.TextSize = 11
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = dropdownContainer

    dropButton = Instance.new("TextButton")
    dropButton.Size = UDim2.new(0, 100, 0, 40)
    dropButton.Position = UDim2.new(1, -115, 0, 0)
    dropButton.BackgroundColor3 = COLORS.ToggleOff2
    dropButton.BorderSizePixel = 0
    dropButton.Text = State.SelectedBoss
    dropButton.TextColor3 = COLORS.Text
    dropButton.TextSize = 12
    dropButton.Font = Enum.Font.GothamMedium
    dropButton.Parent = dropdownContainer
    dropButton.ZIndex = 2
    Instance.new("UICorner", dropButton).CornerRadius = UDim.new(0, 6)

    dropdownMenu = Instance.new("Frame")
    dropdownMenu.Name = "DropdownMenu"
    dropdownMenu.Size = UDim2.new(0, 100, 0, 0)
    dropdownMenu.Position = UDim2.new(1, -115, 0, 40)
    dropdownMenu.BackgroundColor3 = COLORS.DropdownBg
    dropdownMenu.BorderSizePixel = 0
    dropdownMenu.Parent = dropdownContainer
    dropdownMenu.ClipsDescendants = true
    dropdownMenu.ZIndex = 100
    Instance.new("UICorner", dropdownMenu).CornerRadius = UDim.new(0, 6)

    dropdownScrollFrame = Instance.new("ScrollingFrame")
    dropdownScrollFrame.Size = UDim2.new(1, 0, 1, 0)
    dropdownScrollFrame.Position = UDim2.new(0, 0, 0, 0)
    dropdownScrollFrame.BackgroundTransparency = 1
    dropdownScrollFrame.BorderSizePixel = 0
    dropdownScrollFrame.ScrollBarThickness = 4
    dropdownScrollFrame.ScrollBarImageColor3 = COLORS.Accent
    dropdownScrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    dropdownScrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    dropdownScrollFrame.Parent = dropdownMenu
    dropdownScrollFrame.ZIndex = 101

    isOpen = false

    local function closeDrop()
        isOpen = false
        dropdownMenu:TweenSize(UDim2.new(0, 100, 0, 0), "Out", "Quad", 0.15, true)
    end

    local function openDrop()
        isOpen = true
        local menuHeight = math.min(#BOSS_NAMES * 28, 200)
        dropdownMenu:TweenSize(UDim2.new(0, 100, 0, menuHeight), "Out", "Quad", 0.15, true)
    end

    dropButton.MouseButton1Click:Connect(function()
        buildDropdownOptions()
        if isOpen then closeDrop() else openDrop() end
    end)

    buildDropdownOptions()
    Y += 50
end

-- // npc dropdown
local AddNPCDropdown
local npcDropButton, npcDropdownMenu, npcIsOpen, npcDropdownScrollFrame
local function buildNPCDropdownOptions()
    if not npcDropdownScrollFrame then return end

    for _, child in ipairs(npcDropdownScrollFrame:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    local yOffset = 0
    for _, npcName in ipairs(NPC_NAMES) do
        local option = Instance.new("TextButton")
        option.Size = UDim2.new(1, 0, 0, 28)
        option.Position = UDim2.new(0, 0, 0, yOffset)
        option.BackgroundColor3 = npcName == State.SelectedNPC and COLORS.DropdownSelected or Color3.fromRGB(25, 25, 30)
        option.BorderSizePixel = 0
        option.Text = npcName
        option.TextColor3 = COLORS.Text
        option.TextSize = 11
        option.Font = Enum.Font.GothamMedium
        option.Parent = npcDropdownScrollFrame
        option.ZIndex = 101

        option.MouseButton1Click:Connect(function()
            SelectNPC(npcName)
            npcDropButton.Text = npcName
            option.BackgroundColor3 = COLORS.DropdownSelected
            for _, opt in ipairs(npcDropdownScrollFrame:GetChildren()) do
                if opt ~= option and opt:IsA("TextButton") then
                    opt.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
                end
            end
            npcIsOpen = false
        end)

        option.MouseEnter:Connect(function()
            if option.BackgroundColor3 ~= COLORS.DropdownSelected then
                option.BackgroundColor3 = COLORS.DropdownHover
            end
        end)

        option.MouseLeave:Connect(function()
            if option.Text ~= State.SelectedNPC then
                option.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
            end
        end)

        yOffset += 28
    end

    npcDropdownScrollFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(yOffset, 28))
    
    if npcDropButton then
        npcDropButton.Text = State.SelectedNPC
    end
end

AddNPCDropdown = function()
    local dropdownContainer = Instance.new("Frame")
    dropdownContainer.Size = UDim2.new(1, -20, 0, 40)
    dropdownContainer.Position = UDim2.new(0, 10, 0, Y)
    dropdownContainer.BackgroundColor3 = COLORS.Secondary
    dropdownContainer.BorderSizePixel = 0
    dropdownContainer.Parent = SF
    dropdownContainer.ZIndex = 1
    Instance.new("UICorner", dropdownContainer).CornerRadius = UDim.new(0, 8)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0, 100, 0, 40)
    label.Position = UDim2.new(0, 12, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = "TARGET NPC"
    label.TextColor3 = COLORS.Accent
    label.TextSize = 11
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = dropdownContainer

    npcDropButton = Instance.new("TextButton")
    npcDropButton.Size = UDim2.new(0, 100, 0, 40)
    npcDropButton.Position = UDim2.new(1, -115, 0, 0)
    npcDropButton.BackgroundColor3 = COLORS.ToggleOff2
    npcDropButton.BorderSizePixel = 0
    npcDropButton.Text = State.SelectedNPC
    npcDropButton.TextColor3 = COLORS.Text
    npcDropButton.TextSize = 12
    npcDropButton.Font = Enum.Font.GothamMedium
    npcDropButton.Parent = dropdownContainer
    npcDropButton.ZIndex = 2
    Instance.new("UICorner", npcDropButton).CornerRadius = UDim.new(0, 6)

    npcDropdownMenu = Instance.new("Frame")
    npcDropdownMenu.Name = "NPCDropdownMenu"
    npcDropdownMenu.Size = UDim2.new(0, 100, 0, 0)
    npcDropdownMenu.Position = UDim2.new(1, -115, 0, 40)
    npcDropdownMenu.BackgroundColor3 = COLORS.DropdownBg
    npcDropdownMenu.BorderSizePixel = 0
    npcDropdownMenu.Parent = dropdownContainer
    npcDropdownMenu.ClipsDescendants = true
    npcDropdownMenu.ZIndex = 100
    Instance.new("UICorner", npcDropdownMenu).CornerRadius = UDim.new(0, 6)

    npcDropdownScrollFrame = Instance.new("ScrollingFrame")
    npcDropdownScrollFrame.Size = UDim2.new(1, 0, 1, 0)
    npcDropdownScrollFrame.Position = UDim2.new(0, 0, 0, 0)
    npcDropdownScrollFrame.BackgroundTransparency = 1
    npcDropdownScrollFrame.BorderSizePixel = 0
    npcDropdownScrollFrame.ScrollBarThickness = 4
    npcDropdownScrollFrame.ScrollBarImageColor3 = COLORS.Accent
    npcDropdownScrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    npcDropdownScrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    npcDropdownScrollFrame.Parent = npcDropdownMenu
    npcDropdownScrollFrame.ZIndex = 101

    npcIsOpen = false

    local function closeDrop()
        npcIsOpen = false
        npcDropdownMenu:TweenSize(UDim2.new(0, 100, 0, 0), "Out", "Quad", 0.15, true)
    end

    local function openDrop()
        npcIsOpen = true
        local menuHeight = math.min(#NPC_NAMES * 28, 200)
        npcDropdownMenu:TweenSize(UDim2.new(0, 100, 0, menuHeight), "Out", "Quad", 0.15, true)
    end

    npcDropButton.MouseButton1Click:Connect(function()
        buildNPCDropdownOptions()
        if npcIsOpen then closeDrop() else openDrop() end
    end)

    buildNPCDropdownOptions()
    Y += 50
end

-- ================================================
-- SETUP & MAIN LOOP
-- ================================================

AddStatus()
AddBossDropdown()
AddNPCStatus()
AddNPCDropdown()

AddSection("farming")
AddToggle("Auto farm boss", "teleport and spam skills on bosses", "AutoFarm", StartFarm, StopFarm)
AddToggle("Auto farm npc", "teleport and spam skills on npcss", "AutoFarmNPC", StartFarmNPC, StopFarmNPC)
AddToggle("Fast claim", "instantly fires ProximityPrompt", "FastCollect", function() toggleFastCollect(true) end, function() toggleFastCollect(false) end)

AddSection("combat")
AddToggle("Auto awakening", "automatically activate awakening", "AutoLB", function() end, function() end)
AddInput("Health threshold", "activate when hp ≤ %", "AutoLBHealthThreshold", 0, 100, 5)
AddInput("Activate delay", "wait time after threshold met (s)", "AutoLBActivateDelay", 0, 30, 0.1)
AddInput("Cooldown", "cooldown after activation (s)", "AutoLBCooldown", 0, 60, 0.5)

AddSection("tycoon")
AddToggle("Auto collect", "automatically collects money", "AutoCollect", function() end, function() end)
AddToggle("Auto purchase", "automatically buy buttons (focuses droppers)", "AutoPurchase", function() end, function() end)
AddToggle("Auto rebirth", "automatically rebirth when tycoon is done", "AutoRebirth", function() end, function() end)

AddSection("movement")
AddToggle("Flight", "self explanatory", "Flying", StartFly, StopFly)
AddToggle("Noclip", "disables character collision", "Noclip", function() end, function() end)
AddToggle("Infinite jump", "removes jump cooldown", "InfJump", function() end, function() end)
AddToggle("Speed hack", "constant 200 walkspeed", "SpeedHack", function() Humanoid.WalkSpeed = State.WalkSpeed end, function() Humanoid.WalkSpeed = State.OriginalWalkSpeed end)

SF.CanvasSize = UDim2.new(0, 0, 0, Y + 10)

setupEventHandlers()

-- // boss respawn detection
table.insert(connections, task.spawn(function()
    while true do
        task.wait(1)
        CheckBossRespawn()
    end
end))

-- // process notifcation queue
table.insert(connections, task.spawn(function()
    while true do
        task.wait(0.1)
        ProcessNotificationQueue()
    end
end))

RunService.Heartbeat:Connect(function(dt)
    if not State.ActiveTycoon then
        initializeTycoon()
        if State.ActiveTycoon then
            tycoonLabel.Text = "tycoon: " .. (State.ActiveTycoon.Name:gsub("Tycoon", ""))
        end
    end

    State.Timer = State.Timer + dt
    if State.Timer >= State.CollectDelay then
        if updatePlayerCache() then
            yenLabel.Text = "yen: " .. formatNumber(State.YenStat.Value)
            cursedLabel.Text = "cursed energy: " .. formatNumber(State.CursedStat.Value)
        end
        handleAutoCollect()
        handleAutoPurchase(targetLabel)
        State.Timer = 0
    end

end)
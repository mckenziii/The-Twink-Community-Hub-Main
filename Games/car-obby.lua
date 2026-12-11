-- Car Obby Utility Script
-- Authorized testing tool for bug/exploit finding

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- GUI SETUP
-- ============================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarObbyUtil"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local MainFrame = Instance.new("Frame")
MainFrame.Name = "Main"
MainFrame.Size = UDim2.new(0, 280, 0, 520)
MainFrame.Position = UDim2.new(0.5, -140, 0.5, -180)
MainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 8)
UICorner.Parent = MainFrame

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 36)
TitleBar.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame

local TitleCorner = Instance.new("UICorner")
TitleCorner.CornerRadius = UDim.new(0, 8)
TitleCorner.Parent = TitleBar

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -40, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Car Obby Utility"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 16
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBar

local ToggleHint = Instance.new("TextLabel")
ToggleHint.Size = UDim2.new(1, 0, 0, 18)
ToggleHint.Position = UDim2.new(0, 0, 1, -20)
ToggleHint.BackgroundTransparency = 1
ToggleHint.Text = "Press Right Alt to toggle GUI"
ToggleHint.TextColor3 = Color3.fromRGB(120, 120, 140)
ToggleHint.TextSize = 11
ToggleHint.Font = Enum.Font.Gotham
ToggleHint.Parent = MainFrame

-- Status label for checkpoint info
local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -20, 0, 16)
StatusLabel.Position = UDim2.new(0, 10, 1, -38)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = ""
StatusLabel.TextColor3 = Color3.fromRGB(150, 150, 170)
StatusLabel.TextSize = 11
StatusLabel.Font = Enum.Font.Gotham
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = MainFrame

local buttonY = 44
local function makeButton(name, parent)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(1, -20, 0, 32)
    btn.Position = UDim2.new(0, 10, 0, buttonY)
    btn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(200, 200, 210)
    btn.TextSize = 14
    btn.Font = Enum.Font.GothamSemibold
    btn.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn

    buttonY = buttonY + 38
    return btn
end

local SpeedBtn = makeButton("Speed: OFF [16]", MainFrame)
local SpeedUpBtn = makeButton("Speed + / -  (Q / E)", MainFrame)
local ESPBtn = makeButton("Player ESP: OFF", MainFrame)
local TPLobbyBtn = makeButton("TP to Lobby", MainFrame)
local NoclipBtn = makeButton("Noclip: OFF", MainFrame)
local ExpandCPBtn = makeButton("Expand Checkpoints", MainFrame)
local AutoDriveBtn = makeButton("Auto Drive: OFF", MainFrame)
local NoclipDriveBtn = makeButton("Noclip Drive: OFF", MainFrame)
local AutoPumpkinBtn = makeButton("Auto Pumpkins: OFF", MainFrame)
local AutoLobbyBtn = makeButton("Auto Lobby: OFF", MainFrame)
local UnloadBtn = makeButton("Unload Script", MainFrame)

-- ============================================================
-- SPEED HACK
-- ============================================================
local speedEnabled = false
local speedValue = 32
local speedStep = 8

local function updateSpeedBtn()
    SpeedBtn.Text = (speedEnabled and "Speed: ON [" or "Speed: OFF [") .. speedValue .. "]"
    SpeedBtn.BackgroundColor3 = speedEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
end

local function applySpeed()
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed = speedEnabled and speedValue or 16
    end

    -- The ScooterScript reads SpeedMultiplier ONCE at init and stores speed as upvalues
    -- u2/u3 = base speed (110 * SpeedMultiplier), u4 = u3 * 1.5 (speed coil)
    -- Every frame it picks u2 = u3 or u4 based on speedCoilOn
    -- Changing SpeedMultiplier.Value after init does NOTHING
    -- Instead we modify the upvalues directly via the RenderStep binding

    local targetSpeed = speedEnabled and speedValue * (110 / 16) or 110

    -- Method 1: Find the ScooterScript's RenderStep function and modify its upvalues
    pcall(function()
        local physBody = nil
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            physBody = ignore:FindFirstChild(LocalPlayer.Name)
        end
        if not physBody then return end

        local bindName = physBody.Name .. "Scooter"
        -- Try to get the bound function via getconnections or debug upvalues
        if getgc then
            for _, obj in ipairs(getgc(true)) do
                if type(obj) == "function" then
                    local ok, info = pcall(function()
                        if debug.getinfo and debug.getinfo(obj).name == bindName then
                            return true
                        end
                        return false
                    end)
                end
            end
        end
    end)

    -- Method 2: Set speedCoilOn to true for a free 1.5x multiplier
    pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        local cv = rs:FindFirstChild("ClientVariables")
        if cv then
            local speedCoil = cv:FindFirstChild("speedCoilOn")
            if speedCoil then
                speedCoil.Value = speedEnabled
            end
        end
    end)

    -- Method 3: Modify SpeedMultiplier anyway (helps if car respawns)
    local ignore = Workspace:FindFirstChild("Ignore")
    if ignore then
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            local speedMult = scooter:FindFirstChild("SpeedMultiplier")
            if speedMult and speedMult:IsA("ValueBase") then
                speedMult.Value = speedEnabled and (speedValue / 16) or 1
            end
        end
    end
end

SpeedBtn.MouseButton1Click:Connect(function()
    speedEnabled = not speedEnabled
    updateSpeedBtn()
    applySpeed()
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Q then
        speedValue = math.max(16, speedValue - speedStep)
        updateSpeedBtn()
        if speedEnabled then applySpeed() end
    elseif input.KeyCode == Enum.KeyCode.E then
        speedValue = math.min(500, speedValue + speedStep)
        updateSpeedBtn()
        if speedEnabled then applySpeed() end
    end
end)

-- Re-apply on respawn
LocalPlayer.CharacterAdded:Connect(function(char)
    char:WaitForChild("Humanoid")
    task.wait(0.5)
    if speedEnabled then applySpeed() end
end)

-- ============================================================
-- NOCLIP
-- ============================================================
local noclipEnabled = false
local noclipSavedY = nil
local noclipBodyForce = nil

local function updateNoclipBtn()
    NoclipBtn.Text = noclipEnabled and "Noclip: ON" or "Noclip: OFF"
    NoclipBtn.BackgroundColor3 = noclipEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
end

NoclipBtn.MouseButton1Click:Connect(function()
    noclipEnabled = not noclipEnabled
    local ignore = Workspace:FindFirstChild("Ignore")
    if noclipEnabled then
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                noclipSavedY = physBody.Position.Y
                -- Add anti-gravity BodyForce to counteract gravity
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
                local bf = Instance.new("BodyForce")
                bf.Name = "NoclipAntiGrav"
                bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                bf.Parent = physBody
                noclipBodyForce = bf
            end
        end
    else
        -- Restore
        if noclipBodyForce then
            noclipBodyForce:Destroy()
            noclipBodyForce = nil
        end
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                physBody.CanCollide = true
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
            end
            local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
            if scooter then
                for _, part in ipairs(scooter:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = true end
                end
            end
        end
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
        noclipSavedY = nil
    end
    updateNoclipBtn()
end)

RunService.Stepped:Connect(function()
    if noclipEnabled then
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                physBody.CanCollide = false
                if noclipSavedY then
                    if autoDriving then
                        -- During auto drive, just track Y so we don't fight driving
                        noclipSavedY = physBody.Position.Y
                    else
                        -- Correct Y drift — snap back if falling below saved height
                        local vel = physBody.Velocity
                        if vel.Y < -5 then
                            physBody.Velocity = Vector3.new(vel.X, 0, vel.Z)
                        end
                        local pos = physBody.Position
                        if pos.Y < noclipSavedY - 3 then
                            physBody.CFrame = CFrame.new(pos.X, noclipSavedY, pos.Z) * (physBody.CFrame - physBody.CFrame.Position)
                        end
                    end
                end
            end
            local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
            if scooter then
                for _, part in ipairs(scooter:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = false end
                end
            end
        end
    end
end)

-- (Proximity touch detector removed — rely on natural Touched events from expanded colliders)

-- ============================================================
-- PLAYER ESP
-- ============================================================
local espEnabled = false
local espObjects = {}

local function clearESP()
    for _, obj in pairs(espObjects) do
        if obj then obj:Destroy() end
    end
    espObjects = {}
end

local function createESP(player)
    if player == LocalPlayer then return end
    local char = player.Character
    if not char then return end
    local head = char:FindFirstChild("Head")
    if not head then return end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ESP_" .. player.Name
    billboard.Adornee = head
    billboard.Size = UDim2.new(0, 150, 0, 40)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = head

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = player.DisplayName .. " (@" .. player.Name .. ")"
    nameLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
    nameLabel.TextSize = 13
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextStrokeTransparency = 0.5
    nameLabel.Parent = billboard

    local distLabel = Instance.new("TextLabel")
    distLabel.Name = "Dist"
    distLabel.Size = UDim2.new(1, 0, 0.5, 0)
    distLabel.Position = UDim2.new(0, 0, 0.5, 0)
    distLabel.BackgroundTransparency = 1
    distLabel.Text = "0m"
    distLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
    distLabel.TextSize = 12
    distLabel.Font = Enum.Font.Gotham
    distLabel.TextStrokeTransparency = 0.5
    distLabel.Parent = billboard

    local highlight = Instance.new("Highlight")
    highlight.FillColor = Color3.fromRGB(255, 50, 50)
    highlight.FillTransparency = 0.7
    highlight.OutlineColor = Color3.fromRGB(255, 100, 100)
    highlight.OutlineTransparency = 0
    highlight.Parent = char

    table.insert(espObjects, billboard)
    table.insert(espObjects, highlight)
end

local function refreshESP()
    clearESP()
    if not espEnabled then return end
    for _, player in ipairs(Players:GetPlayers()) do
        createESP(player)
    end
end

ESPBtn.MouseButton1Click:Connect(function()
    espEnabled = not espEnabled
    ESPBtn.Text = espEnabled and "Player ESP: ON" or "Player ESP: OFF"
    ESPBtn.BackgroundColor3 = espEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
    refreshESP()
end)

Players.PlayerAdded:Connect(function(player)
    player.CharacterAdded:Connect(function()
        task.wait(1)
        if espEnabled then refreshESP() end
    end)
end)

RunService.Heartbeat:Connect(function()
    if not espEnabled then return end
    local myChar = LocalPlayer.Character
    if not myChar then return end
    local myRoot = myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end

    for _, obj in pairs(espObjects) do
        if obj and obj:IsA("BillboardGui") and obj.Adornee then
            local dist = (myRoot.Position - obj.Adornee.Position).Magnitude
            local distLabel = obj:FindFirstChild("Dist")
            if distLabel then
                distLabel.Text = math.floor(dist) .. "m"
            end
        end
    end
end)

-- ============================================================
-- CHECKPOINT SYSTEM (Workspace.Checkpoints.ChunkN.Checkpoint)
-- ============================================================
local function getCheckpoints()
    local checkpoints = {}

    local currentMap = Workspace:FindFirstChild("CurrentMap")
    if not currentMap then return checkpoints end

    -- Use GetChildren() order — game adds chunks in track order
    local order = 1
    local finishPart = nil

    for _, child in ipairs(currentMap:GetChildren()) do
        if child.Name:match("^Chunk%d+$") and (child:IsA("Folder") or child:IsA("Model")) then
            local build = child:FindFirstChild("Build")
            if build then
                local checkpoint = build:FindFirstChild("Checkpoint")
                if checkpoint then
                    local collider = checkpoint:FindFirstChild("Collider")
                    if collider and collider:IsA("BasePart") then
                        table.insert(checkpoints, {part = collider, index = order, name = child.Name})
                        order = order + 1
                    else
                        local marker = checkpoint:FindFirstChild("CheckpointMarker")
                        if marker and marker:IsA("BasePart") then
                            table.insert(checkpoints, {part = marker, index = order, name = child.Name})
                            order = order + 1
                        end
                    end
                end
                -- Track EndPoint for finish (check multiple names)
                for _, epName in ipairs({"EndPoint", "LastEndPoint", "FirstEndPoint", "FinishLine"}) do
                    local ep = build:FindFirstChild(epName)
                    if ep and ep:IsA("BasePart") then
                        finishPart = ep
                    end
                end
            end
        end
    end

    -- Add the finish line last
    if finishPart then
        table.insert(checkpoints, {part = finishPart, index = order, name = "Finish"})
        order = order + 1
    end

    -- Also add the EndTile portal trigger if it exists
    local endTile = Workspace:FindFirstChild("EndTile") or (currentMap and currentMap:FindFirstChild("EndTile"))
    if endTile then
        for _, desc in ipairs(endTile:GetDescendants()) do
            if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
                table.insert(checkpoints, {part = desc, index = order, name = "Finish"})
                break
            end
        end
    end

    -- Already in track order from GetChildren(), no sorting needed
    return checkpoints
end

local function getPhysicsBody()
    -- The actual physics part is Ignore[PlayerName] - NOT the scooter model
    -- The scooter visual (Ignore[PlayerName.."Scooter"]) just follows this part
    local ignore = Workspace:FindFirstChild("Ignore")
    if not ignore then return nil end
    return ignore:FindFirstChild(LocalPlayer.Name)
end

local function teleportTo(position, targetPart)
    local physBody = getPhysicsBody()
    local char = LocalPlayer.Character
    if not char then return end
    local targetPos = position + Vector3.new(0, 5, 0)

    if physBody and physBody:IsA("BasePart") then
        physBody.CFrame = CFrame.new(targetPos)
        physBody.Velocity = Vector3.new(0, 0, 0)

        if targetPart and targetPart:IsA("BasePart") then
            pcall(function()
                firetouchinterest(physBody, targetPart, 0)
                task.wait()
                firetouchinterest(physBody, targetPart, 1)
            end)
        end
    else
        local root = char:FindFirstChild("HumanoidRootPart")
        if root then
            root.CFrame = CFrame.new(targetPos)
        end
    end
end

-- Simulate driving toward a target by setting velocity toward it
local function driveToward(position, targetPart)
    local physBody = getPhysicsBody()
    if not physBody or not physBody:IsA("BasePart") then return false end

    local targetPos = position + Vector3.new(0, 2, 0)
    local startPos = physBody.Position
    local direction = (targetPos - startPos)
    local distance = direction.Magnitude

    if distance < 5 then
        -- Already close enough, just touch it
        if targetPart and targetPart:IsA("BasePart") then
            pcall(function()
                firetouchinterest(physBody, targetPart, 0)
                task.wait()
                firetouchinterest(physBody, targetPart, 1)
            end)
        end
        return true
    end

    local driveSpeed = 200 -- studs per second
    local stepTime = 1 / 30 -- ~30fps steps
    local maxTime = distance / driveSpeed + 2 -- timeout

    local elapsed = 0
    while elapsed < maxTime do
        local currentPos = physBody.Position
        local remaining = targetPos - currentPos
        local dist = remaining.Magnitude

        if dist < 10 then
            -- Close enough, snap and touch
            physBody.CFrame = CFrame.new(targetPos)
            physBody.Velocity = Vector3.new(0, 0, 0)
            if targetPart and targetPart:IsA("BasePart") then
                pcall(function()
                    firetouchinterest(physBody, targetPart, 0)
                    task.wait()
                    firetouchinterest(physBody, targetPart, 1)
                end)
            end
            return true
        end

        local moveDir = remaining.Unit
        local step = moveDir * driveSpeed * stepTime
        physBody.CFrame = physBody.CFrame + step
        physBody.Velocity = Vector3.new(0, 0, 0)

        elapsed = elapsed + stepTime
        task.wait(stepTime)
    end

    return false
end

-- Show checkpoint count on load
task.spawn(function()
    task.wait(2)
    local cps = getCheckpoints()
    StatusLabel.Text = "Found " .. #cps .. " chunks (Chunk" .. (cps[1] and cps[1].index or "?") .. " - Chunk" .. (cps[#cps] and cps[#cps].index or "?") .. ")"
end)

-- ============================================================
-- TP TO LOBBY
-- ============================================================
TPLobbyBtn.MouseButton1Click:Connect(function()
    local lobby = Workspace:FindFirstChild("Lobby")
    if not lobby then
        TPLobbyBtn.Text = "Lobby not found!"
        task.wait(1.5)
        TPLobbyBtn.Text = "TP to Lobby"
        return
    end

    -- Find a part in the lobby to TP to
    local target = nil
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            target = obj
            break
        end
    end
    if not target then
        for _, obj in ipairs(lobby:GetDescendants()) do
            if obj:IsA("BasePart") then
                target = obj
                break
            end
        end
    end

    if target then
        teleportTo(target.Position)
        TPLobbyBtn.Text = "TP'd to Lobby!"
        task.wait(1.5)
        TPLobbyBtn.Text = "TP to Lobby"
    end
end)

-- ============================================================
-- TOGGLE GUI (Right Alt)
-- ============================================================
UserInputService.InputBegan:Connect(function(input, processed)
    if input.KeyCode == Enum.KeyCode.RightAlt then
        MainFrame.Visible = not MainFrame.Visible
    end
end)

-- ============================================================
-- PARENT GUI
-- ============================================================
-- EXPAND CHECKPOINTS
-- ============================================================
local expandedSize = Vector3.new(500, 500, 500)
local originalSizes = {}
local checkpointsExpanded = false

local function expandCheckpoint(part)
    if part and part:IsA("BasePart") and not originalSizes[part] then
        originalSizes[part] = part.Size
        part.Size = expandedSize
        part.Transparency = 0.9
        part.CanTouch = true
    end
end

local function expandAllCurrent()
    local cps = getCheckpoints()
    local count = 0
    for _, cp in ipairs(cps) do
        expandCheckpoint(cp.part)
        count = count + 1
    end
    local currentMap = Workspace:FindFirstChild("CurrentMap")
    local endTile = Workspace:FindFirstChild("EndTile") or (currentMap and currentMap:FindFirstChild("EndTile"))
    if endTile then
        for _, desc in ipairs(endTile:GetDescendants()) do
            if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
                expandCheckpoint(desc)
            end
        end
    end
    return count
end

local expandChunkConn = nil

ExpandCPBtn.MouseButton1Click:Connect(function()
    local currentMap = Workspace:FindFirstChild("CurrentMap")
    if not currentMap then
        ExpandCPBtn.Text = "No CurrentMap!"
        task.wait(1.5)
        ExpandCPBtn.Text = "Expand Checkpoints"
        return
    end

    checkpointsExpanded = not checkpointsExpanded

    if checkpointsExpanded then
        local count = expandAllCurrent()

        -- Watch for new chunks and expand their checkpoints too
        expandChunkConn = currentMap.ChildAdded:Connect(function(child)
            if not checkpointsExpanded then return end
            task.wait(0.5) -- let the chunk finish loading
            if child.Name:match("^Chunk%d+$") then
                local build = child:FindFirstChild("Build")
                if build then
                    local checkpoint = build:FindFirstChild("Checkpoint")
                    if checkpoint then
                        local collider = checkpoint:FindFirstChild("Collider")
                        if collider then
                            expandCheckpoint(collider)
                        else
                            local marker = checkpoint:FindFirstChild("CheckpointMarker")
                            if marker then expandCheckpoint(marker) end
                        end
                    end
                end
            end
        end)

        ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
    else
        if expandChunkConn then
            expandChunkConn:Disconnect()
            expandChunkConn = nil
        end
        for part, size in pairs(originalSizes) do
            if part and part.Parent then
                part.Size = size
                part.Transparency = 1
            end
        end
        originalSizes = {}

        ExpandCPBtn.Text = "Expand Checkpoints"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- AUTO DRIVE (noclip + expanded checkpoints + auto hold W)
-- ============================================================
local autoDriving = false

AutoDriveBtn.MouseButton1Click:Connect(function()
    if autoDriving then
        autoDriving = false
        AutoDriveBtn.Text = "Auto Drive: OFF"
        AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
        -- Disable noclip if we enabled it
        if noclipEnabled then
            noclipEnabled = false
            if noclipBodyForce then
                noclipBodyForce:Destroy()
                noclipBodyForce = nil
            end
            updateNoclipBtn()
        end
        return
    end

    autoDriving = true
    AutoDriveBtn.Text = "Auto Drive: ON"
    AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

    -- Enable noclip (same as noclip drive)
    if not noclipEnabled then
        noclipEnabled = true
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                noclipSavedY = physBody.Position.Y
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
                local bf = Instance.new("BodyForce")
                bf.Name = "NoclipAntiGrav"
                bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                bf.Parent = physBody
                noclipBodyForce = bf
            end
        end
        updateNoclipBtn()
    end

    -- Expand checkpoints
    if not checkpointsExpanded then
        checkpointsExpanded = true
        local count = expandAllCurrent()
        ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
    end

    -- Boost speed
    speedEnabled = true
    speedValue = 200
    updateSpeedBtn()
    applySpeed()

    AutoDriveBtn.Text = "Auto Drive: ON"
end)

-- Auto drive: hold W by firing the ContextActionService bound action
-- + set Humanoid MoveDirection + VirtualInputManager as fallbacks
task.spawn(function()
    local CAS = game:GetService("ContextActionService")
    local VIM = game:GetService("VirtualInputManager")

    while true do
        if autoDriving then
            -- Method 1: Fire W keydown through VirtualInputManager
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.W, false, game)
            end)

            -- Method 2: Set Humanoid MoveDirection forward (relative to camera)
            pcall(function()
                local char = LocalPlayer.Character
                if char then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if hum then
                        local cam = Workspace.CurrentCamera
                        local look = cam.CFrame.LookVector
                        hum:Move(Vector3.new(look.X, 0, look.Z).Unit)
                    end
                end
            end)
        end
        task.wait(0.1)
    end
end)

-- ============================================================
-- NOCLIP DRIVE (noclip + expanded checkpoints + you drive manually)
-- ============================================================
local noclipDriving = false

NoclipDriveBtn.MouseButton1Click:Connect(function()
    noclipDriving = not noclipDriving

    if noclipDriving then
        NoclipDriveBtn.Text = "Noclip Drive: ON"
        NoclipDriveBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

        -- Enable noclip with anti-gravity
        if not noclipEnabled then
            noclipEnabled = true
            local ignore = Workspace:FindFirstChild("Ignore")
            if ignore then
                local physBody = ignore:FindFirstChild(LocalPlayer.Name)
                if physBody and physBody:IsA("BasePart") then
                    noclipSavedY = physBody.Position.Y
                    local existing = physBody:FindFirstChild("NoclipAntiGrav")
                    if existing then existing:Destroy() end
                    local bf = Instance.new("BodyForce")
                    bf.Name = "NoclipAntiGrav"
                    bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                    bf.Parent = physBody
                    noclipBodyForce = bf
                end
            end
            updateNoclipBtn()
        end

        -- Expand checkpoints
        if not checkpointsExpanded then
            checkpointsExpanded = true
            local count = expandAllCurrent()
            ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
            ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
        end

        -- Boost speed to 200
        speedEnabled = true
        speedValue = 200
        updateSpeedBtn()
        applySpeed()

        NoclipDriveBtn.Text = "Noclip Drive: Hold W!"
    else
        NoclipDriveBtn.Text = "Noclip Drive: OFF"
        NoclipDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- AUTO PUMPKINS (collect all PumpkinCoins by TPing to each)
-- ============================================================
local autoPickingPumpkins = false

AutoPumpkinBtn.MouseButton1Click:Connect(function()
    if autoPickingPumpkins then
        autoPickingPumpkins = false
        AutoPumpkinBtn.Text = "Auto Pumpkins: OFF"
        AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
        return
    end

    autoPickingPumpkins = true
    AutoPumpkinBtn.Text = "Auto Pumpkins: ON"
    AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

    task.spawn(function()
        while autoPickingPumpkins do
            -- Find all PumpkinCoin parts in the workspace
            local pumpkins = {}
            local currentMap = Workspace:FindFirstChild("CurrentMap")
            if currentMap then
                for _, desc in ipairs(currentMap:GetDescendants()) do
                    if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
                        table.insert(pumpkins, desc)
                    end
                end
            end
            -- Also check Lobby
            local lobby = Workspace:FindFirstChild("Lobby")
            if lobby then
                for _, desc in ipairs(lobby:GetDescendants()) do
                    if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
                        table.insert(pumpkins, desc)
                    end
                end
            end

            if #pumpkins == 0 then
                AutoPumpkinBtn.Text = "No pumpkins found"
                task.wait(3)
                if autoPickingPumpkins then
                    AutoPumpkinBtn.Text = "Auto Pumpkins: ON"
                end
            else
                local collected = 0
                for _, pumpkin in ipairs(pumpkins) do
                    if not autoPickingPumpkins then break end
                    if pumpkin and pumpkin.Parent then
                        collected = collected + 1
                        AutoPumpkinBtn.Text = "Pumpkin " .. collected .. "/" .. #pumpkins
                        teleportTo(pumpkin.Position)
                        task.wait(0.3)
                    end
                end

                if autoPickingPumpkins then
                    AutoPumpkinBtn.Text = "Got " .. collected .. "! Scanning..."
                    task.wait(3)
                end
            end
        end

        AutoPumpkinBtn.Text = "Auto Pumpkins: OFF"
        AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end)
end)

-- ============================================================
-- AUTO LOBBY (TP to lobby when round ends, hold until new round)
-- ============================================================
local autoLobbyEnabled = false
local autoLobbyConnection = nil

local function getLobbyPosition()
    local lobby = Workspace:FindFirstChild("Lobby")
    if not lobby then return nil end
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            return obj.Position + Vector3.new(0, 5, 0)
        end
    end
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("BasePart") then
            return obj.Position + Vector3.new(0, 5, 0)
        end
    end
    return nil
end

AutoLobbyBtn.MouseButton1Click:Connect(function()
    autoLobbyEnabled = not autoLobbyEnabled
    if autoLobbyEnabled then
        AutoLobbyBtn.Text = "Auto Lobby: ON"
        AutoLobbyBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

        task.spawn(function()
            local wasInRound = false
            local currentMap = Workspace:FindFirstChild("CurrentMap")

            -- Check if we're currently in a round
            if currentMap and #currentMap:GetChildren() > 0 then
                wasInRound = true
            end

            while autoLobbyEnabled do
                currentMap = Workspace:FindFirstChild("CurrentMap")
                local hasChunks = currentMap and #currentMap:GetChildren() > 0

                if wasInRound and not hasChunks then
                    -- Round just ended, TP to lobby
                    wasInRound = false
                    AutoLobbyBtn.Text = "Auto Lobby: WAITING"

                    -- Stop auto drive if running
                    if autoDriving then
                        autoDriving = false
                        AutoDriveBtn.Text = "Auto Drive: OFF"
                        AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
                    end

                    -- Disable noclip
                    if noclipEnabled then
                        noclipEnabled = false
                        if noclipBodyForce then
                            noclipBodyForce:Destroy()
                            noclipBodyForce = nil
                        end
                        updateNoclipBtn()
                    end

                    -- Reset expanded checkpoints state
                    checkpointsExpanded = false
                    originalSizes = {}
                    ExpandCPBtn.Text = "Expand Checkpoints"
                    ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)

                    -- TP to lobby and hold there
                    local lobbyPos = getLobbyPosition()
                    if lobbyPos then
                        teleportTo(lobbyPos)
                    end

                    -- Hold in lobby until new round starts
                    while autoLobbyEnabled and not wasInRound do
                        currentMap = Workspace:FindFirstChild("CurrentMap")
                        hasChunks = currentMap and #currentMap:GetChildren() > 0

                        if hasChunks then
                            wasInRound = true
                            AutoLobbyBtn.Text = "Auto Lobby: ON"
                        else
                            -- Keep player at lobby
                            local pos = getLobbyPosition()
                            if pos then
                                local char = LocalPlayer.Character
                                if char then
                                    local hrp = char:FindFirstChild("HumanoidRootPart")
                                    if hrp and (hrp.Position - pos).Magnitude > 50 then
                                        teleportTo(pos)
                                    end
                                end
                            end
                            task.wait(1)
                        end
                    end
                elseif not wasInRound and hasChunks then
                    wasInRound = true
                    AutoLobbyBtn.Text = "Auto Lobby: ON"
                end

                task.wait(0.5)
            end
        end)
    else
        AutoLobbyBtn.Text = "Auto Lobby: OFF"
        AutoLobbyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- UNLOAD
-- ============================================================
UnloadBtn.BackgroundColor3 = Color3.fromRGB(140, 30, 30)

UnloadBtn.MouseButton1Click:Connect(function()
    -- Stop all features
    autoDriving = false
    noclipDriving = false
    autoPickingPumpkins = false
    autoLobbyEnabled = false
    speedEnabled = false
    espEnabled = false
    clearESP()

    -- Restore noclip
    noclipEnabled = false
    if noclipBodyForce then
        noclipBodyForce:Destroy()
        noclipBodyForce = nil
    end
    local ignore = Workspace:FindFirstChild("Ignore")
    if ignore then
        local physBody = ignore:FindFirstChild(LocalPlayer.Name)
        if physBody and physBody:IsA("BasePart") then
            physBody.CanCollide = true
            local ag = physBody:FindFirstChild("NoclipAntiGrav")
            if ag then ag:Destroy() end
        end
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            for _, part in ipairs(scooter:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
    end
    local char = LocalPlayer.Character
    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then part.CanCollide = true end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hum.WalkSpeed = 16 end
    end

    -- Restore expanded checkpoints
    for part, size in pairs(originalSizes) do
        if part and part.Parent then
            part.Size = size
            part.Transparency = 1
        end
    end
    originalSizes = {}
    checkpointsExpanded = false
    if expandChunkConn then
        expandChunkConn:Disconnect()
        expandChunkConn = nil
    end

    -- Restore speedCoilOn
    pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        local cv = rs:FindFirstChild("ClientVariables")
        if cv then
            local sc = cv:FindFirstChild("speedCoilOn")
            if sc then sc.Value = false end
        end
    end)

    -- Restore SpeedMultiplier
    if ignore then
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            local sm = scooter:FindFirstChild("SpeedMultiplier")
            if sm and sm:IsA("ValueBase") then sm.Value = 1 end
        end
    end

    ScreenGui:Destroy()
end)

-- ============================================================
-- INIT
-- ============================================================
ScreenGui.Parent = (syn and syn.protect_gui and syn.protect_gui(ScreenGui)) or
                   (gethui and gethui()) or
                   game:GetService("CoreGui")

updateSpeedBtn()
updateNoclipBtn()

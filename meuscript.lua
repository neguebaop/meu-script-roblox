local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local mouse = player:GetMouse()

local state = {
	panelOpen = true,

	noclip = false,
	fly = false,
	superJump = false,
	infiniteJump = false,
	invisible = false,
	frozen = false,

	esp = false,
	nameEsp = false,

	testShield = false,
	autoHeal = false,
	restoreStamina = false,
	infiniteHunger = false,
	collidir = false,

	clickTP = false,

	fullbright = false,
	noFog = false,

	vehicleBoost = false,
	vehicleBoostMultiplier = 2.5,

	flySpeed = 80,
	walkSpeed = 16,
	jumpPower = 120,
	tpDistance = 50,
	fov = 70,
	cameraZoom = 12,
	brightness = 2,
	clockTime = 14,

	panelTransparency = 0.04,

	themeColor = Color3.fromRGB(190, 0, 0),
	accentRed = Color3.fromRGB(255, 45, 45),
	bgColor = Color3.fromRGB(7, 7, 9),

	espColor = Color3.fromRGB(255, 255, 255),

	savedCFrame = nil,
	currentTab = "Player",
	lastHealth = nil,
	showCoords = false,
}

local originalLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
}

local flyBV = nil
local flyBG = nil
local espCache = {}
local invisCache = {}
local coordLabel
local gui
local godConn = nil
local spinAngle = 0
local objectHighlightCache = {}
local boostedVehicleInstances = {}

local itemHighlightCache = {}
local scannedItems = {}
local selectedScannedItem = nil
local itemListFrame
local itemSelectedLabel

local RESOURCE_NAME_SETS = {
	stamina = {"stamina", "energy", "mana", "sprint", "power"},
	hunger = {"fome", "hunger", "food", "satiety", "satiation", "hungervalue", "foodvalue"}
}

local VEHICLE_VALUE_NAMES = {
	"Speed", "MaxSpeed", "WalkSpeed", "SprintSpeed", "HorseSpeed", "MoveSpeed", "Torque"
}

local OBJECT_COLORS = {
	["Amarelo"] = Color3.fromRGB(255, 230, 0),
	["Vermelho"] = Color3.fromRGB(255, 0, 0),
	["Azul"] = Color3.fromRGB(0, 120, 255),
	["Verde"] = Color3.fromRGB(0, 255, 120),
	["Branco"] = Color3.fromRGB(255, 255, 255),
	["Preto"] = Color3.fromRGB(10, 10, 10),
}

local ITEM_KEYWORDS = {
	"lanterna", "lantern", "flashlight",
	"lockpick",
	"chave", "key"
}

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Sterteamo",
			Text = text,
			Duration = 3
		})
	end)
end

local function getCharacter()
	return player.Character or player.CharacterAdded:Wait()
end

local function getHumanoid()
	local char = getCharacter()
	return char:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local char = getCharacter()
	return char:FindFirstChild("HumanoidRootPart")
end

local function safeDestroy(obj)
	if obj and typeof(obj) == "Instance" and obj.Parent then
		obj:Destroy()
	end
end

local function applyWalkSpeed()
	local hum = getHumanoid()
	if hum then
		hum.WalkSpeed = state.walkSpeed
	end
end

local function applyJump()
	local hum = getHumanoid()
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = state.superJump and state.jumpPower or 50
	end
end

local function clearInvisibleCache()
	invisCache = {}
end

local function setInvisible(enabled)
	local char = getCharacter()

	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("BasePart") then
			if invisCache[obj] == nil then
				invisCache[obj] = obj.LocalTransparencyModifier
			end

			if obj.Name == "HumanoidRootPart" then
				obj.LocalTransparencyModifier = 1
			else
				obj.LocalTransparencyModifier = enabled and 1 or invisCache[obj]
			end
		elseif obj:IsA("Decal") then
			if invisCache[obj] == nil then
				invisCache[obj] = obj.Transparency
			end
			obj.Transparency = enabled and 1 or invisCache[obj]
		end
	end
end

local function startFly()
	local root = getRoot()
	local hum = getHumanoid()
	if not root or not hum then return end

	safeDestroy(flyBV)
	safeDestroy(flyBG)

	flyBV = Instance.new("BodyVelocity")
	flyBV.Name = "SterloveFlyVelocity"
	flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
	flyBV.Velocity = Vector3.zero
	flyBV.Parent = root

	flyBG = Instance.new("BodyGyro")
	flyBG.Name = "SterloveFlyGyro"
	flyBG.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	flyBG.P = 1e5
	flyBG.CFrame = camera.CFrame
	flyBG.Parent = root

	hum.PlatformStand = true
end

local function stopFly()
	local hum = getHumanoid()
	if hum then
		hum.PlatformStand = false
	end

	safeDestroy(flyBV)
	safeDestroy(flyBG)
	flyBV = nil
	flyBG = nil
end

local function setFrozen(enabled)
	local root = getRoot()
	local hum = getHumanoid()
	if not root or not hum then return end

	state.frozen = enabled
	root.Anchored = enabled

	if enabled then
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	else
		applyWalkSpeed()
		applyJump()
	end
end

local function clearESP(plr)
	local data = espCache[plr]
	if not data then return end

	for _, obj in pairs(data) do
		if typeof(obj) == "Instance" then
			safeDestroy(obj)
		end
	end

	espCache[plr] = nil
end

local function buildESP(plr)
	if plr == player then return end
	clearESP(plr)

	local char = plr.Character
	if not char then return end

	local head = char:FindFirstChild("Head")
	if not head then return end
	if not gui then return end

	local highlight = Instance.new("Highlight")
	highlight.Name = "SterloveESPHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = state.espColor
	highlight.OutlineColor = state.espColor
	highlight.FillTransparency = 0.72
	highlight.OutlineTransparency = 0
	highlight.Enabled = state.esp
	highlight.Adornee = char
	highlight.Parent = gui

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "SterloveESPBillboard"
	billboard.Size = UDim2.new(0, 160, 0, 36)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.Enabled = state.nameEsp
	billboard.Adornee = head
	billboard.Parent = gui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = state.espColor
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.Text = plr.Name
	label.Parent = billboard

	espCache[plr] = {
		highlight = highlight,
		billboard = billboard,
		label = label
	}
end

local function refreshESP()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			buildESP(plr)
		end
	end
end

local function removeAllESP()
	for plr in pairs(espCache) do
		clearESP(plr)
	end
end

local function setESPColor(color)
	state.espColor = color
	for _, data in pairs(espCache) do
		if data.highlight then
			data.highlight.FillColor = color
			data.highlight.OutlineColor = color
		end
		if data.label then
			data.label.TextColor3 = color
		end
	end
end

local function applyLighting()
	if state.fullbright then
		Lighting.Brightness = state.brightness
		Lighting.ClockTime = state.clockTime
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(180, 180, 180)
		Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
	else
		Lighting.Brightness = originalLighting.Brightness
		Lighting.ClockTime = originalLighting.ClockTime
		Lighting.GlobalShadows = originalLighting.GlobalShadows
		Lighting.Ambient = originalLighting.Ambient
		Lighting.OutdoorAmbient = originalLighting.OutdoorAmbient
	end

	if state.noFog then
		Lighting.FogEnd = 100000
	else
		Lighting.FogEnd = originalLighting.FogEnd
	end

	camera.FieldOfView = state.fov
	player.CameraMaxZoomDistance = state.cameraZoom
	player.CameraMinZoomDistance = math.min(0.5, state.cameraZoom)
end

local function normalizeName(str)
	return string.lower(tostring(str or ""))
end

local function nameInSet(name, setList)
	local lowered = normalizeName(name)
	for _, validName in ipairs(setList) do
		if lowered == normalizeName(validName) then
			return true
		end
	end
	return false
end

local function getBestMaxForValueObject(valueObj)
	if not valueObj or not valueObj.Parent then
		return nil
	end

	local baseName = valueObj.Name
	local parent = valueObj.Parent

	local candidates = {
		"Max" .. baseName,
		baseName .. "Max",
		"max" .. baseName,
		baseName .. "_Max",
		baseName .. "Limit",
		"MaxValue"
	}

	for _, candidateName in ipairs(candidates) do
		local candidate = parent:FindFirstChild(candidateName)
		if candidate and (candidate:IsA("NumberValue") or candidate:IsA("IntValue")) then
			return candidate.Value
		end
	end

	for _, attrName in ipairs(candidates) do
		local attr = parent:GetAttribute(attrName)
		if typeof(attr) == "number" then
			return attr
		end
	end

	return nil
end

local function setValueObjectToTarget(valueObj, fallbackValue, onlyWhenLower)
	if not valueObj then return end
	if not (valueObj:IsA("NumberValue") or valueObj:IsA("IntValue")) then return end

	local maxValue = getBestMaxForValueObject(valueObj) or fallbackValue

	if onlyWhenLower then
		if valueObj.Value < maxValue then
			valueObj.Value = maxValue
		end
	else
		valueObj.Value = maxValue
	end
end

local function trySetAttribute(container, attrName, fallbackValue, onlyWhenLower)
	local current = container:GetAttribute(attrName)
	if typeof(current) ~= "number" then
		return
	end

	local maxAttr = container:GetAttribute("Max" .. attrName)
		or container:GetAttribute(attrName .. "Max")
		or container:GetAttribute("max" .. attrName)

	local target = typeof(maxAttr) == "number" and maxAttr or fallbackValue

	if onlyWhenLower then
		if current < target then
			container:SetAttribute(attrName, target)
		end
	else
		container:SetAttribute(attrName, target)
	end
end

local function forceResourcesOnContainer(container, resourceNames, fallbackValue, onlyWhenLower)
	if not container then return end

	for _, obj in ipairs(container:GetDescendants()) do
		if (obj:IsA("NumberValue") or obj:IsA("IntValue")) and nameInSet(obj.Name, resourceNames) then
			setValueObjectToTarget(obj, fallbackValue, onlyWhenLower)
		end
	end

	for _, resourceName in ipairs(resourceNames) do
		trySetAttribute(container, resourceName, fallbackValue, onlyWhenLower)

		local properName = string.upper(string.sub(resourceName, 1, 1)) .. string.sub(resourceName, 2)
		trySetAttribute(container, properName, fallbackValue, onlyWhenLower)

		local upperName = string.upper(resourceName)
		trySetAttribute(container, upperName, fallbackValue, onlyWhenLower)
	end
end

local function forceResourceGroup(resourceNames, fallbackValue, onlyWhenLower)
	local char = player.Character
	forceResourcesOnContainer(player, resourceNames, fallbackValue, onlyWhenLower)
	if char then
		forceResourcesOnContainer(char, resourceNames, fallbackValue, onlyWhenLower)
	end
end

local function disconnectGod()
	if godConn then
		godConn:Disconnect()
		godConn = nil
	end
end

local function hookGodMode(hum)
	disconnectGod()
	if not hum then return end

	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end)

	godConn = hum.HealthChanged:Connect(function(newHealth)
		if state.testShield and newHealth < hum.MaxHealth then
			hum.Health = hum.MaxHealth
		end
	end)
end

local function colorDistance(a, b)
	return math.sqrt(
		(a.R - b.R) * (a.R - b.R) +
		(a.G - b.G) * (a.G - b.G) +
		(a.B - b.B) * (a.B - b.B)
	)
end

local function clearObjectHighlights()
	for _, obj in ipairs(objectHighlightCache) do
		safeDestroy(obj)
	end
	objectHighlightCache = {}
end

local function addObjectHighlight(target, color)
	if not gui or not target then return end

	local h = Instance.new("Highlight")
	h.Name = "SterloveObjectHighlight"
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.FillColor = color
	h.OutlineColor = color
	h.FillTransparency = 0.72
	h.OutlineTransparency = 0
	h.Adornee = target
	h.Parent = gui

	table.insert(objectHighlightCache, h)
end

local function highlightPartsByColor(targetColor, prettyName)
	clearObjectHighlights()

	local count = 0
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("BasePart") then
			if colorDistance(obj.Color, targetColor) <= 0.18 then
				addObjectHighlight(obj, targetColor)
				count += 1
			end
		end
	end

	notify(prettyName .. ": " .. tostring(count) .. " objetos encontrados")
end

local function findNameHighlightTarget(obj)
	if obj:IsA("Model") then
		return obj
	elseif obj:IsA("BasePart") then
		return obj
	end

	local model = obj:FindFirstAncestorOfClass("Model")
	if model then
		return model
	end

	local part = obj:IsA("Instance") and obj:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part
	end

	return nil
end

local function highlightObjectsByName(searchText)
	clearObjectHighlights()

	searchText = normalizeName(searchText)
	if searchText == "" then
		notify("Digite um nome para filtrar")
		return
	end

	local seen = {}
	local count = 0

	for _, obj in ipairs(Workspace:GetDescendants()) do
		if string.find(normalizeName(obj.Name), searchText, 1, true) then
			local target = findNameHighlightTarget(obj)
			if target and not seen[target] then
				seen[target] = true
				addObjectHighlight(target, Color3.fromRGB(255, 170, 0))
				count += 1
			end
		end
	end

	notify("Filtro por nome: " .. tostring(count) .. " objetos encontrados")
end

local function clearItemHighlights()
	for _, obj in ipairs(itemHighlightCache) do
		safeDestroy(obj)
	end
	itemHighlightCache = {}
end

local function addItemHighlight(target, color)
	if not gui or not target then return end

	local h = Instance.new("Highlight")
	h.Name = "SterloveItemHighlight"
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.FillColor = color
	h.OutlineColor = color
	h.FillTransparency = 0.45
	h.OutlineTransparency = 0
	h.Adornee = target
	h.Parent = gui

	table.insert(itemHighlightCache, h)
end

local function getTeleportPositionFromTarget(target)
	if not target then return nil end

	if target:IsA("Model") then
		return target:GetPivot().Position
	elseif target:IsA("BasePart") then
		return target.Position
	elseif target:IsA("Tool") then
		local handle = target:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return handle.Position
		end
	end

	local part = target:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.Position
	end

	return nil
end

local function getItemDisplayName(name)
	local lowered = normalizeName(name)
	if string.find(lowered, "lockpick", 1, true) then
		return "Lockpick"
	elseif string.find(lowered, "lanterna", 1, true) or string.find(lowered, "lantern", 1, true) or string.find(lowered, "flashlight", 1, true) then
		return "Lanterna"
	elseif string.find(lowered, "chave", 1, true) or string.find(lowered, "key", 1, true) then
		return "Chave"
	end
	return name
end

local function findItemTarget(obj)
	if obj:IsA("Tool") then
		return obj
	elseif obj:IsA("Model") then
		return obj
	elseif obj:IsA("BasePart") then
		local toolAncestor = obj:FindFirstAncestorWhichIsA("Tool")
		if toolAncestor then
			return toolAncestor
		end

		local modelAncestor = obj:FindFirstAncestorOfClass("Model")
		if modelAncestor then
			return modelAncestor
		end

		return obj
	end

	local toolAncestor = obj:FindFirstAncestorWhichIsA("Tool")
	if toolAncestor then
		return toolAncestor
	end

	local modelAncestor = obj:FindFirstAncestorOfClass("Model")
	if modelAncestor then
		return modelAncestor
	end

	local part = obj:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part
	end

	return nil
end

local function clearItemListButtons()
	if not itemListFrame then return end

	for _, child in ipairs(itemListFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
end

local function updateSelectedItemLabel()
	if not itemSelectedLabel then return end

	if selectedScannedItem and selectedScannedItem.target and selectedScannedItem.target.Parent then
		itemSelectedLabel.Text = "Selecionado: " .. selectedScannedItem.displayName .. " (" .. selectedScannedItem.target.Name .. ")"
	else
		itemSelectedLabel.Text = "Selecionado: nenhum"
	end
end

local function selectScannedItem(entry)
	selectedScannedItem = entry
	updateSelectedItemLabel()

	clearItemHighlights()
	for _, item in ipairs(scannedItems) do
		if item.target and item.target.Parent then
			local color = (item == entry) and Color3.fromRGB(255, 255, 0) or Color3.fromRGB(255, 140, 0)
			addItemHighlight(item.target, color)
		end
	end
end

local function rebuildItemListUI()
	if not itemListFrame then return end

	clearItemListButtons()

	local y = 0
	for index, entry in ipairs(scannedItems) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -6, 0, 34)
		btn.Position = UDim2.new(0, 3, 0, y)
		btn.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
		btn.TextColor3 = Color3.fromRGB(255, 245, 245)
		btn.Text = string.format("%02d - %s | %s", index, entry.displayName, entry.target.Name)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.AutoButtonColor = true
		btn.Parent = itemListFrame

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = btn

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(170, 30, 30)
		stroke.Thickness = 1
		stroke.Parent = btn

		btn.MouseButton1Click:Connect(function()
			selectScannedItem(entry)
		end)

		y += 38
	end

	itemListFrame.CanvasSize = UDim2.new(0, 0, 0, y + 4)
end

local function scanMapItems()
	scannedItems = {}
	selectedScannedItem = nil
	clearItemHighlights()

	local seenTargets = {}

	for _, obj in ipairs(Workspace:GetDescendants()) do
		local lowerName = normalizeName(obj.Name)
		local matched = false

		for _, keyword in ipairs(ITEM_KEYWORDS) do
			if string.find(lowerName, keyword, 1, true) then
				matched = true
				break
			end
		end

		if matched then
			local target = findItemTarget(obj)
			if target and target.Parent and not seenTargets[target] then
				local pos = getTeleportPositionFromTarget(target)
				if pos then
					seenTargets[target] = true
					table.insert(scannedItems, {
						target = target,
						displayName = getItemDisplayName(target.Name),
						position = pos
					})
				end
			end
		end
	end

	table.sort(scannedItems, function(a, b)
		return normalizeName(a.displayName) < normalizeName(b.displayName)
	end)

	for _, entry in ipairs(scannedItems) do
		addItemHighlight(entry.target, Color3.fromRGB(255, 140, 0))
	end

	rebuildItemListUI()
	updateSelectedItemLabel()
	notify("Itens encontrados: " .. tostring(#scannedItems))
end

local function teleportToSelectedItem()
	if not selectedScannedItem or not selectedScannedItem.target or not selectedScannedItem.target.Parent then
		notify("Nenhum item selecionado")
		return
	end

	local root = getRoot()
	if not root then return end

	local pos = getTeleportPositionFromTarget(selectedScannedItem.target)
	if not pos then
		notify("Nao foi possivel teleportar ate esse item")
		return
	end

	root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
end

local function boostVehicleModel(vehicleModel)
	if not vehicleModel or boostedVehicleInstances[vehicleModel] then
		return
	end

	boostedVehicleInstances[vehicleModel] = {}

	local function rememberOriginal(inst, propName, oldValue)
		boostedVehicleInstances[vehicleModel][#boostedVehicleInstances[vehicleModel] + 1] = {
			instance = inst,
			property = propName,
			value = oldValue
		}
	end

	for _, obj in ipairs(vehicleModel:GetDescendants()) do
		if obj:IsA("VehicleSeat") then
			pcall(function()
				rememberOriginal(obj, "MaxSpeed", obj.MaxSpeed)
				obj.MaxSpeed = obj.MaxSpeed * state.vehicleBoostMultiplier
			end)

			pcall(function()
				rememberOriginal(obj, "Torque", obj.Torque)
				obj.Torque = obj.Torque * state.vehicleBoostMultiplier
			end)

			pcall(function()
				rememberOriginal(obj, "TurnSpeed", obj.TurnSpeed)
				obj.TurnSpeed = obj.TurnSpeed * math.max(1.15, state.vehicleBoostMultiplier * 0.85)
			end)
		elseif obj:IsA("NumberValue") or obj:IsA("IntValue") then
			if nameInSet(obj.Name, VEHICLE_VALUE_NAMES) then
				rememberOriginal(obj, "Value", obj.Value)
				obj.Value = obj.Value * state.vehicleBoostMultiplier
			end
		end
	end
end

local function restoreBoostedVehicle(vehicleModel)
	local saved = boostedVehicleInstances[vehicleModel]
	if not saved then return end

	for _, item in ipairs(saved) do
		if item.instance and item.instance.Parent then
			pcall(function()
				item.instance[item.property] = item.value
			end)
		end
	end

	boostedVehicleInstances[vehicleModel] = nil
end

local function restoreAllVehicles()
	for model in pairs(boostedVehicleInstances) do
		restoreBoostedVehicle(model)
	end
end

local function getCurrentSeat()
	local hum = getHumanoid()
	if not hum then return nil end
	return hum.SeatPart
end

gui = Instance.new("ScreenGui")
gui.Name = "SterloveDebugPanel"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.new(0, 820, 0, 700)
main.Position = UDim2.new(0.5, -410, 0.5, -350)
main.BackgroundColor3 = state.bgColor
main.BackgroundTransparency = state.panelTransparency
main.BorderSizePixel = 0
main.Parent = gui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 18)
mainCorner.Parent = main

local mainStroke = Instance.new("UIStroke")
mainStroke.Thickness = 2
mainStroke.Color = state.themeColor
mainStroke.Parent = main

local mainGradient = Instance.new("UIGradient")
mainGradient.Rotation = 35
mainGradient.Color = ColorSequence.new{
	ColorSequenceKeypoint.new(0, Color3.fromRGB(8, 8, 10)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(30, 0, 0)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0))
}
mainGradient.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 40)
title.Position = UDim2.new(0, 12, 0, 8)
title.BackgroundTransparency = 1
title.Text = "STERLOVE"
title.Font = Enum.Font.GothamBlack
title.TextSize = 28
title.TextColor3 = state.themeColor
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = main

local subtitle = Instance.new("TextLabel")
subtitle.Size = UDim2.new(1, -20, 0, 18)
subtitle.Position = UDim2.new(0, 12, 0, 42)
subtitle.BackgroundTransparency = 1
subtitle.Text = "Painel criado por @link"
subtitle.Font = Enum.Font.Gotham
subtitle.TextSize = 12
subtitle.TextColor3 = state.accentRed
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Parent = main

coordLabel = Instance.new("TextLabel")
coordLabel.Size = UDim2.new(0, 320, 0, 20)
coordLabel.Position = UDim2.new(1, -330, 0, 16)
coordLabel.BackgroundTransparency = 1
coordLabel.Text = ""
coordLabel.TextColor3 = Color3.fromRGB(255, 180, 180)
coordLabel.Font = Enum.Font.Gotham
coordLabel.TextSize = 12
coordLabel.TextXAlignment = Enum.TextXAlignment.Right
coordLabel.Parent = main

local particles = Instance.new("Frame")
particles.Size = UDim2.new(1, 0, 1, 0)
particles.BackgroundTransparency = 1
particles.Parent = main

for i = 1, 26 do
	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, math.random(2, 5), 0, math.random(8, 18))
	dot.Position = UDim2.new(math.random(), 0, math.random(), 0)
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = (i % 2 == 0) and Color3.fromRGB(255, 20, 20) or Color3.fromRGB(90, 0, 0)
	dot.BackgroundTransparency = 0.45
	dot.Rotation = math.random(-25, 25)
	dot.Parent = particles

	local dc = Instance.new("UICorner")
	dc.CornerRadius = UDim.new(1, 0)
	dc.Parent = dot

	task.spawn(function()
		while dot.Parent do
			TweenService:Create(
				dot,
				TweenInfo.new(math.random(2, 5), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{
					Position = UDim2.new(math.random(), 0, math.random(), 0),
					BackgroundTransparency = math.random(35, 70) / 100,
					Rotation = math.random(-40, 40)
				}
			):Play()
			task.wait(math.random(2, 4))
		end
	end)
end

local left = Instance.new("Frame")
left.Size = UDim2.new(0, 170, 1, -75)
left.Position = UDim2.new(0, 10, 0, 65)
left.BackgroundTransparency = 1
left.Parent = main

local leftLayout = Instance.new("UIListLayout")
leftLayout.Padding = UDim.new(0, 8)
leftLayout.Parent = left

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -190, 1, -75)
content.Position = UDim2.new(0, 180, 0, 65)
content.BackgroundTransparency = 1
content.Parent = main

local pages = {}
local tabButtons = {}

local function createPage(name)
	local page = Instance.new("ScrollingFrame")
	page.Name = name
	page.Size = UDim2.new(1, 0, 1, 0)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 4
	page.CanvasSize = UDim2.new(0, 0, 0, 2600)
	page.Visible = false
	page.Parent = content

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.Parent = page

	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 20)
	end)

	pages[name] = page
	return page
end

local function makeTab(name)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 42)
	b.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
	b.TextColor3 = Color3.fromRGB(255, 240, 240)
	b.Text = name
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.AutoButtonColor = true
	b.Parent = left

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = b

	local s = Instance.new("UIStroke")
	s.Thickness = 1.3
	s.Color = state.themeColor
	s.Parent = b

	tabButtons[name] = {button = b, stroke = s}
	return b
end

local function makeSection(parent, text)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 32)
	frame.BackgroundColor3 = Color3.fromRGB(18, 0, 0)
	frame.BackgroundTransparency = 0.15
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(120, 0, 0)
	stroke.Thickness = 1
	stroke.Parent = frame

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 1, 0)
	label.Position = UDim2.new(0, 12, 0, 0)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.fromRGB(255, 80, 80)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = frame

	return frame
end

local function makeButton(parent, text)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 40)
	b.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
	b.TextColor3 = Color3.fromRGB(255, 245, 245)
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.AutoButtonColor = true
	b.Parent = parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = b

	local s = Instance.new("UIStroke")
	s.Thickness = 1.3
	s.Color = state.themeColor
	s.Parent = b

	return b
end

local function makeBox(parent, placeholder, defaultText)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, 0, 0, 38)
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
	box.TextColor3 = Color3.fromRGB(255, 255, 255)
	box.PlaceholderText = placeholder
	box.Text = defaultText or ""
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.Gotham
	box.TextSize = 14
	box.Parent = parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = box

	local s = Instance.new("UIStroke")
	s.Thickness = 1.1
	s.Color = state.accentRed
	s.Parent = box

	return box
end

local function makeColorButton(parent, text, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.24, 0, 0, 36)
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.AutoButtonColor = true
	b.Parent = parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b

	local s = Instance.new("UIStroke")
	s.Thickness = 1
	s.Color = Color3.fromRGB(255, 255, 255)
	s.Parent = b

	return b
end

local function switchTab(name)
	state.currentTab = name
	for pageName, page in pairs(pages) do
		page.Visible = (pageName == name)
	end

	for tabName, data in pairs(tabButtons) do
		data.button.BackgroundColor3 = (tabName == name) and Color3.fromRGB(45, 0, 0) or Color3.fromRGB(14, 14, 16)
	end
end

local playerPage = createPage("Player")
local visualPage = createPage("Visual")
local combatPage = createPage("Combat")
local teleportPage = createPage("Teleport")
local lightingPage = createPage("Lighting")
local settingsPage = createPage("Settings")

for _, name in ipairs({"Player", "Visual", "Combat", "Teleport", "Lighting", "Settings"}) do
	local tab = makeTab(name)
	tab.MouseButton1Click:Connect(function()
		switchTab(name)
	end)
end

switchTab("Player")

makeSection(playerPage, "MOVIMENTO")
local walkBox = makeBox(playerPage, "WalkSpeed", tostring(state.walkSpeed))
local walkApply = makeButton(playerPage, "Aplicar velocidade")
local jumpBox = makeBox(playerPage, "JumpPower", tostring(state.jumpPower))
local jumpApply = makeButton(playerPage, "Aplicar pulo")
local flySpeedBox = makeBox(playerPage, "Fly Speed", tostring(state.flySpeed))
local flyApply = makeButton(playerPage, "Aplicar velocidade do voo")

makeSection(playerPage, "VEICULO / MONTARIA")
local vehicleBoostBox = makeBox(playerPage, "Multiplicador do boost", tostring(state.vehicleBoostMultiplier))
local vehicleBoostApply = makeButton(playerPage, "Aplicar multiplicador do boost")
local vehicleBoostBtn = makeButton(playerPage, "Boost de veiculo: OFF")

makeSection(playerPage, "HABILIDADES")
local noclipBtn = makeButton(playerPage, "Noclip: OFF")
local flyBtn = makeButton(playerPage, "Fly: OFF")
local superJumpBtn = makeButton(playerPage, "Super Jump: OFF")
local infJumpBtn = makeButton(playerPage, "Infinite Jump: OFF")
local invisBtn = makeButton(playerPage, "Invisibilidade: OFF")
local freezeBtn = makeButton(playerPage, "Freeze: OFF")
local resetCharBtn = makeButton(playerPage, "Reset Character")

makeSection(visualPage, "ESP")
local espBtn = makeButton(visualPage, "ESP Highlight: OFF")
local nameEspBtn = makeButton(visualPage, "Nome + distancia: OFF")

makeSection(visualPage, "CORES DO ESP")
local colorHolder = Instance.new("Frame")
colorHolder.Size = UDim2.new(1, 0, 0, 130)
colorHolder.BackgroundTransparency = 1
colorHolder.Parent = visualPage

local colorGrid = Instance.new("UIGridLayout")
colorGrid.CellSize = UDim2.new(0.24, 0, 0, 36)
colorGrid.CellPadding = UDim2.new(0.01, 0, 0, 8)
colorGrid.Parent = colorHolder

local redBtn = makeColorButton(colorHolder, "Vermelho", Color3.fromRGB(255, 0, 0))
local whiteBtn = makeColorButton(colorHolder, "Branco", Color3.fromRGB(255, 255, 255))
local blueBtn = makeColorButton(colorHolder, "Azul", Color3.fromRGB(0, 120, 255))
local pinkBtn = makeColorButton(colorHolder, "Rosa", Color3.fromRGB(255, 80, 200))
local greenBtn = makeColorButton(colorHolder, "Verde", Color3.fromRGB(0, 255, 120))
local yellowBtn = makeColorButton(colorHolder, "Amarelo", Color3.fromRGB(255, 230, 0))
local purpleBtn = makeColorButton(colorHolder, "Roxo", Color3.fromRGB(160, 0, 255))
local cyanBtn = makeColorButton(colorHolder, "Ciano", Color3.fromRGB(0, 255, 255))

makeSection(visualPage, "OBJETOS DO MAPA")
local objectNameBox = makeBox(visualPage, "Filtrar objeto por nome", "")
local objectNameBtn = makeButton(visualPage, "Localizar objeto por nome")
local objectColorHolder = Instance.new("Frame")
objectColorHolder.Size = UDim2.new(1, 0, 0, 140)
objectColorHolder.BackgroundTransparency = 1
objectColorHolder.Parent = visualPage

local objectColorGrid = Instance.new("UIGridLayout")
objectColorGrid.CellSize = UDim2.new(0.24, 0, 0, 36)
objectColorGrid.CellPadding = UDim2.new(0.01, 0, 0, 8)
objectColorGrid.Parent = objectColorHolder

local objYellowBtn = makeColorButton(objectColorHolder, "Amarelo", Color3.fromRGB(255, 230, 0))
local objRedBtn = makeColorButton(objectColorHolder, "Vermelho", Color3.fromRGB(255, 0, 0))
local objBlueBtn = makeColorButton(objectColorHolder, "Azul", Color3.fromRGB(0, 120, 255))
local objGreenBtn = makeColorButton(objectColorHolder, "Verde", Color3.fromRGB(0, 255, 120))
local objWhiteBtn = makeColorButton(objectColorHolder, "Branco", Color3.fromRGB(255, 255, 255))
local objBlackBtn = makeColorButton(objectColorHolder, "Preto", Color3.fromRGB(15, 15, 15))
local clearObjectBtn = makeButton(visualPage, "Limpar highlights de objetos")

makeSection(visualPage, "ITENS")
local scanItemsBtn = makeButton(visualPage, "Escanear Itens")

itemSelectedLabel = Instance.new("TextLabel")
itemSelectedLabel.Size = UDim2.new(1, 0, 0, 28)
itemSelectedLabel.BackgroundTransparency = 1
itemSelectedLabel.Text = "Selecionado: nenhum"
itemSelectedLabel.TextColor3 = Color3.fromRGB(255, 200, 200)
itemSelectedLabel.Font = Enum.Font.Gotham
itemSelectedLabel.TextSize = 12
itemSelectedLabel.TextXAlignment = Enum.TextXAlignment.Left
itemSelectedLabel.Parent = visualPage

itemListFrame = Instance.new("ScrollingFrame")
itemListFrame.Size = UDim2.new(1, 0, 0, 180)
itemListFrame.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
itemListFrame.BorderSizePixel = 0
itemListFrame.ScrollBarThickness = 4
itemListFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
itemListFrame.Parent = visualPage

local itemListCorner = Instance.new("UICorner")
itemListCorner.CornerRadius = UDim.new(0, 12)
itemListCorner.Parent = itemListFrame

local itemListStroke = Instance.new("UIStroke")
itemListStroke.Thickness = 1
itemListStroke.Color = Color3.fromRGB(170, 35, 35)
itemListStroke.Parent = itemListFrame

local tpItemBtn = makeButton(visualPage, "Teleportar ate item selecionado")
local clearItemsBtn = makeButton(visualPage, "Limpar highlights de itens")

makeSection(combatPage, "TESTE LOCAL")
local shieldBtn = makeButton(combatPage, "Escudo local: OFF")
local healBtn = makeButton(combatPage, "Auto Heal: OFF")
local staminaBtn = makeButton(combatPage, "Restaurar stamina: OFF")
local hungerBtn = makeButton(combatPage, "Fome infinita: OFF")
local collidirBtn = makeButton(combatPage, "Colidir: OFF")

makeSection(teleportPage, "MOVIMENTO")
local tpBox = makeBox(teleportPage, "Studs para frente", tostring(state.tpDistance))
local tpBtn = makeButton(teleportPage, "Teleportar para frente")
local clickTPBtn = makeButton(teleportPage, "Click TP: OFF")

makeSection(teleportPage, "POSICOES")
local savePosBtn = makeButton(teleportPage, "Salvar posicao")
local loadPosBtn = makeButton(teleportPage, "Voltar para posicao salva")

makeSection(teleportPage, "PLAYER")
local playerListBox = makeBox(teleportPage, "Nome do jogador", "")
local goToPlayerBtn = makeButton(teleportPage, "Ir ate o jogador")

makeSection(lightingPage, "ILUMINACAO")
local fullbrightBtn = makeButton(lightingPage, "Fullbright: OFF")
local noFogBtn = makeButton(lightingPage, "No Fog: OFF")

local brightnessBox = makeBox(lightingPage, "Brightness", tostring(state.brightness))
local brightnessBtn = makeButton(lightingPage, "Aplicar brilho")

local clockBox = makeBox(lightingPage, "Hora do dia (0-24)", tostring(state.clockTime))
local clockBtn = makeButton(lightingPage, "Aplicar hora")

local fovBox = makeBox(lightingPage, "FOV", tostring(state.fov))
local fovBtn = makeButton(lightingPage, "Aplicar FOV")

local zoomBox = makeBox(lightingPage, "Camera Zoom", tostring(state.cameraZoom))
local zoomBtn = makeButton(lightingPage, "Aplicar zoom")

makeSection(settingsPage, "PAINEL")
local transBox = makeBox(settingsPage, "Transparencia 0 a 1", tostring(state.panelTransparency))
local transBtn = makeButton(settingsPage, "Aplicar transparencia")
local coordsBtn = makeButton(settingsPage, "Mostrar coordenadas: OFF")
local showHideBtn = makeButton(settingsPage, "Mostrar/Ocultar painel: RightShift")

local dragging = false
local dragStart
local startPos

title.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragging = true
		dragStart = input.Position
		startPos = main.Position
	end
end)

UIS.InputChanged:Connect(function(input)
	if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
		local delta = input.Position - dragStart
		main.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragging = false
	end
end)

UIS.InputBegan:Connect(function(input, gp)
	if gp then return end

	if input.KeyCode == Enum.KeyCode.RightShift then
		state.panelOpen = not state.panelOpen
		main.Visible = state.panelOpen
	end

	if state.infiniteJump and input.KeyCode == Enum.KeyCode.Space then
		local hum = getHumanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end)

walkApply.MouseButton1Click:Connect(function()
	local n = tonumber(walkBox.Text)
	if n then
		state.walkSpeed = math.clamp(n, 0, 500)
		if not state.frozen then
			applyWalkSpeed()
		end
		notify("Velocidade: " .. tostring(state.walkSpeed))
	end
end)

jumpApply.MouseButton1Click:Connect(function()
	local n = tonumber(jumpBox.Text)
	if n then
		state.jumpPower = math.clamp(n, 0, 500)
		if state.superJump and not state.frozen then
			applyJump()
		end
		notify("Pulo: " .. tostring(state.jumpPower))
	end
end)

flyApply.MouseButton1Click:Connect(function()
	local n = tonumber(flySpeedBox.Text)
	if n then
		state.flySpeed = math.clamp(n, 1, 500)
		notify("Fly speed: " .. tostring(state.flySpeed))
	end
end)

vehicleBoostApply.MouseButton1Click:Connect(function()
	local n = tonumber(vehicleBoostBox.Text)
	if n then
		state.vehicleBoostMultiplier = math.clamp(n, 1, 20)
		notify("Boost de veiculo: x" .. tostring(state.vehicleBoostMultiplier))
	end
end)

vehicleBoostBtn.MouseButton1Click:Connect(function()
	state.vehicleBoost = not state.vehicleBoost
	vehicleBoostBtn.Text = "Boost de veiculo: " .. (state.vehicleBoost and "ON" or "OFF")

	if not state.vehicleBoost then
		restoreAllVehicles()
	end
end)

noclipBtn.MouseButton1Click:Connect(function()
	state.noclip = not state.noclip
	noclipBtn.Text = "Noclip: " .. (state.noclip and "ON" or "OFF")
end)

flyBtn.MouseButton1Click:Connect(function()
	state.fly = not state.fly
	if state.fly then
		startFly()
	else
		stopFly()
	end
	flyBtn.Text = "Fly: " .. (state.fly and "ON" or "OFF")
end)

superJumpBtn.MouseButton1Click:Connect(function()
	state.superJump = not state.superJump
	if not state.frozen then
		applyJump()
	end
	superJumpBtn.Text = "Super Jump: " .. (state.superJump and "ON" or "OFF")
end)

infJumpBtn.MouseButton1Click:Connect(function()
	state.infiniteJump = not state.infiniteJump
	infJumpBtn.Text = "Infinite Jump: " .. (state.infiniteJump and "ON" or "OFF")
end)

invisBtn.MouseButton1Click:Connect(function()
	state.invisible = not state.invisible
	setInvisible(state.invisible)
	invisBtn.Text = "Invisibilidade: " .. (state.invisible and "ON" or "OFF")
end)

freezeBtn.MouseButton1Click:Connect(function()
	setFrozen(not state.frozen)
	freezeBtn.Text = "Freeze: " .. (state.frozen and "ON" or "OFF")
end)

resetCharBtn.MouseButton1Click:Connect(function()
	local hum = getHumanoid()
	if hum then
		hum.Health = 0
	end
end)

espBtn.MouseButton1Click:Connect(function()
	state.esp = not state.esp
	espBtn.Text = "ESP Highlight: " .. (state.esp and "ON" or "OFF")

	if state.esp or state.nameEsp then
		refreshESP()
	else
		removeAllESP()
	end
end)

nameEspBtn.MouseButton1Click:Connect(function()
	state.nameEsp = not state.nameEsp
	nameEspBtn.Text = "Nome + distancia: " .. (state.nameEsp and "ON" or "OFF")

	if state.esp or state.nameEsp then
		refreshESP()
	else
		removeAllESP()
	end
end)

redBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(255, 0, 0)) end)
whiteBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(255, 255, 255)) end)
blueBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(0, 120, 255)) end)
pinkBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(255, 80, 200)) end)
greenBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(0, 255, 120)) end)
yellowBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(255, 230, 0)) end)
purpleBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(160, 0, 255)) end)
cyanBtn.MouseButton1Click:Connect(function() setESPColor(Color3.fromRGB(0, 255, 255)) end)

objectNameBtn.MouseButton1Click:Connect(function()
	highlightObjectsByName(objectNameBox.Text or "")
end)

objYellowBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Amarelo, "Amarelo")
end)

objRedBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Vermelho, "Vermelho")
end)

objBlueBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Azul, "Azul")
end)

objGreenBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Verde, "Verde")
end)

objWhiteBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Branco, "Branco")
end)

objBlackBtn.MouseButton1Click:Connect(function()
	highlightPartsByColor(OBJECT_COLORS.Preto, "Preto")
end)

clearObjectBtn.MouseButton1Click:Connect(function()
	clearObjectHighlights()
	notify("Highlights de objetos limpos")
end)

scanItemsBtn.MouseButton1Click:Connect(function()
	scanMapItems()
end)

tpItemBtn.MouseButton1Click:Connect(function()
	teleportToSelectedItem()
end)

clearItemsBtn.MouseButton1Click:Connect(function()
	selectedScannedItem = nil
	updateSelectedItemLabel()
	clearItemHighlights()
	clearItemListButtons()
	scannedItems = {}
	notify("Lista e highlights de itens limpos")
end)

shieldBtn.MouseButton1Click:Connect(function()
	state.testShield = not state.testShield
	shieldBtn.Text = "Escudo local: " .. (state.testShield and "ON" or "OFF")

	local hum = getHumanoid()
	if state.testShield then
		hookGodMode(hum)
		if hum then
			hum.Health = hum.MaxHealth
		end
	else
		disconnectGod()
		if hum then
			pcall(function()
				hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
			end)
		end
	end
end)

healBtn.MouseButton1Click:Connect(function()
	state.autoHeal = not state.autoHeal
	healBtn.Text = "Auto Heal: " .. (state.autoHeal and "ON" or "OFF")
end)

staminaBtn.MouseButton1Click:Connect(function()
	state.restoreStamina = not state.restoreStamina
	staminaBtn.Text = "Restaurar stamina: " .. (state.restoreStamina and "ON" or "OFF")
end)

hungerBtn.MouseButton1Click:Connect(function()
	state.infiniteHunger = not state.infiniteHunger
	hungerBtn.Text = "Fome infinita: " .. (state.infiniteHunger and "ON" or "OFF")

	if state.infiniteHunger then
		forceResourceGroup(RESOURCE_NAME_SETS.hunger, 999999, true)
		notify("Fome infinita local ativada")
	else
		notify("Fome infinita local desativada")
	end
end)

collidirBtn.MouseButton1Click:Connect(function()
	state.collidir = not state.collidir
	collidirBtn.Text = "Colidir: " .. (state.collidir and "ON" or "OFF")
end)

tpBtn.MouseButton1Click:Connect(function()
	local n = tonumber(tpBox.Text)
	if n then
		state.tpDistance = math.clamp(n, -5000, 5000)
	end

	local root = getRoot()
	if root then
		root.CFrame = root.CFrame + root.CFrame.LookVector * state.tpDistance
	end
end)

clickTPBtn.MouseButton1Click:Connect(function()
	state.clickTP = not state.clickTP
	clickTPBtn.Text = "Click TP: " .. (state.clickTP and "ON" or "OFF")
end)

savePosBtn.MouseButton1Click:Connect(function()
	local root = getRoot()
	if root then
		state.savedCFrame = root.CFrame
		notify("Posicao salva")
	end
end)

loadPosBtn.MouseButton1Click:Connect(function()
	local root = getRoot()
	if root and state.savedCFrame then
		root.CFrame = state.savedCFrame
	end
end)

goToPlayerBtn.MouseButton1Click:Connect(function()
	local typed = string.lower(playerListBox.Text or "")
	if typed == "" then return end

	local target = nil
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local nameMatch = string.find(string.lower(plr.Name), typed, 1, true)
			local displayMatch = string.find(string.lower(plr.DisplayName), typed, 1, true)
			if nameMatch or displayMatch then
				target = plr
				break
			end
		end
	end

	if not target then
		notify("Jogador nao encontrado")
		return
	end

	local root = getRoot()
	local targetChar = target.Character
	local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")

	if root and targetRoot then
		root.CFrame = targetRoot.CFrame * CFrame.new(0, 0, 3)
		notify("Teleportado ate " .. target.Name)
	end
end)

fullbrightBtn.MouseButton1Click:Connect(function()
	state.fullbright = not state.fullbright
	fullbrightBtn.Text = "Fullbright: " .. (state.fullbright and "ON" or "OFF")
	applyLighting()
end)

noFogBtn.MouseButton1Click:Connect(function()
	state.noFog = not state.noFog
	noFogBtn.Text = "No Fog: " .. (state.noFog and "ON" or "OFF")
	applyLighting()
end)

brightnessBtn.MouseButton1Click:Connect(function()
	local n = tonumber(brightnessBox.Text)
	if n then
		state.brightness = math.clamp(n, 0, 20)
		applyLighting()
	end
end)

clockBtn.MouseButton1Click:Connect(function()
	local n = tonumber(clockBox.Text)
	if n then
		state.clockTime = math.clamp(n, 0, 24)
		applyLighting()
	end
end)

fovBtn.MouseButton1Click:Connect(function()
	local n = tonumber(fovBox.Text)
	if n then
		state.fov = math.clamp(n, 40, 120)
		applyLighting()
	end
end)

zoomBtn.MouseButton1Click:Connect(function()
	local n = tonumber(zoomBox.Text)
	if n then
		state.cameraZoom = math.clamp(n, 1, 1000)
		applyLighting()
	end
end)

transBtn.MouseButton1Click:Connect(function()
	local n = tonumber(transBox.Text)
	if n then
		state.panelTransparency = math.clamp(n, 0, 1)
		main.BackgroundTransparency = state.panelTransparency
	end
end)

coordsBtn.MouseButton1Click:Connect(function()
	state.showCoords = not state.showCoords
	coordsBtn.Text = "Mostrar coordenadas: " .. (state.showCoords and "ON" or "OFF")
	if not state.showCoords then
		coordLabel.Text = ""
	end
end)

mouse.Button1Down:Connect(function()
	if not state.clickTP then return end

	local root = getRoot()
	if root and mouse.Hit then
		root.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0))
	end
end)

Players.PlayerAdded:Connect(function(plr)
	plr.CharacterAdded:Connect(function()
		task.wait(1)
		if state.esp or state.nameEsp then
			buildESP(plr)
		end
	end)
end)

Players.PlayerRemoving:Connect(function(plr)
	clearESP(plr)
end)

for _, plr in ipairs(Players:GetPlayers()) do
	if plr ~= player then
		plr.CharacterAdded:Connect(function()
			task.wait(1)
			if state.esp or state.nameEsp then
				buildESP(plr)
			end
		end)
	end
end

RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	if not char then return end

	if state.noclip then
		for _, obj in ipairs(char:GetDescendants()) do
			if obj:IsA("BasePart") then
				obj.CanCollide = false
			end
		end
	end

	if state.fly and flyBV and flyBG then
		local dir = Vector3.zero
		local camCF = camera.CFrame

		if UIS:IsKeyDown(Enum.KeyCode.W) then dir += camCF.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= camCF.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= camCF.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.D) then dir += camCF.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
		if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.new(0, 1, 0) end

		if dir.Magnitude > 0 then
			flyBV.Velocity = dir.Unit * state.flySpeed
		else
			flyBV.Velocity = Vector3.zero
		end

		flyBG.CFrame = camCF
	end

	local hum = getHumanoid()
	if hum then
		if not state.frozen and hum.WalkSpeed ~= state.walkSpeed then
			hum.WalkSpeed = state.walkSpeed
		end

		if state.superJump and not state.frozen then
			hum.UseJumpPower = true
			hum.JumpPower = state.jumpPower
		end

		if state.autoHeal and hum.Health < hum.MaxHealth then
			hum.Health = math.min(hum.MaxHealth, hum.Health + 1.5)
		end
	end

	if state.restoreStamina then
		forceResourceGroup(RESOURCE_NAME_SETS.stamina, 999999, true)
	end

	if state.infiniteHunger then
		forceResourceGroup(RESOURCE_NAME_SETS.hunger, 999999, true)
	end

	if state.collidir then
		local root = getRoot()
		if root then
			spinAngle += dt * 25
			local pos = root.Position
			root.CFrame = CFrame.new(pos) * CFrame.Angles(0, spinAngle, 0)
		end
	end

	if state.vehicleBoost then
		local seat = getCurrentSeat()
		if seat then
			local model = seat:FindFirstAncestorOfClass("Model") or seat.Parent
			if model then
				boostVehicleModel(model)
			end
		else
			restoreAllVehicles()
		end
	else
		restoreAllVehicles()
	end

	for plr, data in pairs(espCache) do
		local targetChar = plr.Character
		local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
		local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
		local myRoot = getRoot()

		local valid = targetRoot and targetHum and myRoot and targetHum.Health > 0
		if valid then
			local dist = (myRoot.Position - targetRoot.Position).Magnitude

			if data.highlight then
				data.highlight.Enabled = state.esp
			end

			if data.billboard then
				data.billboard.Enabled = state.nameEsp
			end

			if data.label then
				data.label.Text = plr.Name .. " [" .. math.floor(dist) .. "m]"
			end
		else
			if data.highlight then data.highlight.Enabled = false end
			if data.billboard then data.billboard.Enabled = false end
		end
	end

	if state.showCoords then
		local root = getRoot()
		if root then
			local p = root.Position
			coordLabel.Text = string.format("X: %.1f  Y: %.1f  Z: %.1f", p.X, p.Y, p.Z)
		end
	end
end)

player.CharacterAdded:Connect(function()
	clearInvisibleCache()
	task.wait(1)

	local hum = getHumanoid()

	applyWalkSpeed()
	applyJump()
	applyLighting()

	if state.testShield then
		hookGodMode(hum)
		if hum then
			hum.Health = hum.MaxHealth
		end
	end

	if state.invisible then
		setInvisible(true)
	end

	if state.fly then
		stopFly()
		startFly()
	end

	if state.frozen then
		setFrozen(true)
	end

	if state.esp or state.nameEsp then
		refreshESP()
	end
end)

applyLighting()
updateSelectedItemLabel()
notify("Painel Sterlove carregado")
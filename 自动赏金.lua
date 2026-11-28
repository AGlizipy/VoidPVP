-- ==================== Blox Fruits 自动猎赏 ====================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()

-- ==================== 脚本名（面板标题 / 启动日志都用这一个，改名字只改这里） ====================
local SCRIPT_NAME = "Void auto bounty"

-- ==================== 配置 (自动保存/读取) ====================
local CONFIG_FILE = "BF_AutoBounty_Config.json"
local CONFIG_KEYS = {
	"Hunt_Auto", "Hunt_AutoRun", "Hunt_AutoSelect", "Hunt_StartWait",
	"Hunt_UseLevel", "Hunt_MinLevel", "Hunt_AllowUnknown",
	"Hunt_NoSafe", "Hunt_NoArena", "Hunt_NoMarineAlly", "Hunt_MaxDist",
	"Hunt_FlySpeed", "Hunt_StopDist",
	"Hunt_AutoSoru", "Hunt_SoruInterval",
	"Hunt_AutoSkill", "Hunt_SkillInterval",
	"Hunt_AutoHop", "Hunt_HopInterval",
	"Hunt_HopIfEmpty", "Hunt_EmptyWait", "Hunt_Team", "Hunt_HopWaitCombat", "Hunt_HopCombatWait",
	"G_ServerRegion", "G_HopPlayerRange", "G_HopBountyRange",
	"Hunt_AutoAttack", "Hunt_AutoEquip", "Hunt_Weapons",
	"Hunt_SkillAim", "Hunt_SoruAim", "Hunt_RotateWeapon",
	"Hunt_AutoFlee", "Hunt_FleeHP", "Hunt_FleeHeight", "Hunt_FleeRecover", "Hunt_AutoStand",
	"Hunt_HopSkyUp", "Hunt_HopSkyHeight", "Hunt_KillHop", "Hunt_KillHopCount", "Hunt_NoKilledEnough",
	"G_FastAttack", "G_FastAttackMode", "G_AttackMobs", "G_AttackPlayers",
	"Hunt_AutoSave", "G_Language",
}
local WEAPON_TYPE_NAMES = { "果实", "拳法", "剑", "枪" }
-- 每种武器类型的技能键（BF 实际：剑/枪 2 个，拳法 3 个，果实 5 个）
local TYPE_SKILL_KEYS = {
	["拳法"] = { "Z", "X", "C" },
	["剑"] = { "Z", "X" },
	["枪"] = { "Z", "X" },
	["果实"] = { "Z", "X", "C", "V", "F" },
}
local hasFileAPI = (writefile ~= nil and readfile ~= nil and isfile ~= nil)

local function configToTable()
	local t = {}
	for _, k in ipairs(CONFIG_KEYS) do t[k] = _G[k] end
	t.Hunt_TypeSkills = {}
	for _, tn in ipairs(WEAPON_TYPE_NAMES) do
		t.Hunt_TypeSkills[tn] = {}
		for _, k in ipairs(TYPE_SKILL_KEYS[tn]) do
			t.Hunt_TypeSkills[tn][k] = _G.Hunt_TypeSkills[tn][k] ~= false
		end
	end
	t.Hunt_Weapons = {}
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		t.Hunt_Weapons[n] = _G.Hunt_Weapons[n] == true
	end
	return t
end

-- 序列化成字符串用于比对，键顺序固定，避免误判「有变化」
local function serializeConfig()
	local parts = {}
	for _, k in ipairs(CONFIG_KEYS) do
		table.insert(parts, k .. "=" .. tostring(_G[k]))
	end
	for _, tn in ipairs(WEAPON_TYPE_NAMES) do
		for _, k in ipairs(TYPE_SKILL_KEYS[tn]) do
			table.insert(parts, "Sk" .. tn .. k .. "=" .. tostring(_G.Hunt_TypeSkills[tn][k]))
		end
	end
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		table.insert(parts, "Weapon" .. n .. "=" .. tostring(_G.Hunt_Weapons[n]))
	end
	return table.concat(parts, "|")
end

local function saveConfig()
	if not hasFileAPI then return false end
	local ok = pcall(function()
		writefile(CONFIG_FILE, HttpService:JSONEncode(configToTable()))
	end)
	return ok
end

local function loadConfig()
	if not hasFileAPI then return false end
	local raw
	local ok = pcall(function()
		if isfile(CONFIG_FILE) then raw = readfile(CONFIG_FILE) end
	end)
	if not ok or not raw or raw == "" then return false end

	local data
	ok = pcall(function() data = HttpService:JSONDecode(raw) end)
	if not ok or type(data) ~= "table" then return false end

	for _, k in ipairs(CONFIG_KEYS) do
		if data[k] ~= nil then _G[k] = data[k] end
	end
	if type(data.Hunt_TypeSkills) == "table" then
		for _, tn in ipairs(WEAPON_TYPE_NAMES) do
			local saved = data.Hunt_TypeSkills[tn]
			if type(saved) == "table" then
				for _, k in ipairs(TYPE_SKILL_KEYS[tn]) do
					_G.Hunt_TypeSkills[tn][k] = saved[k] ~= false
				end
			end
		end
	end
	if type(data.Hunt_Weapons) == "table" then
		for _, n in ipairs(WEAPON_TYPE_NAMES) do
			_G.Hunt_Weapons[n] = data.Hunt_Weapons[n] == true
		end
	end
	return true
end

-- ==================== 状态（默认值） ====================
_G.Hunt_Auto = true   -- 自动猎赏：默认开；关掉后会写进存档，下次加载仍然保持关闭
_G.Hunt_StartWait = 8 -- 进服务器后等待多少秒才开始猎赏（等地图/玩家列表加载完）
_G.Hunt_AutoSelect = true
_G.Hunt_Target = nil
_G.Hunt_UseLevel = true
_G.Hunt_MinLevel = 2100
_G.Hunt_AllowUnknown = true
_G.Hunt_NoSafe = true
_G.Hunt_NoArena = true -- 排除在竞技场(Colosseum)里的人
_G.Hunt_NoPvp = true -- 强制只猎开了战斗模式(PvP)的玩家，不写入存档
_G.Hunt_NoMarineAlly = true -- 排除海军盟友（自己是海军时，不打其他海军）
_G.Hunt_MaxDist = 10000    -- 目标距离超过这个值就自动换下一个玩家
_G.Hunt_FlySpeed = 170
_G.Hunt_StopDist = 6
_G.Hunt_AutoSoru = true
_G.Hunt_SoruInterval = 13
_G.Hunt_AutoSkill = true
_G.Hunt_SkillInterval = 1
-- 每种武器类型的技能开关（默认按 BF 实际技能数全开）
_G.Hunt_TypeSkills = {
	["拳法"] = { Z = true, X = true, C = true },
	["剑"] = { Z = true, X = true },
	["枪"] = { Z = true, X = true },
	["果实"] = { Z = true, X = true, C = true, V = true, F = true },
}
_G.Hunt_AutoHop = true
_G.Hunt_HopInterval = 300
_G.Hunt_HopIfEmpty = true  -- 服务器里没有开战斗模式的人就跳服
_G.Hunt_EmptyWait = 15     -- 上述情况要持续多少秒才真的跳
_G.Hunt_HopWaitCombat = true -- 自动跳服前先等这场战斗打完（关掉=到点就跳）
_G.Hunt_HopCombatWait = 60 -- 上述等待最多持续多少秒（战斗迟迟不结束就照跳，避免永远不换服）
_G.Hunt_Team = "不切换"     -- 阵营：不切换 / 海盗 / 海军（换服后自动选）
_G.Hunt_AutoAttack = true
_G.Hunt_AutoEquip = true  -- 自动装备（手上没东西时自动装一个，保证能放技能）
_G.Hunt_Weapons = { ["果实"] = true, ["拳法"] = true, ["剑"] = true, ["枪"] = true } -- 允许自动切换的武器类型（可多选，全关=随便）
-- 自瞄（只瞄准锁定的那个玩家）
_G.Hunt_SkillAim = true    -- 技能自瞄
_G.Hunt_SoruAim = true     -- 瞬步自瞄
_G.Hunt_RotateWeapon = true -- 技能放完自动换下一把武器
-- 低血逃生
_G.Hunt_AutoFlee = true    -- 血量过低自动往天上飞
_G.Hunt_FleeHP = 30        -- 触发血量 (%)
_G.Hunt_FleeHeight = 3500  -- 逃生上升高度 (米)
_G.Hunt_FleeRecover = 100  -- 恢复到该血量 (%) 才结束逃生并继续猎赏
_G.Hunt_FleeMaxTime = 30   -- 逃生最多持续多少秒（到时间且血量高于触发线就强制恢复猎赏，防止一直挂在天上）
_G.Hunt_AutoStand = true   -- 坐在椅子/座位上时自动站起来（站起来会顺带跳一下）
_G.Hunt_HopSkyUp = true         -- 准备跳服时先飞到天上等（躲开战斗，等这场架打完再跳）
_G.Hunt_HopSkyHeight = 3500     -- 上述跳服前上升的高度 (米)
_G.Hunt_KillHop = true          -- 同一个玩家打死 N 次就自动换服
_G.Hunt_KillHopCount = 3        -- 上述次数 N
_G.Hunt_NoKilledEnough = true   -- 过滤掉本服务器里已经被我们打死 N 次的人
-- ===== 运行时状态复位：每次加载（包括执行器自动执行重跑）都清一遍 =====
-- 不清的话会继承上一份脚本残留的状态，典型症状就是「换服后一直放不出技能」（Hunt_Fleeing 卡在 true）
_G.Hunt_Fleeing = false          -- 逃生中
_G.Hunt_HopSkyTimer = false      -- 定时跳服 -> 在天上等待中
_G.Hunt_HopSkyEmpty = false      -- 空服跳服 -> 在天上等待中
_G.Hunt_ForceHop = false         -- 「立即跳服务器」请求
_G.Hunt_HopTimer = nil           -- 跳服计时
_G.Hunt_RotateIndex = 1          -- 武器轮换进度
pcall(function() getgenv().IsServerHopping = false end) -- 跳服进行中标记
-- 以下几项「全程开启」：每次加载强制打开，且不写入存档，不受任何开关联动
_G.Hunt_AutoHaki = true   -- 自动武装色 (Buso)
_G.Hunt_AutoKen = true    -- 自动见闻色 (Ken)
_G.Hunt_AutoV3 = true     -- 自动种族 V3
_G.Hunt_AutoV4 = true     -- 自动种族 V4
_G.Hunt_AutoRun = true    -- 自动执行脚本（一键全开）：默认开，换服重跑后自动继续猎赏
_G.Hunt_AutoSave = true   -- 自动保存配置

-- 杀戮光环 / 快速攻击：默认关，不再每次加载强制打开；在「杀戮光环」页自行开启，状态存进存档
-- （必须写在 loadConfig 之前，否则会把存档里你开启的状态覆盖掉）
_G.G_FastAttack = false
_G.G_FastAttackMode = "模式2(部分账号失效用)"
_G.G_AttackMobs = true
_G.G_AttackPlayers = true

-- ==================== 面板语言（单独存一个文件） ====================
-- 语言单独落一个文件，读取优先级最高：换服重跑后不会因为配置存档里这一项缺失/是旧值
-- 而变回中文（配置存档仍然会存一份，两边都留着）
local LANG_FILE = "VoidHubLang.file"
local function readLangFile()
	if not (isfile and readfile) then return nil end
	local ok, v = pcall(function() return isfile(LANG_FILE) and readfile(LANG_FILE) end)
	if ok and (v == "English" or v == "中文") then return v end
	return nil
end
local function writeLangFile(v)
	if not writefile then return false end
	return (pcall(function() writefile(LANG_FILE, v) end))
end

local savedLang = readLangFile()
_G.G_Language = savedLang or _G.G_Language or "中文"

-- 读取上次保存的配置（覆盖默认值）
local configLoaded = loadConfig()

-- 语言以语言文件为准（放在存档之后，避免存档里的旧值把它拉回中文）
if savedLang then _G.G_Language = savedLang end

-- 「自动攻击」：按要求保持开启，存档里是关的也拉回来（之后由「强制项保活」循环兜住）
-- 「自动猎赏」不再强制开启：以存档 / 你的手动开关为准
_G.Hunt_AutoAttack = true

local lastSavedSnap = serializeConfig()
-- 自动保存循环：每 2 秒检查一次，有变化才写盘
task.spawn(function()
	while task.wait(2) do
		if _G.Hunt_AutoSave and hasFileAPI then
			local snap = serializeConfig()
			if snap ~= lastSavedSnap then
				if saveConfig() then lastSavedSnap = snap end
			end
		end
	end
end)

-- ==================== 跳服设置 (1:1 移植自 WindUI) ====================
_G.G_ServerRegion = _G.G_ServerRegion or "Singapore"
_G.G_HopPlayerRange = _G.G_HopPlayerRange or "1-12"
_G.G_HopBountyRange = _G.G_HopBountyRange or "大于3m"
_G.G_HopMinPlayers = _G.G_HopMinPlayers or 1
_G.G_HopMaxPlayers = _G.G_HopMaxPlayers or 12
_G.G_HopMinBounty = _G.G_HopMinBounty or 3000001
_G.G_HopMaxBounty = _G.G_HopMaxBounty or 999999999

local function FormatNumber(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	local left, num, right = s:match("^([^%d]*%d)(%d*)(.-)$")
	return left .. (num:reverse():gsub("(%d%d%d)", "%1,"):reverse()) .. right
end

local function ApplyPlayerRange(label)
	_G.G_HopPlayerRange = label
	local minPlayers, maxPlayers = label:match("(%d+)%-(%d+)")
	if minPlayers and maxPlayers then
		_G.G_HopMinPlayers = tonumber(minPlayers)
		_G.G_HopMaxPlayers = tonumber(maxPlayers)
		return
	end
	_G.G_HopMinPlayers = 1
	_G.G_HopMaxPlayers = 12
end

local function ApplyBountyRange(label)
	_G.G_HopBountyRange = label
	local minOnly = label:match("大于([%d%.]+[Mm]?)")
	if minOnly then
		local num, unit = minOnly:match("([%d%.]+)([Mm]?)")
		local value = tonumber(num) or 0
		if unit and unit:lower() == "m" then value = value * 1000000 end
		_G.G_HopMinBounty = value + 1
		_G.G_HopMaxBounty = 999999999
		return
	end
	_G.G_HopMinBounty = 0
	_G.G_HopMaxBounty = 999999999
end

-- 服务器条目文本 -> 信息表（格式: Region: xxx - Players: 3/12 Bounty: 1,234,567）
local function ParseServerInfo(text)
	if type(text) ~= "string" or text == "" then return nil end
	local region = text:match("Region:%s*(.-)%s*%-%s*Players:")
	local cur, max = text:match("Players:%s*(%d+)%s*/%s*(%d+)")
	local bt = text:match("Bounty:%s*([%d,]+)")
	if not cur or not max or not bt then return nil end
	local bounty = tonumber((bt:gsub(",", "")))
	if not bounty then return nil end
	return { Region = region or "Unknown", Players = tonumber(cur), MaxPlayers = tonumber(max), Bounty = bounty }
end

local function IsServerAllowed(info)
	if not info then return false end
	-- 满人的服务器不加：进去要么进不去、要么被弹回大厅，白等一轮
	if info.MaxPlayers and info.Players >= info.MaxPlayers then return false end
	if info.Players < _G.G_HopMinPlayers or info.Players > _G.G_HopMaxPlayers then return false end
	if info.Bounty < _G.G_HopMinBounty or info.Bounty > _G.G_HopMaxBounty then return false end
	return true
end

ApplyPlayerRange(_G.G_HopPlayerRange)
ApplyBountyRange(_G.G_HopBountyRange)

-- ==================== 换服后自动重跑脚本 (queue_on_teleport) ====================
-- 跳服前把「传送完成后重新加载本脚本」排进执行器的传送队列，换服后执行器会自动执行一遍，
-- 这样换服后不需要手动重新注入脚本。开关状态存在 AutoBounty.file 里（内容 "true"/"false"）。
-- 注意：队列里加载的是下面这些地址上的脚本，所以本地改完必须同步更新到这些地址，
--       否则换服后跑起来的还是旧版。
local SCRIPT_URLS = {
	"https://raw.githubusercontent.com/kismiletest/-/refs/heads/main/bestautobounty",
	"https://cdn.jsdelivr.net/gh/kismiletest/-@main/bestautobounty",
}
local AUTOEXEC_FILE = "AutoBounty.file"

local queue_on_teleport = queue_on_teleport
	or queueonteleport
	or (syn and syn.queue_on_teleport)
	or (fluxus and fluxus.queue_on_teleport)

if isfile and isfile(AUTOEXEC_FILE) then
	local success, content = pcall(function() return readfile(AUTOEXEC_FILE) end)
	_G.AutoExecute = (success and content == "true")
else
	_G.AutoExecute = true
	-- 首次运行要把它落盘：排队里的那句判断读的就是这个文件，没文件的话换了服不会重跑
	if writefile then pcall(function() writefile(AUTOEXEC_FILE, "true") end) end
end

-- 把地址表写成 Lua 字面量，塞进排队脚本里（多地址兜底：raw 抓不到就换 jsDelivr）
local function luaStringList(t)
	local parts = {}
	for _, u in ipairs(t) do parts[#parts + 1] = '"' .. u .. '"' end
	return "{" .. table.concat(parts, ", ") .. "}"
end

-- 传送后执行的内容：抓取脚本 -> 纠正脚本名 -> 重新加载
-- 抓不到就 warn 出来，方便排查（否则会静默没反应）
local ScriptLoadstring = [[local NAME = "]] .. SCRIPT_NAME .. [["
local ok, err = pcall(function()
	if isfile and isfile("AutoBounty.file") and readfile("AutoBounty.file") ~= "true" then
		warn("[猎赏] 换服后自动重跑是关的（AutoBounty.file 不是 true）")
		return
	end
	local urls = ]] .. luaStringList(SCRIPT_URLS) .. [[
	local lastErr
	for _, u in ipairs(urls) do
		local got, src = pcall(function() return game:HttpGet(u) end)
		if got and src and src ~= "" then
			-- 线上那份可能是旧名字：把脚本名/面板标题强行改成 NAME，保证换服后名字不变
			src = src:gsub("local SCRIPT_NAME%s*=%s*\"[^\"]*\"", "local SCRIPT_NAME = \"" .. NAME .. "\"")
			src = src:gsub("(CreateWindow%s*%(%s*{%s*Title%s*=%s*)\"[^\"]*\"", "%1\"" .. NAME .. "\"")
			src = src:gsub("自动猎赏 已加载", NAME .. " 已加载")
			print("[猎赏] 传送完成，正在重新加载脚本: " .. u)
			loadstring(src)()
			return
		end
		lastErr = src
	end
	error("所有地址都加载失败，最后一个错误: " .. tostring(lastErr))
end)
if not ok then
	warn("[猎赏] 传送后自动重跑失败: " .. tostring(err) .. "（检查脚本地址是否可访问、是否已更新）")
end]]

-- 跳服前调用：把「传送后自动重跑脚本」排进队列
-- 注意：有的执行器是「累加」而不是「替换」，同一个会话里排队多次，传送后就会把脚本跑好几次
--（表现为同时出现 2 个面板 / 两套循环），所以这里保证一次会话只排一次
local autoReloadQueued = false
local function queueAutoReload()
	if autoReloadQueued then return end -- 已经排过了：不重复排，避免传送后执行多次
	if _G.AutoExecute ~= true then
		print("[猎赏] 换服后自动重跑: 关（AutoBounty.file 内容不是 true）")
		return
	end
	if type(queue_on_teleport) ~= "function" then
		warn("[猎赏] 当前执行器不支持 queue_on_teleport -> 换服后需手动重新注入（或把脚本放进执行器 autoexec 文件夹）")
		return
	end
	local ok, err = pcall(queue_on_teleport, ScriptLoadstring)
	if ok then
		autoReloadQueued = true
		print("[猎赏] 已排队 -> 传送完成后自动重新加载脚本（本次会话只排一次，不会跑两遍）")
	else
		warn("[猎赏] 排队自动重跑失败: " .. tostring(err))
	end
end

-- 重进当前服务器（WindUI「重进服务器」按钮同款）
local function rejoinServer()
	queueAutoReload()
	local args = {
		"teleport",
		game.JobId
	}
	local ok = pcall(function()
		ReplicatedStorage:WaitForChild("__ServerBrowser"):InvokeServer(unpack(args))
	end)
	print(ok and "[猎赏] 已请求重进当前服务器" or "[猎赏] 重进失败")
	return ok
end

-- ==================== 移除岩浆 / 水上行走 (移植自 WindUI) ====================
-- 这两个「全程开启」：每次加载强制打开，且不写入存档，不受任何开关联动
_G.G_RemoveLava = true
_G.G_WalkOnWater = true

local function CheckAndDestroyLava(v)
	if not v then return end
	local name = v.Name
	if name == "Lava" then
		pcall(function() v:Destroy() end)
	elseif name == "LavaParts" then
		local parent = v.Parent
		if parent then
			local pName = parent.Name
			if pName == "CircleIsland" or pName == "GhostShipInterior" then
				local grandParent = parent.Parent
				if grandParent and grandParent.Name == "Map" then
					pcall(function() v:Destroy() end)
				end
			end
		end
	end
end

-- 一次性扫描，把岩浆清掉（客户端本地，需重进恢复）
-- 放到 task.spawn 里分片执行，避免开局卡住主线程导致界面出不来
local function StartRemoveLava()
	task.spawn(function()
		pcall(function()
			local count = 0
			for _, v in pairs(Workspace:GetDescendants()) do
				CheckAndDestroyLava(v)
				count = count + 1
				if count % 500 == 0 then task.wait() end
			end
			for _, v in pairs(ReplicatedStorage:GetDescendants()) do
				CheckAndDestroyLava(v)
				count = count + 1
				if count % 500 == 0 then task.wait() end
			end
		end)
		print("[猎赏] 已移除岩浆 (需重进恢复)")
	end)
end

-- 水上行走：把海平面拉高，人就能在水上跑
local walkOnWaterRunning = false
local function StartWalkOnWater()
	if walkOnWaterRunning then return end
	walkOnWaterRunning = true
	task.spawn(function()
		while task.wait(0.2) do
			if not _G.G_WalkOnWater then break end
			pcall(function()
				local waterBase = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("WaterBase-Plane")
				if waterBase then
					waterBase.Size = Vector3.new(1000, 112, 1000)
				end
			end)
		end
		walkOnWaterRunning = false
	end)
end

local function StopWalkOnWater()
	_G.G_WalkOnWater = false
	pcall(function()
		local waterBase = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("WaterBase-Plane")
		if waterBase then
			waterBase.Size = Vector3.new(1000, 80, 1000)
		end
	end)
end

-- 加载即生效
StartRemoveLava()
StartWalkOnWater()

-- ==================== 减画质 (移植自 WindUI) ====================
-- 「全程开启」：每次加载强制应用，不写入存档
_G.G_LowGraphics = true

local function ApplyLowGraphicsTo(obj)
	if obj:IsA("Part") or obj:IsA("Union") or obj:IsA("CornerWedgePart") or obj:IsA("TrussPart") then
		obj.Material = "Plastic"
		obj.Reflectance = 0
	elseif obj:IsA("Decal") or obj:IsA("Texture") then
		obj.Transparency = 1
	elseif obj:IsA("ParticleEmitter") or obj:IsA("Trail") then
		obj.Lifetime = NumberRange.new(0)
	elseif obj:IsA("Explosion") then
		obj.BlastPressure = 1
		obj.BlastRadius = 1
	elseif obj:IsA("Fire") or obj:IsA("SpotLight") or obj:IsA("Smoke") then
		obj.Enabled = false
	end
end

-- 同样分片执行，开局不卡主线程
local function ApplyLowGraphics()
	task.spawn(function()
		pcall(function()
			local count = 0
			for _, descendant in pairs(game:GetDescendants()) do
				ApplyLowGraphicsTo(descendant)
				count = count + 1
				if count % 500 == 0 then task.wait() end
			end
		end)
		print("[猎赏] 减画质: 已完成全图处理")
	end)
end

ApplyLowGraphics()
-- 保持开启：新加载进来的物件也一起压
Workspace.DescendantAdded:Connect(function(obj)
	if _G.G_LowGraphics then
		pcall(ApplyLowGraphicsTo, obj)
	end
end)

-- ==================== Anti-AFK (防挂机被踢) ====================
-- 全程开启：收到 Idled（约 20 分钟无输入）就模拟一次鼠标点击，重置挂机计时
pcall(function()
	local VirtualUser = game:GetService("VirtualUser")
	LocalPlayer.Idled:Connect(function()
		pcall(function()
			VirtualUser:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
			task.wait(1)
			VirtualUser:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
		end)
		print("[猎赏] Anti-AFK: 已模拟鼠标输入，避免被踢出")
	end)
end)

-- ==================== 坐在椅子上自动站起 ====================
-- 坐下时人物不能移动/放技能，挂机会卡在原地。检测到 Humanoid.Sit 就强制站起来并跳一下。
task.spawn(function()
	while task.wait(0.5) do
		if _G.Hunt_AutoStand then
			local char = LocalPlayer.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and hum.Sit then
				local ok = pcall(function()
					hum.Sit = false -- 站起来（离开座位）
					hum.Jump = true -- 顺带跳一下，避免刚站起来又坐回去
				end)
				if ok then
					-- 再用键盘补一次跳跃，部分情况 Jump 属性不生效
					pcall(function()
						VirtualInputManager:SendKeyEvent(true, "Space", false, game)
						task.wait(0.05)
						VirtualInputManager:SendKeyEvent(false, "Space", false, game)
					end)
					print("[猎赏] 检测到坐在椅子上 -> 已自动站起")
				end
			end
		end
	end
end)

-- ==================== 杀戮光环 / 快速攻击 (移植自 WindUI) ====================
-- 开关值在文件顶部默认区声明（默认关），这里不再重复赋值，避免覆盖存档里你手动开启的状态

local AURA_RANGE = 5000 -- WindUI Settings.Range

local function modelAlive(model)
	if not model then return false end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid and humanoid.Health and humanoid.Health > 0
end

local function GetRandomValidPart(target)
	if not target then return nil end
	local hrp = target:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local parts = { target:FindFirstChild("Head"), target:FindFirstChild("UpperTorso"), target:FindFirstChild("LowerTorso"), target:FindFirstChild("Torso"), hrp }
	local validParts = {}
	for _, p in ipairs(parts) do
		if p and p:IsA("BasePart") then table.insert(validParts, p) end
	end
	if #validParts > 0 then return validParts[math.random(1, #validParts)] end
	return hrp
end

local M1_State = { consecutiveFailures = 0, maxConsecutiveFailures = 5, Remotes = nil, Net = nil, RegisterAttack = nil, RegisterHit = nil, Enemies = nil }

local function M1_CheckAndGetCoreComponents()
	if M1_State.Remotes and M1_State.Net and M1_State.RegisterAttack and M1_State.RegisterHit and M1_State.Enemies then
		return M1_State.Remotes, M1_State.Net, M1_State.RegisterAttack, M1_State.RegisterHit, M1_State.Enemies
	end
	local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local Modules = ReplicatedStorage:FindFirstChild("Modules")
	local Net = Modules and Modules:FindFirstChild("Net")
	local RegisterAttack = Net and (Net:FindFirstChild("RE/RegisterAttack") or Net:FindFirstChild("RegisterAttack"))
	local RegisterHit = Net and (Net:FindFirstChild("RE/RegisterHit") or Net:FindFirstChild("RegisterHit"))
	local Enemies = Workspace:FindFirstChild("Enemies") or Workspace:FindFirstChild("NPCs")
	if Remotes and Modules and Net and RegisterAttack and RegisterHit and Enemies then
		M1_State.Remotes = Remotes
		M1_State.Net = Net
		M1_State.RegisterAttack = RegisterAttack
		M1_State.RegisterHit = RegisterHit
		M1_State.Enemies = Enemies
		return Remotes, Net, RegisterAttack, RegisterHit, Enemies
	end
	return nil, nil, nil, nil, nil
end

local function M1_ProcessEnemies(OthersEnemies, Folder)
	if not Folder or not _G.G_AttackMobs then return nil end
	local BasePart = nil
	local myPos = LocalPlayer.Character and LocalPlayer.Character.PrimaryPart and LocalPlayer.Character.PrimaryPart.Position
	if not myPos then return nil end
	for _, Enemy in ipairs(Folder:GetChildren()) do
		if Enemy == LocalPlayer.Character or not modelAlive(Enemy) then continue end
		local enemyRoot = Enemy:FindFirstChild("HumanoidRootPart")
		if not enemyRoot then continue end
		if (enemyRoot.Position - myPos).Magnitude < 500 then
			local foundPart = GetRandomValidPart(Enemy)
			if foundPart then
				table.insert(OthersEnemies, { Enemy, foundPart })
				BasePart = foundPart
			end
		end
	end
	return BasePart
end

local function M1_ProcessRealPlayers(OthersEnemies)
	if not _G.G_AttackPlayers then return nil end
	local BasePart = nil
	local myPos = LocalPlayer.Character and LocalPlayer.Character.PrimaryPart and LocalPlayer.Character.PrimaryPart.Position
	if not myPos then return nil end
	for _, OtherPlayer in ipairs(Players:GetPlayers()) do
		if OtherPlayer == LocalPlayer then continue end
		local OtherChar = OtherPlayer.Character
		if not modelAlive(OtherChar) then continue end
		local foundPart = GetRandomValidPart(OtherChar)
		if foundPart and LocalPlayer:DistanceFromCharacter(foundPart.Position) < 500 then
			table.insert(OthersEnemies, { OtherChar, foundPart })
			BasePart = foundPart
		end
	end
	return BasePart
end

local function M1_Attack(BasePart, OthersEnemies)
	local _, _, temp_RegisterAttack, temp_RegisterHit = M1_CheckAndGetCoreComponents()
	if not (BasePart and OthersEnemies and #OthersEnemies > 0 and temp_RegisterAttack and temp_RegisterHit) then
		M1_State.consecutiveFailures = M1_State.consecutiveFailures + 1
		if M1_State.consecutiveFailures >= M1_State.maxConsecutiveFailures then
			M1_State.Remotes = nil
			M1_State.Net = nil
			M1_State.RegisterAttack = nil
			M1_State.RegisterHit = nil
			M1_State.Enemies = nil
			M1_State.consecutiveFailures = 0
		end
		return
	end
	M1_State.consecutiveFailures = 0
	local success = pcall(function()
		temp_RegisterAttack:FireServer(0.1)
		temp_RegisterHit:FireServer(BasePart, OthersEnemies)
	end)
	if not success then
		M1_State.RegisterAttack = nil
		M1_State.RegisterHit = nil
	end
end

local function PerformAttackMode1()
	local _, _, _, _, Enemies = M1_CheckAndGetCoreComponents()
	if not Enemies then
		M1_State.Enemies = nil
		return
	end
	local OthersEnemies = {}
	local Part1 = M1_ProcessEnemies(OthersEnemies, Enemies)
	local Part2 = M1_ProcessRealPlayers(OthersEnemies)
	if #OthersEnemies > 0 then M1_Attack(Part1 or Part2, OthersEnemies) end
end

-- 带 Id 属性的 RemoteEvent（模式2 的加密通道用）
local AuraRemote = { Found = nil, Id = nil }

local function scanAuraRemote(child)
	if child:IsA("RemoteEvent") and child:GetAttribute("Id") then
		AuraRemote.Id = child:GetAttribute("Id")
		AuraRemote.Found = child
	end
end

task.spawn(function()
	local folders = {
		ReplicatedStorage:FindFirstChild("Util"),
		ReplicatedStorage:FindFirstChild("Common"),
		ReplicatedStorage:FindFirstChild("Remotes"),
		ReplicatedStorage:FindFirstChild("Assets"),
		ReplicatedStorage:FindFirstChild("FX"),
	}
	for _, folder in ipairs(folders) do
		if folder then
			for _, child in ipairs(folder:GetChildren()) do scanAuraRemote(child) end
			folder.ChildAdded:Connect(scanAuraRemote)
		end
	end
end)

local function getAuraTargets()
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return {} end
	local targets = {}
	local myPos = root.Position
	local folders = { Workspace:FindFirstChild("Enemies"), Workspace:FindFirstChild("Characters") }
	for _, folder in ipairs(folders) do
		if folder then
			for _, model in ipairs(folder:GetChildren()) do
				if model ~= char then
					local tRoot = model:FindFirstChild("HumanoidRootPart")
					local tHum = model:FindFirstChild("Humanoid")
					if tRoot and tHum and tHum.Health > 0 then
						if (tRoot.Position - myPos).Magnitude <= AURA_RANGE then
							table.insert(targets, { Model = model, Root = tRoot, Head = model:FindFirstChild("Head") or tRoot })
						end
					end
				end
			end
		end
	end
	return targets
end

local function PerformAttackMode2()
	local char = LocalPlayer.Character
	if not char then return end
	local hasTool = char:FindFirstChildOfClass("Tool") or char:FindFirstChild("EquippedWeapon")
	if not hasTool then return end

	local targets = getAuraTargets()
	if #targets == 0 then return end

	local modules = ReplicatedStorage:FindFirstChild("Modules")
	local net = modules and modules:FindFirstChild("Net")
	local RA = net and (net:FindFirstChild("RE/RegisterAttack") or net:FindFirstChild("RegisterAttack"))
	local RH = net and (net:FindFirstChild("RE/RegisterHit") or net:FindFirstChild("RegisterHit"))
	if not RA or not RH then return end

	local mainTarget = targets[1]
	local hitList = {}
	for _, target in ipairs(targets) do
		table.insert(hitList, { target.Model, target.Root })
	end

	RA:FireServer()
	local fakeHash = tostring(LocalPlayer.UserId):sub(2, 4) .. tostring(math.random(10000, 99999))
	pcall(function()
		RH:FireServer(mainTarget.Head, hitList, {}, fakeHash)
	end)

	if AuraRemote.Found and AuraRemote.Id then
		pcall(function()
			local seedRemote = net:FindFirstChild("seed")
			local seedValue = seedRemote and seedRemote:InvokeServer() or 1
			local encryptedId = bit32.bxor(AuraRemote.Id + 909090, seedValue * 2)
			local rawName = "RE/RegisterHit"
			local timestamp = math.floor(Workspace:GetServerTimeNow() / 10 % 10) + 1
			local encryptedName = string.gsub(rawName, ".", function(c)
				return string.char(bit32.bxor(string.byte(c), timestamp))
			end)
			AuraRemote.Found:FireServer(encryptedName, encryptedId, mainTarget.Head, hitList)
		end)
	end
end

local function PerformAttack()
	if not _G.G_FastAttack then return end
	if _G.G_FastAttackMode == "模式1" then
		local Character = LocalPlayer.Character
		local Equipped = Character and modelAlive(Character) and Character:FindFirstChildOfClass("Tool")
		if not Equipped or Equipped.ToolTip == "Gun" then return end
		PerformAttackMode1()
	else
		PerformAttackMode2()
	end
end

task.spawn(function()
	while true do
		if not _G.G_FastAttack then
			task.wait(0.3)
			continue
		end
		local startTime = tick()
		pcall(PerformAttack)
		if _G.G_FastAttackMode == "模式1" then
			task.wait(0.3)
		else
			local elapsed = tick() - startTime
			task.wait(math.max(0.05 - elapsed, 0.001))
		end
	end
end)

-- 前置声明（UI 按钮要用到）
local triggerSoru
local pressSkills
local ensureEquipped
local getBackpackTools
local applyTeam

-- 统一管理开关，方便「一键全开」同步 UI 状态（界面没加载出来也能用，只是没有 UI 对象可同步）
local uiToggles = {}
local function setUI(flag, v)
	local obj = uiToggles[flag]
	if obj then pcall(function() obj:Set(v) end) end
end

-- 自动执行：一键把主要功能全部打开/关闭
local function applyAutoRun(on)
	_G.Hunt_Auto = on
	_G.Hunt_AutoSoru = on
	_G.Hunt_AutoSkill = on
	_G.Hunt_AutoAttack = on
	_G.Hunt_AutoEquip = on
	_G.Hunt_SkillAim = on
	_G.Hunt_SoruAim = on
	_G.Hunt_AutoHop = on
	setUI("Hunt_Auto", on)
	setUI("Hunt_AutoSoru", on)
	setUI("Hunt_AutoSkill", on)
	setUI("Hunt_AutoAttack", on)
	setUI("Hunt_AutoEquip", on)
	setUI("Hunt_SkillAim", on)
	setUI("Hunt_SoruAim", on)
	setUI("Hunt_AutoHop", on)
	print("[猎赏] 自动执行: " .. (on and "已开启，全部功能已打开" or "已关闭"))
end

-- ==================== 语言切换 (移植自 WindUI) ====================
-- 面板上所有文案都经过 L()：当前语言是 English 时查表替换，查不到就原样显示（中文）。
-- 下拉框的选项值是内部用来判断的数据，显示走 L()、回调里用 unL() 换回来。
local Translations = {
	["中文"] = {},
	["English"] = {
		-- 分页
		["猎赏"] = "Bounty Hunt",
		["战斗"] = "Combat",
		["杀戮光环"] = "Kill Aura",
		["移动"] = "Movement",
		["环境"] = "Environment",
		["服务器"] = "Server",
		["设置"] = "Settings",

		-- 猎赏
		["总控"] = "Master Control",
		["自动执行脚本 (一键全开)"] = "Auto Run Script (Enable All)",
		["狩猎设置"] = "Hunt Settings",
		["自动猎赏"] = "Auto Hunt",
		["自动选择玩家"] = "Auto Select Player",
		["进服务器后等待 (秒)"] = "Wait After Joining (s)",
		["自动攻击（保持开启）"] = "Auto Attack (Always On)",
		["自动装备 "] = "Auto Equip ",
		["武器类型"] = "Weapon Type",
		["等级过滤"] = "Level Filter",
		["启用等级过滤"] = "Enable Level Filter",
		["最低等级"] = "Minimum Level",
		["等级未知也打"] = "Attack If Level Unknown",
		["目标过滤"] = "Target Filter",
		["排除安全区的人"] = "Exclude Safe Zone Players",
		["排除竞技场里的人"] = "Exclude Colosseum Players",
		["只猎开战斗模式(PvP)的玩家"] = "Only Hunt Players With PvP On",
		["强制开启，不受开关和存档影响"] = "Forced on, ignores toggles and saved config",
		["排除海军盟友"] = "Exclude Marine Allies",
		["换人距离 (米)"] = "Target Switch Distance (m)",

		-- 霸气 / 种族
		["霸气 / 种族"] = "Haki / Race",
		["自动武装色 (Buso)"] = "Auto Buso (Armament)",
		["自动见闻色 (Ken)"] = "Auto Ken (Observation)",
		["自动 V3"] = "Auto Race V3",
		["自动 V4"] = "Auto Race V4",

		-- 瞬步
		["瞬步（限龙族"] = "Soru (Dragon Race Only",
		["自动瞬步"] = "Auto Soru",
		["瞬步间隔 (秒)"] = "Soru Interval (s)",
		["立即瞬步 (测试用)"] = "Soru Now (Test)",
		["瞬步自瞄 (冲向锁定目标)"] = "Soru Aim (Dash To Locked Target)",

		-- 低血逃生
		["低血逃生"] = "Low HP Escape",
		["低血自动往天上飞"] = "Fly Up When Low HP",
		["触发血量 (%)"] = "Trigger HP (%)",
		["上升高度 (米)"] = "Rise Height (m)",
		["恢复猎赏血量 (%)"] = "Resume Hunt HP (%)",

		-- 技能
		["技能释放 (可多选)"] = "Skills (Multi-select)",
		["自动释放技能"] = "Auto Use Skills",
		["技能自瞄 (只瞄锁定目标)"] = "Skill Aim (Locked Target Only)",
		["技能放完自动换下一把武器"] = "Auto Switch Weapon After Skills",
		["技能间隔 (秒)"] = "Skill Interval (s)",
		["立即放技能 (测试用)"] = "Use Skills Now (Test)",
		["拳法 技能 (3 个)"] = "Melee Skills (3)",
		["剑 技能 (2 个)"] = "Sword Skills (2)",
		["枪 技能 (2 个)"] = "Gun Skills (2)",
		["果实 技能 (5 个)"] = "Fruit Skills (5)",
		["拳法 - Z"] = "Melee - Z",
		["拳法 - X"] = "Melee - X",
		["拳法 - C"] = "Melee - C",
		["剑 - Z"] = "Sword - Z",
		["剑 - X"] = "Sword - X",
		["枪 - Z"] = "Gun - Z",
		["枪 - X"] = "Gun - X",
		["果实 - Z"] = "Fruit - Z",
		["果实 - X"] = "Fruit - X",
		["果实 - C"] = "Fruit - C",
		["果实 - V"] = "Fruit - V",
		["果实 - F"] = "Fruit - F",

		-- 移动 / 环境
		["飞行"] = "Flight",
		["飞行速度"] = "Fly Speed",
		["停靠距离"] = "Stop Distance",
		["站立"] = "Standing",
		["坐在椅子上自动站起"] = "Auto Stand Up From Chairs",
		["移除岩浆 (需重进恢复)"] = "Remove Lava (Rejoin To Restore)",
		["水上行走"] = "Walk On Water",
		["画质"] = "Graphics",
		["减画质 (持续开启)"] = "Reduce Graphics (Always On)",

		-- 武器类型（也会用在「武器类型: xxx」和技能小标题里）
		["果实"] = "Fruit",
		["拳法"] = "Melee",
		["剑"] = "Sword",
		["枪"] = "Gun",

		-- 杀戮光环
		["快速攻击"] = "Fast Attack",
		["开启快速攻击"] = "Enable Fast Attack",
		["快速攻击模式"] = "Fast Attack Mode",
		["模式1"] = "Mode 1",
		["模式2(部分账号失效用)"] = "Mode 2 (Use If Mode 1 Fails)",
		["攻击怪物"] = "Attack Mobs",
		["攻击玩家"] = "Attack Players",

		-- 服务器
		["自动跳服务器"] = "Auto Server Hop",
		["换服后自动重跑脚本"] = "Auto Reload Script After Hop",
		["跳服间隔 (秒)"] = "Hop Interval (s)",
		["选择服务器区域"] = "Server Region",
		["选择人数"] = "Player Count",
		["选择赏金"] = "Bounty",
		["大于3m"] = "Above 3M",
		["大于5m"] = "Above 5M",
		["大于10m"] = "Above 10M",
		["大于15m"] = "Above 15M",
		["大于25m"] = "Above 25M",
		["大于35m"] = "Above 35M",
		["大于50m"] = "Above 50M",
		["立即跳服务器"] = "Hop Server Now",
		["重进服务器"] = "Rejoin Server",
		["等战斗结束再跳服"] = "Wait For Fight To End Before Hop",
		["战斗结束最多等 (秒)"] = "Max Wait For Fight End (s)",
		["没人开战斗模式就跳服"] = "Hop When Nobody Has PvP On",
		["空服判定时长 (秒)"] = "Empty Server Detect Time (s)",
		["跳服前先飞到天上等"] = "Fly Up Before Hop",
		["跳服前飞天高度 (米)"] = "Pre-Hop Fly Height (m)",
		["击杀换服"] = "Hop After Kills",
		["同一个玩家打死 N 次就跳服"] = "Hop After Killing Same Player N Times",
		["击杀次数 N"] = "Kill Count N",
		["过滤已打死 N 次的玩家"] = "Filter Players Already Killed N Times",
		["阵营 (换服后自动选)"] = "Team (Auto Pick After Hop)",
		["阵营"] = "Team",
		["不切换"] = "Don't Switch",
		["海盗"] = "Pirate",
		["海军"] = "Marine",
		["立即切换阵营"] = "Switch Team Now",

		-- 手动指定目标
		["手动指定目标"] = "Manual Target",
		["选择玩家"] = "Select Player",
		["刷新玩家列表"] = "Refresh Player List",
		["清除指定目标 (回到自动)"] = "Clear Target (Back To Auto)",

		-- 配置 / 语言
		["配置"] = "Config",
		["自动保存配置"] = "Auto Save Config",
		["立即保存配置"] = "Save Config Now",
		["重置为默认配置 (需重载)"] = "Reset To Default (Reload Needed)",
		["语言"] = "Language",
		["点一下切换"] = "click to switch",
		["语言已切换为: "] = "Language switched to: ",
		["重新执行脚本后面板文案生效"] = "panel text applies after you re-run the script",
	}
}

-- 显示用：当前是英文就查表，查不到就用原文（中文）
local function L(text)
	if _G.G_Language == "English" and Translations["English"][text] then
		return Translations["English"][text]
	end
	return text
end

-- 反向：下拉框显示的是翻译后的文案，回调里要换回内部真正判断用的值
local function unL(text)
	if _G.G_Language == "English" then
		for k, v in pairs(Translations["English"]) do
			if v == text then return k end
		end
	end
	return text
end

-- ==================== WindUI ====================
-- 库有 1.3MB 左右，手机执行器拉取+编译要几秒，所以打进度；并且多源兜底
local WINDUI_URLS = {
	"https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
	"https://cdn.jsdelivr.net/gh/Footagesus/WindUI@main/dist/main.lua",
}

local WindUI
print("[猎赏] 正在加载界面库 WindUI (约 1.3MB，请稍等) ...")
for i, url in ipairs(WINDUI_URLS) do
	local ok, res = pcall(function()
		local src = game:HttpGet(url)
		if not src or src == "" then error("返回内容为空") end
		return loadstring(src)()
	end)
	if ok and res ~= nil then
		WindUI = res
		print("[猎赏] 界面库加载成功 (第 " .. i .. " 个源)")
		break
	end
	warn("[猎赏] 界面库加载失败 (第 " .. i .. " 个源): " .. tostring(url) .. " -> " .. tostring(res))
end
if not WindUI then
	warn("[猎赏] 界面库全部失败，界面不会出现；自动猎赏等其它功能照常运行")
end

local playerDropdown
if WindUI then
	local Window = WindUI:CreateWindow({
		Title = SCRIPT_NAME, Icon = "sword", Author = "Void", Folder = "WindUI",
		Size = UDim2.fromOffset(460, 400), Transparent = true, Theme = "Dark",
		Acrylic = false, HideSearchBar = false, SideBarWidth = 170, ToggleKey = Enum.KeyCode.G,
	})
	-- 分页（按侧边栏顺序创建）
	local TabMain = Window:Tab({ Title = L("猎赏"), Icon = "crosshair" })
	local TabCombat = Window:Tab({ Title = L("战斗"), Icon = "sword" })
	local TabAura = Window:Tab({ Title = L("杀戮光环"), Icon = "zap" })
	local TabMove = Window:Tab({ Title = L("移动"), Icon = "wind" })
	local TabEnv = Window:Tab({ Title = L("环境"), Icon = "monitor" })
	local TabServer = Window:Tab({ Title = L("服务器"), Icon = "server" })
	local TabConfig = Window:Tab({ Title = L("设置"), Icon = "settings" })
	local Tab = TabMain

	Tab:Section({ Title = L("总控") })
	Tab:Toggle({
		Title = L("自动执行脚本 (一键全开)"),
		Value = _G.Hunt_AutoRun,
		Callback = function(v)
			_G.Hunt_AutoRun = v
			applyAutoRun(v)
		end
	})

	Tab:Section({ Title = L("狩猎设置") })
	uiToggles.Hunt_Auto = Tab:Toggle({ Title = L("自动猎赏"), Value = _G.Hunt_Auto, Callback = function(v) _G.Hunt_Auto = v end })
	Tab:Toggle({ Title = L("自动选择玩家"), Value = _G.Hunt_AutoSelect, Callback = function(v) _G.Hunt_AutoSelect = v end })
	Tab:Slider({ Title = L("进服务器后等待 (秒)"), Value = { Min = 0, Max = 60, Default = _G.Hunt_StartWait }, Callback = function(v) _G.Hunt_StartWait = v end })
	uiToggles.Hunt_AutoAttack = Tab:Toggle({ Title = L("自动攻击（保持开启）"), Value = _G.Hunt_AutoAttack, Callback = function(v) _G.Hunt_AutoAttack = v end })
	uiToggles.Hunt_AutoEquip = Tab:Toggle({ Title = L("自动装备 "), Value = _G.Hunt_AutoEquip, Callback = function(v) _G.Hunt_AutoEquip = v end })
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		uiToggles["Weapon_" .. n] = Tab:Toggle({
			Title = L("武器类型") .. ": " .. L(n),
			Value = _G.Hunt_Weapons[n],
			Callback = function(v) _G.Hunt_Weapons[n] = v end
		})
	end
	Tab:Section({ Title = L("等级过滤") })
	Tab:Toggle({ Title = L("启用等级过滤"), Value = _G.Hunt_UseLevel, Callback = function(v) _G.Hunt_UseLevel = v end })
	Tab:Slider({ Title = L("最低等级"), Value = { Min = 1, Max = 3000, Default = _G.Hunt_MinLevel }, Callback = function(v) _G.Hunt_MinLevel = v end })
	Tab:Toggle({ Title = L("等级未知也打"), Value = _G.Hunt_AllowUnknown, Callback = function(v) _G.Hunt_AllowUnknown = v end })

	Tab:Section({ Title = L("目标过滤") })
	Tab:Toggle({ Title = L("排除安全区的人"), Value = _G.Hunt_NoSafe, Callback = function(v) _G.Hunt_NoSafe = v end })
	Tab:Toggle({ Title = L("排除竞技场里的人"), Value = _G.Hunt_NoArena, Callback = function(v) _G.Hunt_NoArena = v end })
	Tab:Paragraph({ Title = L("只猎开战斗模式(PvP)的玩家"), Desc = L("强制开启，不受开关和存档影响") })
	Tab:Toggle({ Title = L("排除海军盟友"), Value = _G.Hunt_NoMarineAlly, Callback = function(v) _G.Hunt_NoMarineAlly = v end })
	Tab:Slider({ Title = L("换人距离 (米)"), Value = { Min = 500, Max = 50000, Default = _G.Hunt_MaxDist }, Callback = function(v) _G.Hunt_MaxDist = v end })

	-- ===== Tab: 战斗 =====
	Tab = TabCombat
	Tab:Section({ Title = L("瞬步（限龙族") })
	uiToggles.Hunt_AutoSoru = Tab:Toggle({ Title = L("自动瞬步"), Value = _G.Hunt_AutoSoru, Callback = function(v) _G.Hunt_AutoSoru = v end })
	Tab:Slider({ Title = L("瞬步间隔 (秒)"), Value = { Min = 1, Max = 60, Default = _G.Hunt_SoruInterval }, Callback = function(v) _G.Hunt_SoruInterval = v end })
	Tab:Button({
		Title = L("立即瞬步 (测试用)"),
		Callback = function()
			triggerSoru()
			print("[猎赏] 瞬步测试 -> 已发送瞬步发包 (CommE)")
		end
	})
	uiToggles.Hunt_SoruAim = Tab:Toggle({ Title = L("瞬步自瞄 (冲向锁定目标)"), Value = _G.Hunt_SoruAim, Callback = function(v) _G.Hunt_SoruAim = v end })

	Tab:Section({ Title = L("霸气 / 种族") })
	uiToggles.Hunt_AutoHaki = Tab:Toggle({ Title = L("自动武装色 (Buso)"), Value = _G.Hunt_AutoHaki, Callback = function(v) _G.Hunt_AutoHaki = v end })
	uiToggles.Hunt_AutoKen = Tab:Toggle({ Title = L("自动见闻色 (Ken)"), Value = _G.Hunt_AutoKen, Callback = function(v) _G.Hunt_AutoKen = v end })
	uiToggles.Hunt_AutoV3 = Tab:Toggle({ Title = L("自动 V3"), Value = _G.Hunt_AutoV3, Callback = function(v) _G.Hunt_AutoV3 = v end })
	uiToggles.Hunt_AutoV4 = Tab:Toggle({ Title = L("自动 V4"), Value = _G.Hunt_AutoV4, Callback = function(v) _G.Hunt_AutoV4 = v end })

	Tab:Section({ Title = L("低血逃生") })
	uiToggles.Hunt_AutoFlee = Tab:Toggle({ Title = L("低血自动往天上飞"), Value = _G.Hunt_AutoFlee, Callback = function(v) _G.Hunt_AutoFlee = v end })
	Tab:Slider({ Title = L("触发血量 (%)"), Value = { Min = 5, Max = 90, Default = _G.Hunt_FleeHP }, Callback = function(v) _G.Hunt_FleeHP = v end })
	Tab:Slider({ Title = L("上升高度 (米)"), Value = { Min = 200, Max = 10000, Default = _G.Hunt_FleeHeight }, Callback = function(v) _G.Hunt_FleeHeight = v end })
	Tab:Slider({ Title = L("恢复猎赏血量 (%)"), Value = { Min = 30, Max = 100, Default = _G.Hunt_FleeRecover }, Callback = function(v) _G.Hunt_FleeRecover = v end })

	Tab:Section({ Title = L("技能释放 (可多选)") })
	uiToggles.Hunt_AutoSkill = Tab:Toggle({ Title = L("自动释放技能"), Value = _G.Hunt_AutoSkill, Callback = function(v) _G.Hunt_AutoSkill = v end })
	uiToggles.Hunt_SkillAim = Tab:Toggle({ Title = L("技能自瞄 (只瞄锁定目标)"), Value = _G.Hunt_SkillAim, Callback = function(v) _G.Hunt_SkillAim = v end })
	uiToggles.Hunt_RotateWeapon = Tab:Toggle({ Title = L("技能放完自动换下一把武器"), Value = _G.Hunt_RotateWeapon, Callback = function(v) _G.Hunt_RotateWeapon = v end })
	Tab:Slider({ Title = L("技能间隔 (秒)"), Value = { Min = 0.3, Max = 10, Default = _G.Hunt_SkillInterval, Float = 0.1 }, Callback = function(v) _G.Hunt_SkillInterval = v end })
	Tab:Button({
		Title = L("立即放技能 (测试用)"),
		Callback = function()
			print("[猎赏] 技能测试 -> 背包工具数: " .. #getBackpackTools())
			ensureEquipped()
			pressSkills(true)
		end
	})
	for _, tn in ipairs({ "拳法", "剑", "枪", "果实" }) do
		local keys = TYPE_SKILL_KEYS[tn]
		Tab:Section({ Title = L(tn .. " 技能 (" .. #keys .. " 个)") })
		for _, k in ipairs(keys) do
			uiToggles["Skill_" .. tn .. "_" .. k] = Tab:Toggle({
				Title = L(tn .. " - " .. k),
				Value = _G.Hunt_TypeSkills[tn][k],
				Callback = function(v) _G.Hunt_TypeSkills[tn][k] = v end
			})
		end
	end

	-- ===== Tab: 移动 =====
	Tab = TabMove
	Tab:Section({ Title = L("飞行") })
	Tab:Slider({ Title = L("飞行速度"), Value = { Min = 50, Max = 600, Default = _G.Hunt_FlySpeed }, Callback = function(v) _G.Hunt_FlySpeed = v end })
	Tab:Slider({ Title = L("停靠距离"), Value = { Min = 2, Max = 40, Default = _G.Hunt_StopDist }, Callback = function(v) _G.Hunt_StopDist = v end })
	Tab:Section({ Title = L("站立") })
	Tab:Toggle({ Title = L("坐在椅子上自动站起"), Value = _G.Hunt_AutoStand, Callback = function(v) _G.Hunt_AutoStand = v end })

	-- ===== Tab: 环境 =====
	Tab = TabEnv
	Tab:Section({ Title = L("环境") })
	Tab:Toggle({
		Title = L("移除岩浆 (需重进恢复)"),
		Value = _G.G_RemoveLava,
		Callback = function(v)
			_G.G_RemoveLava = v
			if v then StartRemoveLava() end
		end
	})
	Tab:Toggle({
		Title = L("水上行走"),
		Value = _G.G_WalkOnWater,
		Callback = function(v)
			_G.G_WalkOnWater = v
			if v then StartWalkOnWater() else StopWalkOnWater() end
		end
	})

	Tab:Section({ Title = L("画质") })
	Tab:Toggle({
		Title = L("减画质 (持续开启)"),
		Value = _G.G_LowGraphics,
		Callback = function(v)
			_G.G_LowGraphics = v
			if v then ApplyLowGraphics() end
		end
	})

	-- ===== Tab: 杀戮光环 =====
	Tab = TabAura
	Tab:Section({ Title = L("快速攻击") })
	Tab:Toggle({ Title = L("开启快速攻击"), Value = _G.G_FastAttack, Callback = function(v) _G.G_FastAttack = v end })
	Tab:Dropdown({
		Title = L("快速攻击模式"),
		Values = { L("模式1"), L("模式2(部分账号失效用)") },
		Value = L(_G.G_FastAttackMode),
		Callback = function(v) _G.G_FastAttackMode = unL(v) end
	})
	Tab:Toggle({ Title = L("攻击怪物"), Value = _G.G_AttackMobs, Callback = function(v) _G.G_AttackMobs = v end })
	Tab:Toggle({ Title = L("攻击玩家"), Value = _G.G_AttackPlayers, Callback = function(v) _G.G_AttackPlayers = v end })

	-- ===== Tab: 服务器 =====
	Tab = TabServer
	Tab:Section({ Title = L("服务器") })
	uiToggles.Hunt_AutoHop = Tab:Toggle({ Title = L("自动跳服务器"), Value = _G.Hunt_AutoHop, Callback = function(v) _G.Hunt_AutoHop = v end })
	Tab:Toggle({
		Title = L("换服后自动重跑脚本"),
		Value = _G.AutoExecute,
		Callback = function(v)
			_G.AutoExecute = v
			if writefile then
				pcall(function() writefile(AUTOEXEC_FILE, v and "true" or "false") end)
			end
			print("[猎赏] 换服后自动重跑脚本: " .. (v and "开" or "关") .. " (写入 " .. AUTOEXEC_FILE .. ")")
		end
	})
	Tab:Slider({ Title = L("跳服间隔 (秒)"), Value = { Min = 60, Max = 1200, Default = _G.Hunt_HopInterval }, Callback = function(v) _G.Hunt_HopInterval = v end })
	Tab:Dropdown({
		Title = L("选择服务器区域"),
		Values = { "Oregon", "Florida", "Texas", "California", "Hong Kong", "Germany", "Brazil", "Singapore" },
		Value = _G.G_ServerRegion,
		Callback = function(v)
			_G.G_ServerRegion = v
			print("[猎赏] 区域设置: " .. v)
		end
	})
	Tab:Dropdown({
		Title = L("选择人数"),
		Values = { "1-12", "3-12", "5-12", "7-12", "9-12" },
		Value = _G.G_HopPlayerRange,
		Callback = function(v)
			ApplyPlayerRange(v)
			print("[猎赏] 人数设置: " .. v .. " (" .. _G.G_HopMinPlayers .. "-" .. _G.G_HopMaxPlayers .. ")")
		end
	})
	Tab:Dropdown({
		Title = L("选择赏金"),
		Values = { L("大于3m"), L("大于5m"), L("大于10m"), L("大于15m"), L("大于25m"), L("大于35m"), L("大于50m") },
		Value = L(_G.G_HopBountyRange),
		Callback = function(v)
			v = unL(v)
			ApplyBountyRange(v)
			print("[猎赏] 赏金设置: " .. v .. " (" .. FormatNumber(_G.G_HopMinBounty) .. " - " .. FormatNumber(_G.G_HopMaxBounty) .. ")")
		end
	})
	Tab:Button({ Title = L("立即跳服务器"), Callback = function() _G.Hunt_ForceHop = true end })
	Tab:Button({ Title = L("重进服务器"), Callback = function() rejoinServer() end })
	Tab:Toggle({ Title = L("等战斗结束再跳服"), Value = _G.Hunt_HopWaitCombat, Callback = function(v) _G.Hunt_HopWaitCombat = v end })
	Tab:Slider({
		Title = L("战斗结束最多等 (秒)"),
		Value = { Min = 10, Max = 600, Default = _G.Hunt_HopCombatWait },
		Callback = function(v) _G.Hunt_HopCombatWait = v end
	})
	Tab:Toggle({ Title = L("没人开战斗模式就跳服"), Value = _G.Hunt_HopIfEmpty, Callback = function(v) _G.Hunt_HopIfEmpty = v end })
	Tab:Slider({ Title = L("空服判定时长 (秒)"), Value = { Min = 5, Max = 120, Default = _G.Hunt_EmptyWait }, Callback = function(v) _G.Hunt_EmptyWait = v end })
	Tab:Toggle({ Title = L("跳服前先飞到天上等"), Value = _G.Hunt_HopSkyUp, Callback = function(v) _G.Hunt_HopSkyUp = v end })
	Tab:Slider({ Title = L("跳服前飞天高度 (米)"), Value = { Min = 200, Max = 10000, Default = _G.Hunt_HopSkyHeight }, Callback = function(v) _G.Hunt_HopSkyHeight = v end })

	Tab:Section({ Title = L("击杀换服") })
	Tab:Toggle({ Title = L("同一个玩家打死 N 次就跳服"), Value = _G.Hunt_KillHop, Callback = function(v) _G.Hunt_KillHop = v end })
	Tab:Slider({ Title = L("击杀次数 N"), Value = { Min = 1, Max = 10, Default = _G.Hunt_KillHopCount }, Callback = function(v) _G.Hunt_KillHopCount = v end })
	Tab:Toggle({ Title = L("过滤已打死 N 次的玩家"), Value = _G.Hunt_NoKilledEnough, Callback = function(v) _G.Hunt_NoKilledEnough = v end })

	Tab:Section({ Title = L("阵营 (换服后自动选)") })
	Tab:Dropdown({
		Title = L("阵营"),
		Values = { L("不切换"), L("海盗"), L("海军") },
		Value = L(_G.Hunt_Team),
		Callback = function(v)
			v = unL(v)
			_G.Hunt_Team = v
			if v ~= "不切换" then applyTeam(true) end -- 选了就立刻切一次
		end
	})
	Tab:Button({ Title = L("立即切换阵营"), Callback = function() applyTeam(true) end })

	-- ===== Tab: 猎赏（手动指定目标） =====
	Tab = TabMain
	Tab:Section({ Title = L("手动指定目标") })
	local function buildPlayerList()
		local list = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer then
				table.insert(list, p.Name)
			end
		end
		return list
	end

	playerDropdown = Tab:Dropdown({
		Title = L("选择玩家"),
		Values = buildPlayerList(),
		Value = "",
		Callback = function(v)
			-- 只设定指定目标，不再关掉自动选择（指定的人死了会自动切回自动模式）
			_G.Hunt_Target = v
		end
	})
	Tab:Button({
		Title = L("刷新玩家列表"),
		Callback = function()
			if playerDropdown then playerDropdown:Refresh(buildPlayerList()) end
		end
	})
	Tab:Button({
		Title = L("清除指定目标 (回到自动)"),
		Callback = function()
			_G.Hunt_Target = nil
			_G.Hunt_AutoSelect = true
		end
	})

	-- ===== Tab: 设置 =====
	Tab = TabConfig
	Tab:Section({ Title = L("语言") })
	Tab:Button({
		Title = L("语言") .. ": " .. _G.G_Language .. " (" .. L("点一下切换") .. ")",
		Icon = "globe",
		Callback = function()
			_G.G_Language = (_G.G_Language == "中文") and "English" or "中文"
			local fileOk = writeLangFile(_G.G_Language)
			local saved = saveConfig()
			print("[猎赏] " .. L("语言已切换为: ") .. _G.G_Language .. " (" .. LANG_FILE .. " "
				.. (fileOk and "已写入" or "写入失败") .. " | 配置 " .. (saved and "已保存" or "不可用") .. ")")
			pcall(function()
				WindUI:Notify({
					Title = L("语言"),
					Content = L("语言已切换为: ") .. _G.G_Language .. " | " .. L("重新执行脚本后面板文案生效"),
					Duration = 5,
				})
			end)
		end
	})
	Tab:Section({ Title = L("配置") })
	Tab:Toggle({
		Title = L("自动保存配置"),
		Value = _G.Hunt_AutoSave,
		Callback = function(v)
			_G.Hunt_AutoSave = v
			-- 打开时立刻存一次
			if v then
				saveConfig()
				lastSavedSnap = serializeConfig()
			end
		end
	})
	Tab:Button({
		Title = L("立即保存配置"),
		Callback = function()
			local ok = saveConfig()
			lastSavedSnap = serializeConfig()
			print("[猎赏] 配置保存" .. (ok and "成功: " .. CONFIG_FILE or "失败(执行器不支持文件读写)"))
		end
	})
	Tab:Button({
		Title = L("重置为默认配置 (需重载)"),
		Callback = function()
			-- 先关掉自动保存，否则下一轮扫描又会把当前值写回去
			_G.Hunt_AutoSave = false
			pcall(function()
				if hasFileAPI and isfile(CONFIG_FILE) then delfile(CONFIG_FILE) end
			end)
			print("[猎赏] 配置已删除并关闭自动保存，重载脚本即恢复默认")
		end
	})

	print("[猎赏] 界面已创建 (猎赏/战斗/杀戮光环/移动/环境/服务器/设置) | 按 G 开关界面")
end

-- 「一键全开」不再在加载时强制覆盖各开关：那样会让你手动关掉的「自动猎赏」等设置失效。
-- 各开关自身的状态存在配置里，换服重跑后会自动恢复成你上次的设置。

-- ==================== 玩家数据 ====================
-- Blox Fruits 其他玩家数据来源（多路径兜底）
local function getLevel(plr)
	local v
	local ok = pcall(function() v = plr:GetAttribute("Level") end)
	if ok and v then return tonumber(v) end
	ok = pcall(function() v = plr.Data.Level.Value end)
	if ok and v then return tonumber(v) end
	ok = pcall(function() v = plr.leaderstats["Level"].Value end)
	if ok and v then return tonumber(v) end
	return nil
end

local function getBounty(plr)
	local v
	local ok = pcall(function() v = plr.leaderstats["Bounty/Honor"].Value end)
	if ok and v then return tonumber(v) end
	return 0
end

local function isAlive(plr)
	local char = plr.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	return true
end

-- 当前锁定的目标（供自瞄钩子 / 安全区检测读取）
local currentTarget = nil
local currentTargetName = nil

-- 最近打过的人（名字 -> 时间）。用于「战斗没结束就别跳服」：
-- 对手跑进安全区 / 被临时过滤掉时，不至于被当成「没目标」而提前跳服丢掉赏金
local recentFoes = {}
local RECENT_FOE_TIME = 30

-- 本服务器内打死同一个人的次数（供「打死 N 次就换服」和「过滤已打死 N 次的玩家」使用）
-- 只存局部变量、不写 _G：换服重跑后自动归零
local killAlive = {}  -- 名字 -> 上次看到时是否活着（用来识别「活着 -> 死了」这个瞬间）
local killCounts = {} -- 名字 -> 已打死次数

-- ==================== 安全区检测 ====================
-- 优先读游戏属性；属性读不到时，靠「攻击目标被提示无法在安全区攻击」来临时拉黑
local safeBlacklist = {}

local function attrSafeZone(plr)
	local char = plr.Character
	local objs = { plr, char }
	if char then table.insert(objs, char:FindFirstChild("HumanoidRootPart")) end
	for _, obj in ipairs(objs) do
		if obj then
			local v = obj:GetAttribute("SafeZone")
			if v == nil then v = obj:GetAttribute("InSafeZone") end
			if v ~= nil then return v == true end
		end
	end
	return nil
end

local function isSafeBlocked(plr)
	if attrSafeZone(plr) == true then return true end
	local exp = safeBlacklist[plr.Name]
	if exp then
		if tick() < exp then return true end
		safeBlacklist[plr.Name] = nil
	end
	return false
end

-- ==================== 排除在竞技场(Colosseum)里的人 ====================
-- 竞技场里多为友好 PvP，打了不给赏金、追过去纯属浪费时间。
-- 不同版本能读到的字段不一样，这里用三个来源兜底，任一判定「在竞技场内」就排除。
local arenaBlacklist = {} -- 名字 -> 到期时间（游戏提示打不到时自动拉黑）
local ARENA_KEYWORDS = { "arena", "colosseum" }

local function nameLooksArena(s)
	if type(s) ~= "string" or s == "" then return false end
	s = string.lower(s)
	for _, kw in ipairs(ARENA_KEYWORDS) do
		if string.find(s, kw, 1, true) then return true end
	end
	return false
end

-- 来源1：属性。玩家 / 角色 / HumanoidRootPart 上找 Arena、InArena、Zone="Colosseum" 这类属性
local function attrArena(plr)
	local char = plr.Character
	local objs = { plr, char, char and char:FindFirstChild("HumanoidRootPart") }
	for _, obj in ipairs(objs) do
		if obj then
			local ok, attrs = pcall(function() return obj:GetAttributes() end)
			if ok and type(attrs) == "table" then
				for name, v in pairs(attrs) do
					if nameLooksArena(name) then
						if v == true then return true end
					elseif type(v) == "string" and nameLooksArena(v) then
						return true
					end
				end
			end
		end
	end
	return nil
end

-- 来源2：位置。目标周围的地图部件（竞技场建筑）名字里带 arena/colosseum
local ARENA_PART_RADIUS = 80
local ARENA_PART_CACHE = 3 -- 秒，避免每秒对每个候选都做一次空间查询
local arenaPartCache = {}  -- 名字 -> { v = 结果, t = 到期时间 }

local function partArena(plr)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return nil end

	local cached = arenaPartCache[plr.Name]
	if cached and tick() < cached.t then return cached.v end

	local found = nil
	local ok, parts = pcall(function()
		return Workspace:GetPartBoundsInRadius(root.Position, ARENA_PART_RADIUS)
	end)
	if ok and parts then
		for _, part in ipairs(parts) do
			local node = part
			for _ = 1, 4 do -- 顺着父级往上找几层，模型名也可能带竞技场字样
				if not node then break end
				if nameLooksArena(node.Name) then
					found = true
					break
				end
				node = node.Parent
			end
			if found then break end
		end
	end
	arenaPartCache[plr.Name] = { v = found, t = tick() + ARENA_PART_CACHE }
	return found
end

local function isArenaBlocked(plr)
	if attrArena(plr) == true then return true end
	local exp = arenaBlacklist[plr.Name]
	if exp then
		if tick() < exp then return true end
		arenaBlacklist[plr.Name] = nil
	end
	return partArena(plr) == true
end

-- 监听游戏提示文字
task.spawn(function()
	while task.wait(0.5) do
		if _G.Hunt_Auto and currentTargetName and (_G.Hunt_NoSafe or _G.Hunt_NoArena) then
			local pg = LocalPlayer:FindFirstChild("PlayerGui")
			if pg then
				for _, obj in ipairs(pg:GetDescendants()) do
					if obj:IsA("TextLabel") and obj.Visible and obj.Text ~= "" then
						local t = obj.Text:lower()
						-- 目标在安全区，打不到 -> 拉黑 20 秒
						if _G.Hunt_NoSafe and t:find("cannot attack") and t:find("safe") then
							safeBlacklist[currentTargetName] = tick() + 20
							break
						-- 目标在竞技场，打不到 -> 拉黑 20 秒
						elseif _G.Hunt_NoArena and (t:find("arena") or t:find("colosseum"))
							and (t:find("cannot") or t:find("can't") or t:find("friendly")) then
							arenaBlacklist[currentTargetName] = tick() + 20
							break
						end
					end
				end
			end
		end
	end
end)

-- 战斗模式(PvP)状态：玩家本身和角色上都找一遍，读不到返回 nil
local function pvpDisabled(plr)
	local objs = { plr, plr.Character }
	for _, obj in ipairs(objs) do
		if obj then
			local ok, v = pcall(function() return obj:GetAttribute("PvpDisabled") end)
			if ok and v ~= nil then return v end
		end
	end
	return nil
end

-- 强制只猎「开了战斗模式」的玩家
local function hasPvpOn(plr)
	local d = pvpDisabled(plr)
	if d == nil then return true end -- 属性读不到时放行，避免把所有人筛掉
	return d == false               -- 明确为 false = 开了战斗模式
end

local function passFilter(plr)
	-- 1. 强制只猎开了战斗模式(PvP)的玩家
	if _G.Hunt_NoPvp and not hasPvpOn(plr) then return false end

	-- 2. 排除安全区的人
	if _G.Hunt_NoSafe and isSafeBlocked(plr) then return false end

	-- 3. 排除在竞技场(Colosseum)里的人
	if _G.Hunt_NoArena and isArenaBlocked(plr) then return false end

	-- 4. 排除本服务器里已经被我们打死 N 次的人（再打收益很低）
	if _G.Hunt_NoKilledEnough then
		local c = killCounts[plr.Name]
		if c and c >= (_G.Hunt_KillHopCount or 3) then return false end
	end

	-- 5. 排除海军盟友（自己是海军时，不打其他海军）
	if _G.Hunt_NoMarineAlly then
		local myTeam = LocalPlayer.Team
		local tTeam = plr.Team
		if myTeam and tTeam and myTeam.Name == "Marines" and tTeam.Name == "Marines" then
			return false
		end
	end

	-- 6. 等级过滤
	if not _G.Hunt_UseLevel then return true end
	local lv = getLevel(plr)
	if not lv then return _G.Hunt_AllowUnknown end
	return lv >= _G.Hunt_MinLevel
end

local function getRoot(plr)
	local char = plr.Character
	if not char then return nil end
	return char:FindFirstChild("HumanoidRootPart"), char
end

-- 自己到目标的直线距离（有一方没角色就返回 nil）
local function targetDistance(plr)
	local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	local root = getRoot(plr)
	if not myRoot or not root then return nil end
	return (root.Position - myRoot.Position).Magnitude
end

-- 超过换人距离就不打，换下一个
local function tooFar(plr)
	local d = targetDistance(plr)
	if not d then return false end
	return d > (_G.Hunt_MaxDist or 10000)
end

-- ==================== 目标选择 ====================
-- 锁定的目标只要还活着、没超距就继续锁着，不因为「别人更近」或「过滤抖了一下」中途换人。
-- 只有临时性原因（超距 / 过滤被挡）才给 LOCK_GRACE 秒缓冲，避免把锁定断掉。
local LOCK_GRACE = 3
local lockGraceSince = nil

-- 目标还能不能继续打：返回 (是否可用, 原因)
-- 原因 gone=不在服务器 dead=死了 far=超距 filter=被过滤挡下
local function targetUsable(plr)
	if not plr or not plr.Parent then return false, "gone" end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false, "dead" end
	if tooFar(plr) then return false, "far" end
	if not passFilter(plr) then return false, "filter" end
	return true
end

-- 临时原因：先保持锁定缓冲一下，超过 LOCK_GRACE 秒才真的放弃
local function keepLockGrace()
	if not lockGraceSince then lockGraceSince = tick() end
	return tick() - lockGraceSince < LOCK_GRACE
end

local function resolveTarget()
	-- 1. 手动指定的人优先；只要不是「人没了/死了」，中途被挡也先锁着
	if _G.Hunt_Target and _G.Hunt_Target ~= "" then
		local plr = Players:FindFirstChild(_G.Hunt_Target)
		if plr and plr ~= LocalPlayer then
			local ok, why = targetUsable(plr)
			if ok then
				lockGraceSince = nil
				return plr, 1
			end
			if why ~= "gone" and why ~= "dead" and keepLockGrace() then return plr, 1 end
			lockGraceSince = nil
		end
	end

	-- 2. 已经锁定的目标：还有效就继续锁着，不因为别人更近就中途换人
	--（关掉「自动选择玩家」时不再续锁，行为和以前一样立刻放开）
	if _G.Hunt_AutoSelect and currentTarget and currentTarget ~= LocalPlayer then
		local ok, why = targetUsable(currentTarget)
		if ok then
			lockGraceSince = nil
			return currentTarget, 1
		end
		if why ~= "gone" and why ~= "dead" and keepLockGrace() then return currentTarget, 1 end
		lockGraceSince = nil
		if why == "dead" or why == "gone" then
			print("[猎赏] 目标 " .. currentTarget.Name .. (why == "dead" and " 已死亡" or " 已离开")
				.. " -> 解除锁定，换下一个")
		end
	end

	-- 3. 自动选择：过滤后最近的玩家（超过换人距离的直接跳过）
	if not _G.Hunt_AutoSelect then return nil, 0 end
	local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not myRoot then return nil, 0 end

	local best, bestDist, count = nil, math.huge, 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and isAlive(plr) and passFilter(plr) then
			local root = getRoot(plr)
			if root then
				count = count + 1
				local d = (root.Position - myRoot.Position).Magnitude
				if d <= _G.Hunt_MaxDist and d < bestDist then
					bestDist = d
					best = plr
				end
			end
		end
	end
	return best, count
end

-- ==================== 目标扫描 ====================
-- 找不到目标时，打印是被哪个过滤条件挡掉的
local lastDiag = 0
local function diagnose()
	if tick() - lastDiag < 10 then return end
	lastDiag = tick()

	local total, alive, noRoot, pvpBlocked, safeBlocked, arenaBlocked, killedBlocked, marineBlocked, levelBlocked, farBlocked = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			total = total + 1
			if isAlive(plr) then
				alive = alive + 1
				if not getRoot(plr) then
					noRoot = noRoot + 1
				elseif _G.Hunt_NoPvp and not hasPvpOn(plr) then
					pvpBlocked = pvpBlocked + 1
				elseif _G.Hunt_NoSafe and isSafeBlocked(plr) then
					safeBlocked = safeBlocked + 1
				elseif _G.Hunt_NoArena and isArenaBlocked(plr) then
					arenaBlocked = arenaBlocked + 1
				elseif _G.Hunt_NoKilledEnough and (killCounts[plr.Name] or 0) >= (_G.Hunt_KillHopCount or 3) then
					killedBlocked = killedBlocked + 1
				elseif _G.Hunt_NoMarineAlly and LocalPlayer.Team and plr.Team
					and LocalPlayer.Team.Name == "Marines" and plr.Team.Name == "Marines" then
					marineBlocked = marineBlocked + 1
				elseif _G.Hunt_UseLevel then
					local lv = getLevel(plr)
					if lv then
						if lv < _G.Hunt_MinLevel then levelBlocked = levelBlocked + 1 end
					elseif not _G.Hunt_AllowUnknown then
						levelBlocked = levelBlocked + 1
					end
				end
				-- 过滤都过了，再看是不是太远
				if passFilter(plr) and tooFar(plr) then
					farBlocked = farBlocked + 1
				end
			end
		end
	end
	print(string.format("[猎赏] 排查 -> 其他玩家:%d 存活:%d | 无角色:%d PvP挡:%d 安全区挡:%d 竞技场挡:%d 打死过挡:%d 海军挡:%d 等级挡:%d 超距挡:%d",
		total, alive, noRoot, pvpBlocked, safeBlocked, arenaBlocked, killedBlocked, marineBlocked, levelBlocked, farBlocked))
end

local lastTargetName = nil
local lastScanErr = 0
task.spawn(function()
	-- 进服务器后先等一会儿：地图/玩家列表加载完再开始猎赏，避免刚进服就乱飞
	if (_G.Hunt_StartWait or 0) > 0 then
		print("[猎赏] 进服务器后等待 " .. _G.Hunt_StartWait .. " 秒再开始猎赏")
		task.wait(_G.Hunt_StartWait)
	end
	while task.wait(1) do
		if _G.Hunt_Auto then
			-- 用 pcall 包住：选人时万一抛错，也不会把这个线程搞死导致以后永远不猎赏
			local ok, t, count = pcall(resolveTarget)
			if not ok then
				if tick() - lastScanErr > 30 then
					lastScanErr = tick()
					print("[猎赏] 目标扫描异常(已自动继续): " .. tostring(t))
				end
				-- 出错时保持原来的锁定目标，别把锁清掉导致停下不猎
				t, count = currentTarget, 1
			end

			-- 上一个目标超距了：提示一下，本次会自动换成下一个
			if currentTarget and currentTarget ~= t and tooFar(currentTarget) then
				print("[猎赏] " .. currentTarget.Name .. " 距离 "
					.. math.floor(targetDistance(currentTarget) or 0) .. " 米，超过 " .. _G.Hunt_MaxDist .. " 米 -> 换下一个玩家")
			end

			currentTarget = t
			currentTargetName = t and t.Name or nil

			-- 目标变化时打印，方便排查「为什么没自动选到人」
			if t then
				if lastTargetName ~= t.Name then
					lastTargetName = t.Name
					print("[猎赏] 锁定目标: " .. t.Name .. " | 过滤后候选: " .. count
						.. " | 距离: " .. math.floor(targetDistance(t) or 0))
				end
			else
				if lastTargetName ~= nil then
					lastTargetName = nil
					print("[猎赏] 当前无可用目标 | 过滤后候选: 0")
				end
				pcall(diagnose)
			end
		end
	end
end)

-- ==================== 强制项保活 ====================
-- 只负责「保持开启」的项。被手动关掉后最多 5 秒就会自动恢复，并在控制台提示一次。
task.spawn(function()
	while task.wait(5) do
		_G.Hunt_NoPvp = true -- 强制只猎开了战斗模式的玩家

		-- 「自动攻击」按要求保持开启（「自动猎赏」不再强制，以你的开关为准）
		if not _G.Hunt_AutoAttack then
			_G.Hunt_AutoAttack = true
			setUI("Hunt_AutoAttack", true)
			print("[猎赏] 「自动攻击」已自动恢复为开启（保持开启）")
		end
	end
end)

-- ==================== 技能自瞄 (只瞄准锁定的玩家) ====================
-- 移植自 WindUi 的实现，两条 hook 同时上：
-- 1) ReplicatedStorage.Mouse 模块 —— BF 的技能瞄准读的是这个模块，不是标准 Mouse 对象
-- 2) 标准 Mouse 对象 —— hookmetamethod __index，覆盖 Hit/Target/UnitRay/Origin/Direction
-- 两条都指向「当前锁定的那个玩家」，所以技能一定朝他打

-- 当前该瞄的部位（没锁定/没开启就返回 nil，交还原版逻辑）
local function getAimPart()
	if not _G.Hunt_SkillAim then return nil end
	if currentTarget then
		local root = getRoot(currentTarget)
		if root and root.Parent then return root end
	end
	return nil
end

-- ---- 通道1: ReplicatedStorage.Mouse 模块 ----
local mouseModuleHooked = false
local MouseModuleInstance = ReplicatedStorage:FindFirstChild("Mouse")
local MouseModule = nil
if MouseModuleInstance then
	pcall(function() MouseModule = require(MouseModuleInstance) end)
end

if MouseModule and typeof(MouseModule) == "table" then
	pcall(function()
		local realStore = { Hit = rawget(MouseModule, "Hit"), Target = rawget(MouseModule, "Target") }
		local mmt = getrawmetatable(MouseModule)
		if mmt then setreadonly(mmt, false) else mmt = {}; setmetatable(MouseModule, mmt) end

		local origIndex = mmt.__index

		-- 先装好 __index，再清掉原字段：万一中途出错，模块也不会被搞坏
		mmt.__index = function(self, key)
			local part = getAimPart()
			if part then
				if key == "Hit" then return CFrame.new(part.Position) end
				if key == "Target" then return part end
			end
			-- 其余 key 交还原版逻辑
			if type(origIndex) == "function" then return origIndex(self, key) end
			if type(origIndex) == "table" then return origIndex[key] end
			return realStore[key]
		end

		mmt.__newindex = function(self, key, value)
			if key == "Hit" or key == "Target" then
				realStore[key] = value
			else
				rawset(self, key, value)
			end
		end
		setreadonly(mmt, true)

		rawset(MouseModule, "Hit", nil)
		rawset(MouseModule, "Target", nil)
		mouseModuleHooked = true
	end)
end

-- ---- 通道2: 标准 Mouse 对象 ----
local hasCheckCaller = (type(checkcaller) == "function")
local oldIndex
pcall(function()
	oldIndex = hookmetamethod(game, "__index", function(self, key)
		if _G.Hunt_SkillAim and currentTarget and self == Mouse then
			if hasCheckCaller and checkcaller() then
				return oldIndex(self, key)
			end
			local part = getAimPart()
			if part then
				local tp = part.Position
				local cp = Camera.CFrame.Position
				if key == "Hit" then
					return CFrame.new(tp)
				elseif key == "Target" then
					return part
				elseif key == "UnitRay" then
					return Ray.new(cp, (tp - cp).Unit)
				elseif key == "Origin" then
					return cp
				elseif key == "Direction" then
					return (tp - cp).Unit
				end
			end
		end
		return oldIndex(self, key)
	end)
end)

print("[猎赏] 技能自瞄: " .. (mouseModuleHooked and "已 hook ReplicatedStorage.Mouse 模块 + 标准 Mouse" or "未找到 Mouse 模块，仅 hook 标准 Mouse"))

local lastSoru = 0
triggerSoru = function()
	if tick() - lastSoru < 0.5 then return end
	lastSoru = tick()

	-- 只发包，不做其它任何操作（不改角色 CFrame、不点 UI 按钮、不按键）
	-- 冲刺终点直接写在包里的 finalCFrame，所以「冲向锁定目标」靠终点，不靠改朝向
	local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not myRoot then return end

	local dest
	local tRoot = _G.Hunt_SoruAim and currentTarget and getRoot(currentTarget)
	if tRoot then
		dest = (tRoot.CFrame * CFrame.new(0, 0, 3)).Position -- 冲到目标身前 3 格
	else
		dest = myRoot.Position + myRoot.CFrame.LookVector * 40 -- 没目标就往前冲一段
	end

	local startCFrame = myRoot.CFrame
	local finalCFrame = (startCFrame - startCFrame.Position) + dest + Vector3.new(0, myRoot.Size.Y * 1.5, 0)

	pcall(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local commE = remotes and remotes:FindFirstChild("CommE")
		if commE then
			commE:FireServer("Soru", startCFrame, finalCFrame, workspace:GetServerTimeNow(), math.random(1, 999999999))
		end
	end)
end

-- ==================== 自动切换装备 (按类型选武器，可多选) ====================
-- 武器类型 -> ToolTip 白名单（BF 用 ToolTip 区分武器种类）
local WEAPON_TIP_MAP = {
	["果实"] = { "Blox Fruit" },
	["拳法"] = { "Melee", "Fighting" },
	["剑"] = { "Sword" },
	["枪"] = { "Gun" },
}

-- 把勾选的类型拼成 ToolTip 白名单；一个都没勾 = nil(随便)
local function currentWeaponTypes()
	local list = {}
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		if _G.Hunt_Weapons[n] then
			for _, tip in ipairs(WEAPON_TIP_MAP[n]) do
				table.insert(list, tip)
			end
		end
	end
	if #list == 0 then return nil end
	return list
end

local function weaponTypeText()
	local list = {}
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		if _G.Hunt_Weapons[n] then table.insert(list, n) end
	end
	if #list == 0 then return "随便" end
	return table.concat(list, "/")
end

-- 轮换模式：返回「当前该拿的类型」+ 已勾选的类型列表
local function rotationTargetType()
	if not _G.Hunt_RotateWeapon then return nil, nil end
	local list = {}
	for _, n in ipairs(WEAPON_TYPE_NAMES) do
		if _G.Hunt_Weapons[n] then table.insert(list, n) end
	end
	if #list == 0 then return nil, nil end
	local idx = ((_G.Hunt_RotateIndex - 1) % #list) + 1
	return list[idx], list
end

local function toolMatches(tool, types)
	if not tool or not tool:IsA("Tool") then return false end
	if types == nil then return true end -- 随便
	for _, t in ipairs(types) do
		if tool.ToolTip == t then return true end
	end
	return false
end

getBackpackTools = function()
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if not backpack then return {} end
	local list = {}
	for _, item in ipairs(backpack:GetChildren()) do
		if item:IsA("Tool") then table.insert(list, item) end
	end
	return list
end

local lastEquipLog = 0
local lastEquipName = nil
ensureEquipped = function()
	if not _G.Hunt_AutoEquip then return end

	local char = LocalPlayer.Character
	if not char then return end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	-- 轮换模式 -> 只认当前轮到的那个类型；否则用勾选的白名单
	local desiredType = rotationTargetType()
	local types
	if desiredType then
		types = WEAPON_TIP_MAP[desiredType]
	else
		types = currentWeaponTypes()
	end

	-- 手上已经拿着了：类型对就不动，类型不对就换
	local held = char:FindFirstChildOfClass("Tool")
	if held and toolMatches(held, types) then return end

	-- 从背包装一个匹配的类型
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if not backpack then return end

	for _, item in ipairs(backpack:GetChildren()) do
		if toolMatches(item, types) then
			local ok = pcall(function() hum:EquipTool(item) end)
			-- 只在真正换了一把的时候打印，不刷屏
			if item.Name ~= lastEquipName then
				lastEquipName = item.Name
				print("[猎赏] 切换装备: " .. item.Name .. " (" .. tostring(item.ToolTip) .. ")"
					.. (desiredType and (" <-轮换:" .. desiredType) or "") .. (ok and "" or " EquipTool报错"))
			end
			return
		end
	end

	if tick() - lastEquipLog > 10 then
		lastEquipLog = tick()
		print("[猎赏] 自动装备失败: 背包里没有「" .. (desiredType or weaponTypeText()) .. "」类型的武器")
	end
end

task.spawn(function()
	while task.wait(0.5) do
		ensureEquipped()
	end
end)

-- ==================== 阵营 (换服后自动选海盗/海军) ====================
local TEAM_MAP = {
	["海盗"] = "Pirates",
	["海军"] = "Marines",
}

-- 读当前阵营：优先 Data.Team，其次 Roblox Team
local function getCurrentTeam()
	local ok, v = pcall(function() return LocalPlayer.Data.Team.Value end)
	if ok and v and v ~= "" then return v end
	local t = LocalPlayer.Team
	return t and t.Name or nil
end

applyTeam = function(force)
	local want = TEAM_MAP[_G.Hunt_Team]
	if not want then return end
	if not force and getCurrentTeam() == want then return end

	pcall(function()
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local commF = remotes and remotes:FindFirstChild("CommF_")
		if commF then commF:InvokeServer("SetTeam", want) end
	end)
	print("[猎赏] 切换阵营: " .. _G.Hunt_Team .. " (" .. want .. ")")
end

-- 脚本加载/换服后自动选：持续巡检，阵营不对就切（连续失败 5 次后停手，避免刷包）
task.spawn(function()
	local announced = false
	local fails = 0
	while true do
		task.wait(3)
		local want = TEAM_MAP[_G.Hunt_Team]
		if not want then
			announced = false
			fails = 0
		elseif getCurrentTeam() == want then
			if not announced then
				print("[猎赏] 阵营已是 " .. _G.Hunt_Team .. "，无需切换")
				announced = true
			end
			fails = 0
		elseif fails < 5 then
			fails = fails + 1
			applyTeam(true)
		end
	end
end)

-- ==================== 自动武装色 / 自动见闻色 / 自动V3 / 自动V4 ====================
-- 武装色: 角色身上没有 HasBuso 标记就补一次
task.spawn(function()
	while task.wait(2) do
		if _G.Hunt_AutoHaki then
			local char = LocalPlayer.Character
			if char and not char:FindFirstChild("HasBuso") then
				pcall(function()
					local remotes = ReplicatedStorage:FindFirstChild("Remotes")
					local commF = remotes and remotes:FindFirstChild("CommF_")
					if commF then commF:InvokeServer("Buso") end
				end)
			end
		end
	end
end)

-- 见闻色 (Ken): CommE 发包开启。
-- Ken 在游戏里有持续时间的，而且被攻击/放技能/瞬步/死亡重生都会被打断，
-- 所以刷新必须够快（0.5 秒一次），否则断了要等下一轮才补回来，看起来就是「开了又消失」。
task.spawn(function()
	while task.wait(0.5) do
		if _G.Hunt_AutoKen then
			pcall(function()
				local remotes = ReplicatedStorage:FindFirstChild("Remotes")
				local commE = remotes and remotes:FindFirstChild("CommE")
				if commE then commE:FireServer("Ken", true) end
			end)
		end
	end
end)

-- V3: CommE 触发 ActivateAbility
task.spawn(function()
	while task.wait(1) do
		if _G.Hunt_AutoV3 then
			pcall(function()
				local remotes = ReplicatedStorage:FindFirstChild("Remotes")
				local commE = remotes and remotes:FindFirstChild("CommE")
				if commE then commE:FireServer("ActivateAbility") end
			end)
		end
	end
end)

-- V4: 背包里的 Awakening 工具
task.spawn(function()
	while task.wait(1) do
		if _G.Hunt_AutoV4 then
			pcall(function()
				local backpack = LocalPlayer:FindFirstChild("Backpack")
				local awakening = backpack and backpack:FindFirstChild("Awakening")
				local rf = awakening and awakening:FindFirstChild("RemoteFunction")
				if rf then rf:InvokeServer(true) end
			end)
		end
	end
end)

-- ==================== 自动释放技能 (按当前手持武器类型) ====================
local KEY_CODES = {
	Z = Enum.KeyCode.Z,
	X = Enum.KeyCode.X,
	C = Enum.KeyCode.C,
	V = Enum.KeyCode.V,
	F = Enum.KeyCode.F,
}

-- 手持武器的 ToolTip -> 武器类型
local TIP_TO_TYPE = {
	["Blox Fruit"] = "果实",
	["Melee"] = "拳法",
	["Fighting"] = "拳法",
	["Sword"] = "剑",
	["Gun"] = "枪",
}

-- 当前手持武器的类型名（拿不出来就返回 nil）
local function heldTypeName()
	local char = LocalPlayer.Character
	local held = char and char:FindFirstChildOfClass("Tool")
	if not held then return nil end
	return TIP_TO_TYPE[held.ToolTip]
end

-- 该类型下勾选要放的技能键
local function keysForType(typeName)
	local list = {}
	if not typeName or not TYPE_SKILL_KEYS[typeName] then return list end
	for _, k in ipairs(TYPE_SKILL_KEYS[typeName]) do
		if _G.Hunt_TypeSkills[typeName][k] then table.insert(list, k) end
	end
	return list
end

-- 汇总显示用
local function enabledSkillText()
	local parts = {}
	for _, tn in ipairs(WEAPON_TYPE_NAMES) do
		local ks = keysForType(tn)
		if #ks > 0 then
			table.insert(parts, tn .. ":" .. table.concat(ks, ""))
		end
	end
	if #parts == 0 then return "无" end
	return table.concat(parts, " ")
end

local lastSkill = 0
local lastSkillLog = 0
pressSkills = function(force)
	if not _G.Hunt_AutoSkill then return end
	if _G.Hunt_Fleeing then return end -- 逃生期间不放技能
	-- 跳服前在天上等待期间也不放技能（到处乱放技能会暴露位置/打断躲着等这场架打完）
	if _G.Hunt_HopSkyTimer or _G.Hunt_HopSkyEmpty then return end
	if not force and tick() - lastSkill < _G.Hunt_SkillInterval then return end
	lastSkill = tick()

	-- 保险：放技能前确保手上有东西
	ensureEquipped()

	local char = LocalPlayer.Character
	local typeName = heldTypeName()
	local held = char and char:FindFirstChildOfClass("Tool")
	-- 只放「当前手里这把武器」的技能
	local keys = keysForType(typeName)

	-- 手上拿着东西但 ToolTip 没映射到（例如改版过的新武器）：退回按 Z/X，别完全不放技能
	if #keys == 0 and typeName == nil and held then
		keys = { "Z", "X" }
	end

	if tick() - lastSkillLog > 5 then
		lastSkillLog = tick()
		print("[猎赏] 释放技能: " .. (typeName or "未知类型") .. " -> " .. (#keys > 0 and table.concat(keys, "") or "无")
			.. " | 手持: " .. (held and (held.Name .. " [" .. tostring(held.ToolTip) .. "]") or "空手"))
	end

	if #keys == 0 then return end

	task.spawn(function()
		for _, k in ipairs(keys) do
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, KEY_CODES[k], false, game)
				task.wait(0.03)
				VirtualInputManager:SendKeyEvent(false, KEY_CODES[k], false, game)
			end)
			task.wait(0.05)
		end

		-- 这一轮技能放完了 -> 轮到下一把武器，并立刻换过去
		if _G.Hunt_RotateWeapon then
			_G.Hunt_RotateIndex = _G.Hunt_RotateIndex + 1
			ensureEquipped()
		end
	end)
end

-- 每 N 秒自动瞬步（逃生期间、跳服前飞天等待期间都暂停，否则会往目标方向冲出去）
task.spawn(function()
	while task.wait(1) do
		if _G.Hunt_Auto and _G.Hunt_AutoSoru and not _G.Hunt_Fleeing
			and not (_G.Hunt_HopSkyTimer or _G.Hunt_HopSkyEmpty) then
			if tick() - lastSoru >= _G.Hunt_SoruInterval then
				pcall(triggerSoru) -- 包一层：瞬步里万一出错，也不会把这个循环搞死导致以后都不瞬步
			end
		end
	end
end)

-- ==================== 自动攻击 ====================
local lastAttack = 0
local function attackTarget(plr)
	if not _G.Hunt_AutoAttack then return end
	if tick() - lastAttack < 0.12 then return end
	lastAttack = tick()

	local char = LocalPlayer.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart")
	if not myRoot then return end

	local tchar = plr.Character
	local tRoot = tchar and tchar:FindFirstChild("HumanoidRootPart")
	local tHum = tchar and tchar:FindFirstChildOfClass("Humanoid")
	if not tRoot or not tHum or tHum.Health <= 0 then return end

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local net = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
	if not net then return end
	local RA = net:FindFirstChild("RE/RegisterAttack")
	local RH = net:FindFirstChild("RE/RegisterHit")
	if not RA or not RH then return end

	-- 把目标身上所有部位打包，命中率更高
	local hits = {}
	for _, part in ipairs(tchar:GetChildren()) do
		if part:IsA("BasePart") then
			table.insert(hits, { tchar, part })
		end
	end
	if #hits == 0 then return end

	pcall(function()
		RA:FireServer(0.3)
		RH:FireServer(tRoot, hits)
	end)

	-- 记下这个对手，跳服判定会参考（30 秒内有交手就不算战斗结束）
	recentFoes[plr.Name] = tick()
end

-- ==================== 飞行 + 低血逃生 + 贴身瞬步 ====================
local fleeing = false
local fleeBaseY = 0
local fleeStart = 0
local skyBaseY = nil -- 「准备跳服 -> 飞天等待」时的起始高度

local lastHbErr = 0
local function huntTick(dt)
	local char = LocalPlayer.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not myRoot or not hum then return end

	-- 无碰撞，避免卡建筑/卡在目标身上
	for _, v in ipairs(char:GetDescendants()) do
		if v:IsA("BasePart") and v.CanCollide then v.CanCollide = false end
	end

	-- ===== 低血逃生：直线上飞，满血自动恢复狩猎 =====
	if _G.Hunt_AutoFlee and hum.Health > 0 then
		local hpPct = (hum.Health / hum.MaxHealth) * 100

		if not fleeing and hpPct <= _G.Hunt_FleeHP then
			fleeing = true
			_G.Hunt_Fleeing = true -- 广播给其他循环（瞬步/技能会暂停）
			fleeBaseY = myRoot.Position.Y
			fleeStart = tick()
			print("[猎赏] 血量 " .. math.floor(hpPct) .. "% -> 向上逃生 " .. _G.Hunt_FleeHeight .. " 米，暂停猎赏")
		elseif fleeing then
			local elapsed = tick() - fleeStart
			local recovered = hpPct >= _G.Hunt_FleeRecover
			-- 兜底1：飞够时间且血量高于触发线 -> 恢复猎赏
			local timeout = (elapsed >= _G.Hunt_FleeMaxTime) and hpPct > _G.Hunt_FleeHP
			-- 兜底2：再久也强制恢复（血量一直不涨时会永远挂在天上站着不动）
			local hardStop = elapsed >= _G.Hunt_FleeMaxTime * 3
			if recovered or timeout or hardStop then
				fleeing = false
				_G.Hunt_Fleeing = false
				print("[猎赏] 血量 " .. math.floor(hpPct) .. "% -> " .. (recovered and "已恢复，结束逃生，自动恢复猎赏"
					or (timeout and "逃生超时，恢复猎赏" or "逃生过久强制恢复猎赏（血量一直没涨）")))
			end
		end

		if fleeing then
			-- 从触发点往上飞 Hunt_FleeHeight 米，到顶就悬停
			local ceiling = fleeBaseY + _G.Hunt_FleeHeight
			if myRoot.Position.Y < ceiling then
				local rot = myRoot.CFrame - myRoot.Position
				local step = math.min(_G.Hunt_FlySpeed * dt, ceiling - myRoot.Position.Y)
				myRoot.CFrame = CFrame.new(myRoot.Position + Vector3.new(0, step, 0)) * rot
				myRoot.Velocity = Vector3.new(0, 0, 0)
				myRoot.RotVelocity = Vector3.new(0, 0, 0)
			end
			return -- 逃生期间不打、不放技能
		end
	else
		if fleeing then
			fleeing = false
			_G.Hunt_Fleeing = false
		end
	end

	-- ===== 准备跳服：先飞到天上等（躲开战斗，等这场架打完再跳） =====
	if not _G.Hunt_HopSkyUp then
		-- 功能被关掉了：立刻停止飞天等待
		_G.Hunt_HopSkyTimer = false
		_G.Hunt_HopSkyEmpty = false
	end
	local skyWaiting = _G.Hunt_HopSkyTimer or _G.Hunt_HopSkyEmpty
	if skyWaiting and not fleeing and hum.Health > 0 then
		if not skyBaseY then skyBaseY = myRoot.Position.Y end -- 记下起始高度，之后按它算上限
		local ceiling = skyBaseY + _G.Hunt_HopSkyHeight
		if myRoot.Position.Y < ceiling then
			local rot = myRoot.CFrame - myRoot.Position
			local step = math.min(_G.Hunt_FlySpeed * dt, ceiling - myRoot.Position.Y)
			myRoot.CFrame = CFrame.new(myRoot.Position + Vector3.new(0, step, 0)) * rot
			myRoot.Velocity = Vector3.new(0, 0, 0)
			myRoot.RotVelocity = Vector3.new(0, 0, 0)
		end
		return -- 在天上等待跳服期间：不放技能、不攻击（躲着等这场架打完再跳）
	end
	if not skyWaiting then skyBaseY = nil end

	-- ===== 正常狩猎 =====
	if not _G.Hunt_Auto or not currentTarget then return end

	local tRoot = getRoot(currentTarget)
	if not tRoot then return end

	local targetPos = tRoot.Position + Vector3.new(0, _G.Hunt_StopDist, 0)
	local dist = (targetPos - myRoot.Position).Magnitude

	if dist > 1 then
		local moveDist = math.min(_G.Hunt_FlySpeed * dt, dist)
		local dir = (targetPos - myRoot.Position).Unit
		local rot = myRoot.CFrame - myRoot.Position -- 保留当前朝向
		myRoot.CFrame = CFrame.new(myRoot.Position + dir * moveDist) * rot
		myRoot.Velocity = Vector3.new(0, 0, 0)
		myRoot.RotVelocity = Vector3.new(0, 0, 0)
	end

	-- 放技能/攻击的范围放宽一点：原来只在贴身 6 米内才放，追人途中经常一直不放技能
	if dist <= _G.Hunt_StopDist + 20 then
		pressSkills()
		attackTarget(currentTarget)
	end

	-- 贴到身边了才瞬步
	if dist <= _G.Hunt_StopDist + 6 then
		triggerSoru()
	end
end

-- 用 pcall 包住整帧逻辑：某一帧出错也不会把飞行/攻击/技能整条链停掉（出错限频打印，方便排查）
RunService.Heartbeat:Connect(function(dt)
	local ok, err = pcall(huntTick, dt)
	if not ok and tick() - lastHbErr > 10 then
		lastHbErr = tick()
		print("[猎赏] 飞行/猎赏循环异常(已自动继续): " .. tostring(err))
	end
end)

-- ==================== 同一个玩家打死 N 次 -> 自动换服 / 过滤 ====================
-- 反复打同一个人收益会越来越低（他身上的赏金已经掉光了），所以打死 N 次就换服找新目标；
-- 同时这种人也会被目标过滤跳过（见 passFilter）。
task.spawn(function()
	while task.wait(0.5) do
		local now = tick()
		for name, t in pairs(recentFoes) do
			if now - t <= 10 then -- 10 秒内交过手，他死了就算我们打死的
				local plr = Players:FindFirstChild(name)
				local char = plr and plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local alive = hum ~= nil and hum.Health > 0

				if killAlive[name] == true and not alive then
					killAlive[name] = false
					killCounts[name] = (killCounts[name] or 0) + 1
					print("[猎赏] 已打死 " .. name .. " " .. killCounts[name] .. " 次")

					if _G.Hunt_KillHop and killCounts[name] >= _G.Hunt_KillHopCount then
						killCounts[name] = 0 -- 归零，避免重复触发
						print("[猎赏] " .. name .. " 已打死 " .. _G.Hunt_KillHopCount
							.. " 次（赏金收益变低）-> 自动换服务器")
						_G.Hunt_ForceHop = true
					end
				else
					killAlive[name] = alive
				end
			end
		end
	end
end)

-- ==================== 自动跳服务器 (1:1 移植自 WindUI 的服务器浏览器扫描) ====================
-- 真正的扫描逻辑：任何一步报错都由外层 serverHop 兜住，不会把 IsServerHopping 卡死

-- 传送 + 验证：发包成功 ≠ 真的换服，3 秒内 JobId 变了才算跳成功
local function teleportAndVerify(doTeleport)
	local jobBefore = game.JobId
	local ok = pcall(doTeleport)
	if not ok then return false end
	local t0 = tick()
	while tick() - t0 < 3 do
		if game.JobId ~= jobBefore then return true end
		task.wait(0.2)
	end
	return false
end

-- 兜底跳服：走 Roblox 公开服务器列表 + TeleportService，完全不依赖游戏内的 ServerBrowser 界面。
-- 用于「界面里扫不到服务器」或「点了传送但没真的换服」的情况
local function hopByApi()
	local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
		.. "/servers/Public?sortOrder=Asc&limit=100&excludeFullGames=true"

	local ok, body = pcall(function() return game:HttpGet(url) end)
	if not ok or type(body) ~= "string" or body == "" then
		print("[猎赏] HTTP 兜底: 拿服务器列表失败 -> " .. tostring(body))
		return false
	end

	local ok2, data = pcall(function() return HttpService:JSONDecode(body) end)
	if not ok2 or type(data) ~= "table" or type(data.data) ~= "table" then
		print("[猎赏] HTTP 兜底: 服务器列表解析失败")
		return false
	end

	local list, total = {}, 0
	for _, srv in ipairs(data.data) do
		local job = srv.id
		local playing = srv.playing or 0
		local maxP = srv.maxPlayers or 12
		if job and job ~= game.JobId and playing < maxP then
			total = total + 1
			if playing >= (_G.G_HopMinPlayers or 1) and playing <= (_G.G_HopMaxPlayers or 12) then
				table.insert(list, { Job = job, Players = playing })
			end
		end
	end

	if #list == 0 then
		print("[猎赏] HTTP 兜底: " .. total .. " 个有空位的服务器，但没有符合人数条件("
			.. _G.G_HopPlayerRange .. ")的")
		return false
	end

	-- 同样是从人数最少的开始逐个试，跳不进去就换下一个
	table.sort(list, function(a, b) return a.Players < b.Players end)
	print("[猎赏] HTTP 兜底: 找到 " .. #list .. " 个候选 | 这条路没有区域/赏金过滤")
	queueAutoReload() -- 先排队再传送

	local tried = 0
	for _, cand in ipairs(list) do
		tried = tried + 1
		print("[猎赏] HTTP 兜底 尝试第 " .. tried .. " 个: " .. cand.Job .. "（" .. cand.Players .. " 人）")
		if teleportAndVerify(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, cand.Job, LocalPlayer)
		end) then
			print("[猎赏] HTTP 兜底传送成功，正在传送...")
			return true
		end
		print("[猎赏] HTTP 兜底: 这个也没跳进去 -> 换下一个服务器")
		if tried >= 5 then
			print("[猎赏] HTTP 兜底: 试了 " .. tried .. " 个都不行 -> 本轮放弃，稍后重试")
			break
		end
	end
	return false
end

local function doServerHop()
	if getgenv().IsServerHopping == true then return false end
	getgenv().IsServerHopping = true

	local PlayerGui = LocalPlayer.PlayerGui
	if not PlayerGui:FindFirstChild("ServerBrowser") then
		print("[猎赏] 没找到 ServerBrowser 界面 -> 改用 HTTP 服务器列表兜底")
		local apiOk = hopByApi()
		getgenv().IsServerHopping = false
		return apiOk
	end

	PlayerGui.ServerBrowser.Enabled = true
	task.wait(0.1)

	local Filters = PlayerGui.ServerBrowser.Frame:FindFirstChild("Filters")
	local SearchRegion = Filters and Filters:FindFirstChild("SearchRegion")
	local TextBox = SearchRegion and SearchRegion:FindFirstChild("TextBox")

	if not TextBox then
		print("[猎赏] ServerBrowser 里找不到区域输入框 -> 改用 HTTP 服务器列表兜底")
		local apiOk = hopByApi()
		getgenv().IsServerHopping = false
		return apiOk
	end

	TextBox.Text = _G.G_ServerRegion

	-- 展开完整列表
	local Full = Filters and Filters:FindFirstChild("Full")
	local FullCheck = Full and Full:FindFirstChild("Check")
	if FullCheck then
		FullCheck.Text = "\226\156\148\239\184\143"
		task.wait(0.1)
	end

	local ScrollingFrame = PlayerGui.ServerBrowser.Frame.ScrollingFrame
	local FakeScroll = PlayerGui.ServerBrowser.Frame.FakeScroll
	local Inside = FakeScroll.Inside

	-- 滚动列表，让所有服务器条目加载出来
	task.spawn(function()
		while getgenv().IsServerHopping do
			ScrollingFrame.CanvasPosition = Vector2.new(0, math.random(100, 7000))
			task.wait(0.3)
		end
	end)

	task.wait()

	local currentJobId = game.JobId
	local ServerBrowserRemote = ReplicatedStorage:WaitForChild("__ServerBrowser")

	print("[猎赏] 扫描服务器 | 区域: " .. _G.G_ServerRegion
		.. " | 人数: " .. _G.G_HopPlayerRange .. " | 赏金: " .. _G.G_HopBountyRange)

	-- 先滚动几轮把服务器列表尽量加载全，收集所有符合条件的候选，再挑「人数最少」的那个加入
	--（已满人的服务器在上面的 IsServerAllowed 里就被挡掉了，不会去挤）
	local candidates = {} -- jobId -> info
	local rounds = 0
	while getgenv().IsServerHopping and rounds < 12 do
		rounds = rounds + 1
		for _, template in ipairs(Inside:GetChildren()) do
			if template.Name == "Template" then
				local joinButton = template:FindFirstChild("Join")
				local textLabel = template:FindFirstChild("TextLabel")
				local info = textLabel and ParseServerInfo(textLabel.Text)

				if joinButton and info and IsServerAllowed(info) then
					local job = joinButton:GetAttribute("Job")
					if job then
						job = tostring(job)
						if job:find("-", 1, true) and job ~= currentJobId then
							local old = candidates[job]
							if not old or info.Players < old.Players then
								candidates[job] = info
							end
						end
					end
				end
			end
		end
		task.wait(0.3)
	end

	-- 选人数最少的那个
	local bestJob, bestInfo, candCount = nil, nil, 0
	for job, info in pairs(candidates) do
		candCount = candCount + 1
		if not bestInfo or info.Players < bestInfo.Players then
			bestJob, bestInfo = job, info
		end
	end

	if not bestJob then
		print("[猎赏] 界面里没扫到符合条件(人数/赏金/满人)的服务器 -> 改用 HTTP 服务器列表兜底")
		local apiOk = hopByApi()
		getgenv().IsServerHopping = false
		return apiOk
	end

	print("[猎赏] 扫到 " .. candCount .. " 个可用服务器 -> 选人数最少的: 地区 " .. tostring(bestInfo.Region)
		.. " | 人数 " .. bestInfo.Players .. "/" .. bestInfo.MaxPlayers
		.. " | 赏金 " .. FormatNumber(bestInfo.Bounty))

	-- 先把「传送后自动重跑脚本」排进队列，再发起传送
	queueAutoReload()

	local jobBefore = game.JobId
	local success = pcall(function()
		ServerBrowserRemote:InvokeServer("teleport", bestJob)
	end)
	if not success then
		success = pcall(function()
			ServerBrowserRemote:InvokeServer("teleport", bestJob)
		end)
	end

	-- 发包成功不代表真的换服：等 3 秒看 JobId 有没有变，没变就走 HTTP 兜底再传送一次
	if success then
		local t0 = tick()
		while tick() - t0 < 3 do
			if game.JobId ~= jobBefore then
				print("[猎赏] 跳服成功，正在传送...")
				return true
			end
			task.wait(0.2)
		end
		print("[猎赏] 游戏内跳服没生效（还停在原服务器）-> 改用 HTTP 服务器列表兜底")
	else
		print("[猎赏] 游戏内跳服发包失败 -> 改用 HTTP 服务器列表兜底")
	end

	local apiOk = hopByApi()
	getgenv().IsServerHopping = false
	task.wait(0.3)
	return apiOk
end

-- 外层包装：用 pcall 包住扫描，异常也不会把跳服功能卡死（换服后由执行器的自动执行重跑脚本）
local function serverHop()
	local ok, result = pcall(doServerHop)
	getgenv().IsServerHopping = false -- 无论成功还是报错都清掉，否则以后都跳不了服
	if not ok then
		print("[猎赏] 跳服异常: " .. tostring(result))
		return false
	end
	return result == true
end

-- 是否正在战斗中：逃生中 / 手动锁了人 / 刚出过手 / 30 秒内交手过的对手还活着在附近
-- 注意：不能用「锁定了目标」当战斗判据 —— 猎赏时永远都锁着人，会导致每次跳服都干等到超时
local function inCombat()
	if _G.Hunt_Fleeing then return true end
	if _G.Hunt_Target and _G.Hunt_Target ~= "" then return true end
	if tick() - lastAttack < 5 then return true end

	local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if myRoot then
		local now = tick()
		for name, t in pairs(recentFoes) do
			if now - t > RECENT_FOE_TIME then
				recentFoes[name] = nil -- 超过 30 秒没再交手，视为这场架结束
			else
				local plr = Players:FindFirstChild(name)
				if plr and isAlive(plr) then
					local root = getRoot(plr)
					if root and (root.Position - myRoot.Position).Magnitude <= (_G.Hunt_MaxDist or 10000) then
						return true
					end
				end
			end
		end
	end
	return false
end

-- 现在能不能跳服：手动跳服不等待；开了「等战斗结束」就先确认战斗真的结束了
-- （连查两次是为了避开目标扫描每秒一次的空档，避免刚打完一秒就被判定成结束）
-- waitSince：从什么时候开始等这场战斗结束；等满 Hunt_HopCombatWait 秒还没结束就照跳，
-- 避免碰上「一直被判定成战斗中」的情况（对手一直贴着）导致永远不跳服。
local function combatWaitExpired(waitSince)
	local limit = _G.Hunt_HopCombatWait or 60
	return waitSince ~= nil and limit > 0 and (tick() - waitSince) >= limit
end

local function canHopNow(force, waitSince)
	if force or not _G.Hunt_HopWaitCombat then return true end
	if combatWaitExpired(waitSince) then return true end
	if inCombat() then return false end
	task.wait(2)
	return not inCombat()
end

task.spawn(function()
	local waitingCombat = false
	local combatWaitSince = nil -- 从什么时候开始等战斗结束（等满 Hunt_HopCombatWait 秒就照跳）
	while task.wait(1) do
		local hop, force = false, false
		if _G.Hunt_ForceHop then
			-- 手动点「立即跳服务器」不等待，直接跳
			_G.Hunt_ForceHop = false
			hop, force = true, true
		elseif _G.Hunt_AutoHop then
			if not _G.Hunt_HopTimer then _G.Hunt_HopTimer = tick() end
			if tick() - _G.Hunt_HopTimer >= _G.Hunt_HopInterval then hop = true end
		else
			_G.Hunt_HopTimer = tick()
		end

		if hop then
			-- 要跳服了：先飞到天上等（躲开战斗，等这场架打完再跳）
			if _G.Hunt_HopSkyUp and not (_G.Hunt_HopSkyTimer or _G.Hunt_HopSkyEmpty) then
				_G.Hunt_HopSkyTimer = true
				skyBaseY = nil -- 让飞行循环重新记起始高度
				print("[猎赏] 准备跳服 -> 飞到天上 " .. _G.Hunt_HopSkyHeight .. " 米等待")
			end
			if canHopNow(force, combatWaitSince) then
				if combatWaitExpired(combatWaitSince) then
					print("[猎赏] 已等战斗结束 " .. (_G.Hunt_HopCombatWait or 60) .. " 秒仍未结束 -> 直接跳服")
				elseif waitingCombat then
					print("[猎赏] 战斗结束 -> 开始跳服")
				end
				waitingCombat = false
				combatWaitSince = nil
				print("[猎赏] 跳服务器中...")
				local hopOk = serverHop()
				if hopOk then
					_G.Hunt_HopTimer = tick()
				else
					-- 传送失败(含服务器拒绝 / 没找到空位)就 20 秒后重试，不用再干等一个完整间隔
					_G.Hunt_HopTimer = tick() - _G.Hunt_HopInterval + 20
				end
				-- 不管成功失败都先解除飞天等待：
				-- 传送成功的话马上就换服了；失败的话要下来继续猎赏，否则会一直挂在天上不干活
				if _G.Hunt_HopSkyTimer then
					_G.Hunt_HopSkyTimer = false
					if not hopOk then print("[猎赏] 这轮没跳成功 -> 从天上下来继续猎赏，稍后重试") end
				end
			elseif not waitingCombat then
				-- 到点了但还在打：不跳，等这场架打完再跳（提前跳会丢掉这单赏金）
				waitingCombat = true
				combatWaitSince = tick()
				print("[猎赏] 到跳服时间了，但战斗还没结束 -> 打完再跳，最多等 "
					.. (_G.Hunt_HopCombatWait or 60) .. " 秒")
			end
		else
			waitingCombat = false
			combatWaitSince = nil
			-- 没有待处理的跳服了（关掉了自动跳服 / 本轮已结束）：从天上下来继续猎赏
			if _G.Hunt_HopSkyTimer then
				_G.Hunt_HopSkyTimer = false
				print("[猎赏] 当前没有待跳服 -> 从天上下来继续猎赏")
			end
		end
	end
end)

-- ==================== 没可猎目标 -> 自动跳服 ====================
-- 判定方式改成「选不出目标」：没开战斗模式的人、全被过滤掉、全都太远，都算没得猎
task.spawn(function()
	task.wait(25) -- 等新服务器玩家列表加载完，别刚进来就跳走
	local emptySince = nil
	local emptyWaitCombat = false
	local emptyCombatSince = nil -- 从什么时候开始等战斗结束（等满 Hunt_HopCombatWait 秒就照跳）
	while task.wait(2) do
		local char = LocalPlayer.Character
		local myRoot = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local selfAlive = myRoot ~= nil and hum ~= nil and hum.Health > 0

		local noTarget = false
		if _G.Hunt_HopIfEmpty and _G.Hunt_Auto and selfAlive then
			noTarget = (resolveTarget() == nil)
		end

		if noTarget then
			if not emptySince then
				emptySince = tick()
				print("[猎赏] 服务器里没有可猎目标（没开战斗模式/全被过滤），开始计时 " .. _G.Hunt_EmptyWait .. " 秒")
			elseif tick() - emptySince >= _G.Hunt_EmptyWait then
				-- 到期了 = 准备跳服：先飞到天上等
				if _G.Hunt_HopSkyUp and not (_G.Hunt_HopSkyTimer or _G.Hunt_HopSkyEmpty) then
					_G.Hunt_HopSkyEmpty = true
					skyBaseY = nil -- 让飞行循环重新记起始高度
					print("[猎赏] 准备跳服 -> 飞到天上 " .. _G.Hunt_HopSkyHeight .. " 米等待")
				end
				if canHopNow(false, emptyCombatSince) then
					if combatWaitExpired(emptyCombatSince) then
						print("[猎赏] 空服判定到期，已等战斗结束 " .. (_G.Hunt_HopCombatWait or 60) .. " 秒仍未结束 -> 直接跳服")
					end
					emptyWaitCombat = false
					emptyCombatSince = nil
					emptySince = nil
					print("[猎赏] 持续 " .. _G.Hunt_EmptyWait .. " 秒没有可猎目标 -> 切换服务器")
					local hopOk = serverHop()
					-- 不管成功失败都先解除飞天等待：跳成了马上换服；没跳成要下来继续猎，别一直挂天上
					if _G.Hunt_HopSkyEmpty then
						_G.Hunt_HopSkyEmpty = false
						if not hopOk then print("[猎赏] 这轮没跳成功 -> 从天上下来继续猎赏，稍后重试") end
					end
					task.wait(30) -- 等传送完成，避免重复触发
				elseif not emptyWaitCombat then
					-- 判定到期但还在打（或刚交手 30 秒内）：等这场架打完再跳，别提前跳走丢赏金
					emptyWaitCombat = true
					emptyCombatSince = tick()
					print("[猎赏] 空服判定到期，但战斗还没结束 -> 打完再跳，最多等 "
						.. (_G.Hunt_HopCombatWait or 60) .. " 秒")
				end
			end
		else
			if emptySince then
				print("[猎赏] 已经有可猎目标，取消跳服")
			end
			emptySince = nil
			emptyWaitCombat = false
			emptyCombatSince = nil
			-- 不跳服了就取消飞天等待，下去继续猎
			if _G.Hunt_HopSkyEmpty then
				_G.Hunt_HopSkyEmpty = false
				print("[猎赏] 取消跳服 -> 从天上下来继续猎赏")
			end
		end
	end
end)

print(string.rep("=", 40))
print("  " .. SCRIPT_NAME .. " 已加载")
print("  配置: " .. (not hasFileAPI and "执行器不支持文件读写(无法保存)"
	or (configLoaded and ("已读取 " .. CONFIG_FILE) or "无存档，使用默认值"))
	.. (_G.Hunt_AutoSave and " | 自动保存: 开" or " | 自动保存: 关"))
print("  自动执行(一键全开): " .. (_G.Hunt_AutoRun and "开" or "关"))
print("  换服后自动重跑脚本: " .. (_G.AutoExecute and "开" or "关")
	.. (type(queue_on_teleport) == "function" and " (queue_on_teleport 可用)" or " | 当前执行器不支持 queue_on_teleport"))
print("  等级过滤: " .. (_G.Hunt_UseLevel and (">= " .. _G.Hunt_MinLevel) or "关闭"))
print("  进服务器等待: " .. _G.Hunt_StartWait .. " 秒后才开始猎赏")
print("  过滤: " .. (_G.Hunt_NoSafe and "排除安全区 " or "") .. (_G.Hunt_NoArena and "排除竞技场 " or "") .. (_G.Hunt_NoKilledEnough and ("排除已打死 " .. _G.Hunt_KillHopCount .. " 次的 " ) or "") .. "只猎开战斗模式(强制) " .. (_G.Hunt_NoMarineAlly and "排除海军盟友 " or "") .. "| 换人距离: " .. _G.Hunt_MaxDist .. " 米")
print("  瞬步: CommE 发包(冲向锁定目标) 每 " .. _G.Hunt_SoruInterval .. " 秒")
print("  技能: " .. enabledSkillText() .. " | 间隔 " .. _G.Hunt_SkillInterval .. " 秒")
print("  飞行: " .. _G.Hunt_FlySpeed .. " | 跳服: 每 " .. _G.Hunt_HopInterval .. " 秒 (ServerBrowser 扫描)"
	.. " | " .. (_G.Hunt_HopWaitCombat and ("等战斗结束才跳(最多 " .. _G.Hunt_HopCombatWait .. " 秒)") or "到点就跳"))
print("  跳服筛选: 区域 " .. _G.G_ServerRegion .. " | 人数 " .. _G.G_HopPlayerRange
	.. " | 赏金 " .. _G.G_HopBountyRange .. " (" .. FormatNumber(_G.G_HopMinBounty) .. " - " .. FormatNumber(_G.G_HopMaxBounty) .. ")")
print("  自动装备: " .. (_G.Hunt_AutoEquip and "开" or "关") .. " | 武器类型: " .. weaponTypeText() .. " | 背包工具数: " .. #getBackpackTools())
print("  霸气/种族: " .. (_G.Hunt_AutoHaki and "武装色 " or "") .. (_G.Hunt_AutoKen and "见闻色 " or "") .. (_G.Hunt_AutoV3 and "V3 " or "") .. (_G.Hunt_AutoV4 and "V4" or "") .. " (全程开启)")
print("  自瞄: " .. (_G.Hunt_SkillAim and "技能 " or "") .. (_G.Hunt_SoruAim and "瞬步" or "") .. " -> 只瞄锁定目标")
print("  武器轮换: " .. (_G.Hunt_RotateWeapon and "技能放完自动换下一把" or "关"))
print("  空服跳服: " .. (_G.Hunt_HopIfEmpty and ("连续 " .. _G.Hunt_EmptyWait .. " 秒无可猎目标就跳") or "关"))
print("  阵营: " .. _G.Hunt_Team .. (TEAM_MAP[_G.Hunt_Team] and " (换服后自动选)" or ""))
print("  环境: " .. ((_G.G_RemoveLava or _G.G_WalkOnWater)
	and ((_G.G_RemoveLava and "移除岩浆 " or "") .. (_G.G_WalkOnWater and "水上行走" or "")) or "关"))
print("  杀戮光环: " .. (_G.G_FastAttack and ("开 " .. _G.G_FastAttackMode) or "关")
	.. " | 怪物: " .. (_G.G_AttackMobs and "打" or "不打") .. " | 玩家: " .. (_G.G_AttackPlayers and "打" or "不打")
	.. " | 减画质: " .. (_G.G_LowGraphics and "开" or "关"))
print("  低血逃生: " .. (_G.Hunt_AutoFlee and ("血量<" .. _G.Hunt_FleeHP .. "% 上飞 " .. _G.Hunt_FleeHeight .. " 米，恢复到 " .. _G.Hunt_FleeRecover .. "% 继续猎赏（超 " .. _G.Hunt_FleeMaxTime .. " 秒强制恢复）") or "关"))


--!strict

-- Unlike the legacy PlayerModule (StarterPlayer.StarterPlayerScripts.PlayerModule),
-- the current PlayerModule lives directly under StarterPlayer.

local StarterPlayer = game:GetService("StarterPlayer")

local targetInstance = script:WaitForChild("PlayerModule")
local versionInfo = require(script:WaitForChild("VersionInfo")) :: { version: string, guid: string }

local Forker = {}

function Forker.getVersionInfo()
	return table.clone(versionInfo)
end

function Forker.getCopy()
	return targetInstance:Clone()
end

function Forker.replace(copy: ModuleScript)
	local existing = StarterPlayer:FindFirstChild(targetInstance.Name)
	if existing then
		existing:Destroy()
	end

	copy.Parent = StarterPlayer
end

return Forker

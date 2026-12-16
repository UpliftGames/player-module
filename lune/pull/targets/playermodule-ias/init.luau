--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local PullHelper = require("@root/lune/pull/helpers/pull-helper")
local Rbxp = require("@root/lune/pull/helpers/Rbxp")
local RelativePath = require("@root/lune/pull/helpers/RelativePath")

local NAME = "PlayerModule"
-- the legacy PlayerModule is published as `playermodule`, so this one gets its own wally name
local PACKAGE_NAME = "playermodule-ias"

local function main()
	PullHelper.pull({
		packageName = "extracontent-scripts.zip",
		guid = PullHelper.getGuid(),

		manifest = {
			{ "PlayerScripts", "StarterPlayer", "PlayerModule" },
			-- Roblox's instance mapping for the scripts above (disabled scripts, InputContexts, ...)
			{ "PlayerScripts", "PlayerScripts.rbxp" },
			{ "PlayerScripts", "InputContexts.rbxp" },
		},

		processor = function(tmpDirectory)
			if fs.isDir("src") then
				fs.removeDir("src")
			end

			fs.writeDir("src")
			local fullPath = RelativePath("modifications/PackageInterface.luau")
			fs.copy(fullPath, "src/init.luau")
			fs.copy(tmpDirectory .. "/PlayerModule", "src/PlayerModule")

			-- Reproduce what Roblox's rbxp does to StarterPlayer.PlayerModule. Its $path values are
			-- relative to the PlayerScripts folder, which is the root of tmpDirectory.
			local tree = Rbxp.readTree(tmpDirectory .. "/PlayerScripts.rbxp")
			local playerModuleNode = assert(
				tree.StarterPlayer and tree.StarterPlayer.PlayerModule,
				"PlayerScripts.rbxp no longer describes StarterPlayer.PlayerModule"
			)
			Rbxp.apply(playerModuleNode, "src/PlayerModule", tmpDirectory)

			fs.writeFile(
				"src/VersionInfo.json",
				serde.encode("json", {
					version = table.concat(PullHelper.getVersion(), "."),
					guid = PullHelper.getGuid(),
				}, true)
			)

			fs.writeFile(
				"default.project.json",
				serde.encode("json", {
					name = NAME,
					tree = {
						["$path"] = "src",
					},
				}, true)
			)

			local wally = serde.decode("toml", fs.readFile("wally.toml"))
			local scope = select(1, unpack(string.split(wally.package.name, "/")))
			wally.package.version = table.concat(PullHelper.getVersion(), ".", 2)
			wally.package.name = `{scope}/{PACKAGE_NAME}`
			wally.package.description =
				"Roblox's PlayerModule built on the Input Action System (StarterPlayer.PlayerModule)."
			wally.package.repository = PullHelper.REPOSITORY_URL
			wally.package.exclude = table.clone(PullHelper.PACKAGE_EXCLUDE)
			wally.package.include = table.clone(PullHelper.PACKAGE_INCLUDE)
			fs.writeFile("wally.toml", serde.encode("toml", wally, false))
		end,
	})
end

return main

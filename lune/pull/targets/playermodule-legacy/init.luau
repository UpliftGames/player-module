--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local PullHelper = require("@root/lune/pull/helpers/pull-helper")
local RelativePath = require("@root/lune/pull/helpers/RelativePath")

local NAME = "PlayerModule"

local function main()
	PullHelper.pull({
		packageName = "extracontent-scripts.zip",
		guid = PullHelper.getGuid(),

		manifest = {
			{ "PlayerScripts", "StarterPlayerScripts", "PlayerModule.module" },
			{ "PlayerScripts", "StarterPlayerScripts", "PlayerModule.module.lua" },
		},

		processor = function(tmpDirectory)
			if fs.isDir("src") then
				fs.removeDir("src")
			end

			fs.writeDir("src")
			local fullPath = RelativePath("modifications/PackageInterface.luau")
			fs.copy(fullPath, "src/init.luau")
			fs.copy(tmpDirectory .. "/PlayerModule.module", "src/PlayerModule")

			fullPath = RelativePath("modifications/Patch.luau")
			fs.copy(fullPath, "src/PlayerModule/Patch.luau")

			local cameraModuleContent = fs.readFile("src/PlayerModule/CameraModule/init.luau")
			fullPath = RelativePath("modifications/CameraModuleHeader.luau")
			local cameraModuleHeader = fs.readFile(fullPath)
			fs.writeFile("src/PlayerModule/CameraModule/init.luau", cameraModuleHeader .. "\n" .. cameraModuleContent)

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
			wally.package.name = `{scope}/{NAME:lower()}`
			wally.package.description =
				"Roblox's legacy PlayerModule (StarterPlayerScripts), patched so the CameraModule returns its API."
			wally.package.repository = PullHelper.REPOSITORY_URL
			wally.package.exclude = table.clone(PullHelper.PACKAGE_EXCLUDE)
			wally.package.include = table.clone(PullHelper.PACKAGE_INCLUDE)
			fs.writeFile("wally.toml", serde.encode("toml", wally, false))
		end,
	})
end

return main

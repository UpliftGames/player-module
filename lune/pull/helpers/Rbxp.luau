--!strict

-- Roblox describes how its script packages map onto instances with `.rbxp` files: Rojo-style
-- project trees ($className / $path / $properties) written as JSONC (comments + trailing commas).
-- This module reads them and reproduces their effects in a Rojo-compatible directory:
--   * `$properties` on a script or folder -> a `.meta.json` file next to it
--   * `$path` pointing at another `.rbxp` file -> a `.model.json` file built from that tree
-- Anything else that can't be represented this way raises an error, so a layout change on
-- Roblox's side fails the pull instead of silently producing a broken package.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

export type Node = { [string]: any }

local Rbxp = {}

-- Walks `content`, calling `onCode(i, char)` for every character outside of a string literal.
-- `onCode` returns the index to continue from (or nil for i + 1) and whether to keep the char.
local function scan(content: string, onCode: (i: number, char: string) -> (number?, boolean)): string
	local out = {}
	local i = 1
	local inString = false

	while i <= #content do
		local char = content:sub(i, i)

		if inString then
			table.insert(out, char)
			if char == "\\" then
				table.insert(out, content:sub(i + 1, i + 1))
				i += 1
			elseif char == '"' then
				inString = false
			end
			i += 1
		elseif char == '"' then
			inString = true
			table.insert(out, char)
			i += 1
		else
			local nextIndex, keep = onCode(i, char)
			if keep then
				table.insert(out, char)
			end
			i = nextIndex or i + 1
		end
	end

	return table.concat(out)
end

-- Strips // and /* */ comments and trailing commas so the content parses as strict JSON.
local function jsoncToJson(content: string): string
	local withoutComments = scan(content, function(i, char)
		if content:sub(i, i + 1) == "//" then
			return content:find("\n", i, true) or #content + 1, false
		elseif content:sub(i, i + 1) == "/*" then
			local _, commentEnd = content:find("*/", i + 2, true)
			return assert(commentEnd, "Unterminated block comment in rbxp") + 1, false
		end
		return nil, true
	end)

	return scan(withoutComments, function(i, char)
		if char == "," then
			-- drop the comma if the next significant character closes an object/array
			local nextSignificant = withoutComments:match("^%s*(.)", i + 1)
			return nil, nextSignificant ~= "}" and nextSignificant ~= "]"
		end
		return nil, true
	end)
end

-- Returns the `instanceHierarchy.tree` of an rbxp file.
function Rbxp.readTree(filePath: string): Node
	local decoded = serde.decode("json", jsoncToJson(fs.readFile(filePath)))
	local tree = decoded.instanceHierarchy and decoded.instanceHierarchy.tree
	return assert(tree, `No instanceHierarchy.tree in {filePath}`)
end

local function children(node: Node): { [string]: Node }
	local result = {}
	for key, child in node do
		if key:sub(1, 1) ~= "$" then
			result[key] = child
		end
	end
	return result
end

local function sortedNames(nodes: { [string]: Node }): { string }
	local names = {}
	for name in nodes do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Converts an rbxp tree into Rojo's .model.json format.
local function toModel(node: Node, name: string?, className: string?): { [string]: any }
	assert(node["$path"] == nil, `Nested $path in rbxp model "{name}" is not supported`)

	local model: { [string]: any } = {
		name = name,
		className = className or node["$className"] or "Folder",
	}

	local properties = node["$properties"]
	if properties and next(properties) ~= nil then
		model.properties = properties
	end

	local nodeChildren = children(node)
	local modelChildren = {}
	for _, childName in sortedNames(nodeChildren) do
		table.insert(modelChildren, toModel(nodeChildren[childName], childName))
	end
	if #modelChildren > 0 then
		model.children = modelChildren
	end

	return model
end

local SCRIPT_SUFFIXES = { ".luau", ".server.luau", ".client.luau" }

local function writeMeta(metaPath: string, properties: { [string]: any })
	local meta = if fs.isFile(metaPath) then serde.decode("json", fs.readFile(metaPath)) else {}
	meta.properties = meta.properties or {}
	for key, value in properties do
		meta.properties[key] = value
	end
	fs.writeFile(metaPath, serde.encode("json", meta, true))
end

--[[
	Applies the children of `node` (an rbxp tree node describing the instance stored at the
	directory `directory`) onto that directory.

	`sourceRoot` is the directory that the rbxp's `$path` values are relative to.
]]
function Rbxp.apply(node: Node, directory: string, sourceRoot: string)
	local nodeChildren = children(node)

	for _, name in sortedNames(nodeChildren) do
		local child = nodeChildren[name]
		local childPath = child["$path"] :: string?
		local properties = child["$properties"] :: { [string]: any }?
		local childDirectory = `{directory}/{name}`

		if childPath and childPath:sub(-5) == ".rbxp" then
			-- an instance tree defined in another rbxp file -> .model.json
			local modelPath = `{directory}/{name}.model.json`
			assert(not fs.isDir(childDirectory), `Can't create {modelPath}: {childDirectory} already exists`)

			local model = toModel(Rbxp.readTree(`{sourceRoot}/{childPath}`), nil, child["$className"])
			if properties and next(properties) ~= nil then
				model.properties = model.properties or {}
				for key, value in properties do
					model.properties[key] = value
				end
			end

			fs.writeFile(modelPath, serde.encode("json", model, true))
		elseif childPath then
			error(`Unsupported $path "{childPath}" for "{name}" in rbxp`)
		elseif fs.isDir(childDirectory) then
			if properties and next(properties) ~= nil then
				writeMeta(`{childDirectory}/init.meta.json`, properties)
			end
			Rbxp.apply(child, childDirectory, sourceRoot)
		else
			local found = false
			for _, suffix in SCRIPT_SUFFIXES do
				if fs.isFile(`{directory}/{name}{suffix}`) then
					found = true
					break
				end
			end

			assert(found, `rbxp references "{name}" but nothing was extracted at {childDirectory}`)
			assert(next(children(child)) == nil, `rbxp gives children to script file "{name}", which isn't supported`)

			if properties and next(properties) ~= nil then
				-- Rojo names meta files after the instance, without .server/.client
				writeMeta(`{directory}/{name}.meta.json`, properties)
			end
		end
	end
end

return Rbxp

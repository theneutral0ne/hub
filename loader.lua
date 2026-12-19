if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Games = {
	[10766075166] = {
		Path = "games/ascendia-online.lua",
		Places = {[99739404483021] = true}
	},
	[10773025436] = {
		Path = "games/link-start.lua",
		Places = {[126607615038559] = true}
	},
	[2174306620] = {
		Path = "games/beyond-nen.lua",
		Places = {[78073853031462] = true}
	}
}

local Route = Games[game.GameId]
if not Route then
	Route = {Path = "universal.lua"}
end
if Route.Places and not Route.Places[game.PlaceId] then
	warn("[Hub] Join the main gameplay place to load " .. Route.Path)
	return
end

local Environment = getgenv and getgenv() or _G
local Request = {}
Environment.NeutralHubLoader = Request

local Success, Source = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/theneutral0ne/hub/main/" .. Route.Path)
if Environment.NeutralHubLoader ~= Request then
	return
end
if not Success then
	warn("[Hub] Download failed for " .. Route.Path .. ": " .. tostring(Source))
	return
end
if type(Source) ~= "string" or not Source:find("%S") then
	warn("[Hub] Empty or invalid response for " .. Route.Path)
	return
end

local Chunk, Failure = loadstring(Source, "Hub/" .. Route.Path)
if not Chunk then
	warn("[Hub] Compilation failed for " .. Route.Path .. ": " .. tostring(Failure))
	return
end

local Loaded, Error = pcall(Chunk)
if Environment.NeutralHubLoader ~= Request then
	return
end
if not Loaded then
	warn("[Hub] Execution failed for " .. Route.Path .. ": " .. tostring(Error))
	return
end
print("[Hub] Loaded " .. Route.Path)

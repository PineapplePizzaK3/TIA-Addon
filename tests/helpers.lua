local FakeWoW = require("fakewow")

local Helpers = {}

-- A small guild: rank 0 master, rank 1 officers, rank 2+ members.
function Helpers.NewGuild(options)
	local world = FakeWoW.NewWorld(options)
	world:AddMember("Leader Surname", 0, "WARRIOR")
	world:AddMember("Officer Surname", 1, "PRIEST")
	world:AddMember("Officertwo Surname", 1, "MAGE")
	world:AddMember("Member Surname", 3, "MAGE")
	world:AddMember("Membertwo Surname", 3, "PRIEST")
	return world
end

-- Creates a client for a guild member, loads the addon, logs in and lets the roster arrive.
function Helpers.Join(world, character, root, options)
	options = options or {}
	options.character = character
	options.repoDir = root
	local client = world:NewClient(options)
	client:LoadAddon(root)
	client:Login()
	world:Advance(1)
	client.ns.Roster.Refresh()
	return client
end

-- Opens a dropdown and clicks the row with this label, as a player would. Returns true when found.
function Helpers.Choose(client, dropdown, label)
	if not dropdown:IsOpen() then
		dropdown:Click()
	end
	local popup = client.ns.Dropdown.GetPopup()
	for _, row in ipairs(popup.rows) do
		if row:IsShown() and row.Label:GetText() == label then
			row:Click()
			return true
		end
	end
	return false
end

return Helpers

local AddonName = ...

local type = type
local pairs = pairs
local ipairs = ipairs
local print = print
local wipe = wipe
local strsplit = strsplit
local issecretvalue = issecretvalue
local concat = table.concat
local sort = table.sort
local sub = string.sub
local find = string.find
local gsub = string.gsub
local lower = string.lower
local match = string.match
local format = string.format

local IntlLower = C_Intl and C_Intl.ToLower

local _, _, _, Interface = GetBuildInfo()
local IsForever = (WOW_PROJECT_CAMELOT and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) or (Interface >= 16000 and Interface < 17000)
local PlayerName, PlayerFullName, PlayerNameLower, PlayerFullNameLower, PlayerRealmLower
local Ready = false

local WordPattern = "[%w\128-\255]+"
local KeywordPattern = "^" .. WordPattern .. "$"
local FullNamePattern = "^" .. WordPattern .. " " .. WordPattern .. "$"
local FullNameRealmPattern = "^(" .. WordPattern .. " " .. WordPattern .. ")%-[%w\128-\255' %-]*$"
local HyphenNamePattern = "^(" .. WordPattern .. ")%-(" .. WordPattern .. ")$"
local RealmNamePattern = "^" .. WordPattern .. "%-[%w\128-\255'][%w\128-\255' %-]*$"
local CmdFormat = "|cFFFFEB3B|Haddon:ChatInviteLinks:invite:%s|h[%s]|h|r"

local Keywords = {}
local Defaults = {inv = true, reinv = true, invite = true, reinvite = true}
local ClosingTags = {["|T"] = "|t", ["|A"] = "|a", ["|K"] = "|k"}

local function Print(msg)
	print("|cFFFFEB3BChatInviteLinks:|r " .. msg)
end

local function Normalize(text)
	if (IntlLower and find(text, "[\128-\255]")) then
		return IntlLower(text)
	end

	return lower(text)
end

local function IsValidKeyword(keyword)
	return (type(keyword) == "string" and match(keyword, KeywordPattern) ~= nil)
end

local function InitKeywords()
	if (type(ChatInviteLinksDB) ~= "table") then
		ChatInviteLinksDB = {}
	end

	if (type(ChatInviteLinksDB.keywords) ~= "table") then
		ChatInviteLinksDB.keywords = {}
	end

	local Custom = {}

	for i = 2, 3 do
		local Alias = _G["SLASH_INVITE" .. i]
		local Keyword = Alias and match(Alias, "^/(" .. WordPattern .. ")$")

		if Keyword then
			Defaults[Normalize(Keyword)] = true
		end
	end

	wipe(Keywords)

	for Keyword in pairs(Defaults) do
		Keywords[Keyword] = true
	end

	for Keyword, Enabled in pairs(ChatInviteLinksDB.keywords) do
		if (Enabled and IsValidKeyword(Keyword)) then
			local Normalized = Normalize(Keyword)

			if (not Defaults[Normalized]) then
				Custom[Normalized] = true
				Keywords[Normalized] = true
			end
		end
	end

	ChatInviteLinksDB.keywords = Custom
end

local function IsReadableString(value)
	return ((not issecretvalue or not issecretvalue(value)) and type(value) == "string" and value ~= "")
end

local function GetInviteTarget(target)
	if (not IsReadableString(target) or match(target, "%s$")) then
		return
	end

	if IsForever then
		if match(target, FullNamePattern) then
			return target
		end

		-- Chat senders may still include a realm suffix or an empty trailing hyphen.
		local Name = match(target, FullNameRealmPattern)

		if Name then
			return Name
		end

		local First, Second = match(target, HyphenNamePattern)

		if First then
			return First .. " " .. Second
		end
	elseif (match(target, KeywordPattern) or match(target, RealmNamePattern)) then
		return target
	end
end

local function InitPlayer()
	local Name, Secondary = UnitName("player")

	if (not IsReadableString(Name) or Name == UNKNOWNOBJECT) then
		return
	end

	if IsForever then
		-- Forever uses a regional first name and surname instead of a realm suffix.
		local FullName = GetInviteTarget(Name)

		if (not FullName and GetUnitName) then
			FullName = GetInviteTarget(GetUnitName("player", true))
		end

		if (not FullName and IsReadableString(Secondary) and IsValidKeyword(Name) and IsValidKeyword(Secondary)) then
			FullName = Name .. " " .. Secondary
		end

		if (not FullName or FullName == UNKNOWNOBJECT) then
			return
		end

		Name = FullName

		PlayerName = Name
		PlayerFullName = Name
		PlayerNameLower = Normalize(Name)
		PlayerFullNameLower = PlayerNameLower
	else
		local Realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName()

		if (not IsReadableString(Realm)) then
			Realm = ""
		end

		Realm = gsub(Realm, "[%s%-]", "")

		PlayerName = Name
		PlayerNameLower = Normalize(Name)
		PlayerRealmLower = Normalize(Realm)
		PlayerFullName = (Realm ~= "" and Name .. "-" .. Realm) or Name
		PlayerFullNameLower = Normalize(PlayerFullName)
	end
end

local function IsPlayer(sender)
	if (not PlayerNameLower) then
		return false
	end

	if (sender == PlayerName or sender == PlayerFullName) then
		return true
	end

	local Sender = Normalize(sender)

	if (Sender == PlayerNameLower or Sender == PlayerFullNameLower) then
		return true
	end

	if (IsForever or sub(Sender, 1, #PlayerNameLower + 1) ~= PlayerNameLower .. "-") then
		return false
	end

	local Name, Realm = strsplit("-", Sender, 2)

	return (Name == PlayerNameLower and (not Realm or Realm == "" or gsub(Realm, "[%s%-]", "") == PlayerRealmLower))
end

SLASH_CHATINVITELINKS1 = "/cil"
SLASH_CHATINVITELINKS2 = "/chatinvitelinks"

SlashCmdList.CHATINVITELINKS = function(input)
	if (not Ready) then
		return
	end

	local Command, Keyword = match(input or "", "^%s*(%S+)%s*(.-)%s*$")
	local Custom = ChatInviteLinksDB.keywords

	Command = Command and lower(Command)
	Keyword = Keyword and Normalize(Keyword)

	if (Command == "add") then
		if (not IsValidKeyword(Keyword)) then
			Print("Keywords must contain only letters and numbers, with no spaces.")
		elseif Defaults[Keyword] then
			Print(format("'%s' is already a default keyword.", Keyword))
		elseif Custom[Keyword] then
			Keywords[Keyword] = true

			Print(format("'%s' is already a custom keyword.", Keyword))
		else
			Custom[Keyword] = true
			Keywords[Keyword] = true

			Print(format("Added keyword '%s'.", Keyword))
		end
	elseif (Command == "remove") then
		if (not Keyword or Keyword == "") then
			Print("Usage: /cil remove <keyword>")
		elseif Defaults[Keyword] then
			Print(format("'%s' is a default keyword and cannot be removed.", Keyword))
		elseif Custom[Keyword] then
			Custom[Keyword] = nil
			Keywords[Keyword] = nil

			Print(format("Removed keyword '%s'.", Keyword))
		else
			Print(format("Keyword '%s' was not found.", Keyword))
		end
	elseif (Command == "list") then
		local List = {}

		for Entry in pairs(Custom) do
			List[#List + 1] = Entry
		end

		if (#List == 0) then
			Print("No custom keywords configured.")

			return
		end

		sort(List)

		Print("Custom keywords:")

		for i = 1, #List do
			print(" - " .. List[i])
		end
	elseif (Command == "reset") then
		wipe(Custom)
		InitKeywords()

		Print("Custom keywords reset.")
	else
		Print("/cil add <keyword>")
		Print("/cil remove <keyword>")
		Print("/cil list")
		Print("/cil reset")
	end
end

local function InvitePlayer(link)
	if (issecretvalue and issecretvalue(link)) then
		return
	end

	if (type(link) ~= "string") then
		return
	end

	local Target = GetInviteTarget(match(link, "^addon:ChatInviteLinks:invite:(.+)$"))

	if (not Target) then
		return
	end

	if (IsModifierKeyDown() and IsInGuild()) then
		if SlashCmdList.GUILD_INVITE then
			SlashCmdList.GUILD_INVITE(Target)
		elseif (C_GuildInfo and C_GuildInfo.Invite) then
			C_GuildInfo.Invite(Target)
		elseif GuildInvite then
			GuildInvite(Target)
		end
	elseif SlashCmdList.INVITE then
		SlashCmdList.INVITE(Target)
	elseif InviteToGroup then
		InviteToGroup(Target)
	elseif (C_PartyInfo and C_PartyInfo.InviteUnit) then
		C_PartyInfo.InviteUnit(Target)
	elseif InviteUnit then
		InviteUnit(Target)
	end
end

local function FindClosingTag(msg, tag, position)
	local Pipe = find(msg, "|", position, true)

	while Pipe do
		local Escape = sub(msg, Pipe, Pipe + 1)

		if (Escape == tag) then
			return Pipe
		end

		Pipe = find(msg, "|", Pipe + 2, true)
	end
end

local function GetMarkupEnd(msg, pipe)
	local Tag = sub(msg, pipe, pipe + 1)

	if (Tag == "|H") then
		local PayloadEnd = FindClosingTag(msg, "|h", pipe + 2)
		local DisplayEnd = PayloadEnd and FindClosingTag(msg, "|h", PayloadEnd + 2)

		return (DisplayEnd and DisplayEnd + 1)
	elseif (Tag == "|c") then
		if (sub(msg, pipe + 2, pipe + 2) == "n") then
			local Start, End = find(msg, "[%w_]+:", pipe + 3)

			return (Start == pipe + 3 and End or nil)
		elseif match(sub(msg, pipe + 2, pipe + 9), "^%x%x%x%x%x%x%x%x$") then
			return (pipe + 9)
		end
	elseif (Tag == "|r" or Tag == "||") then
		return (pipe + 1)
	elseif ClosingTags[Tag] then
		local End = FindClosingTag(msg, ClosingTags[Tag], pipe + 2)

		return (End and End + 1)
	else
		return (pipe + 1)
	end
end

local function Linkify(msg, sender)
	local Result, Target
	local Position, Copied = 1, 1
	local Pipe = find(msg, "|", 1, true)
	local WordStart, WordEnd = find(msg, WordPattern, Position)

	while (WordStart or Pipe) do
		if (Pipe and (not WordStart or Pipe < WordStart)) then
			local MarkupEnd = GetMarkupEnd(msg, Pipe)

			-- Leave malformed markup and its remaining text untouched.
			if (not MarkupEnd) then
				break
			end

			Position = (MarkupEnd + 1)
			Pipe = find(msg, "|", Position, true)
			WordStart, WordEnd = find(msg, WordPattern, Position)
		else
			local Word = sub(msg, WordStart, WordEnd)

			if (Keywords[Word] or Keywords[lower(Word)] or (IntlLower and find(Word, "[\128-\255]") and Keywords[IntlLower(Word)])) then
				if (not Result) then
					Target = GetInviteTarget(sender)

					if (not Target or IsPlayer(Target)) then
						return
					end

					Result = {}
				end

				Result[#Result + 1] = sub(msg, Copied, WordStart - 1)
				Result[#Result + 1] = format(CmdFormat, Target, Word)

				Copied = (WordEnd + 1)
			end

			WordStart, WordEnd = find(msg, WordPattern, WordEnd + 1)
		end
	end

	if Result then
		Result[#Result + 1] = sub(msg, Copied)

		return concat(Result)
	end
end

local function FindInvites(self, event, msg, sender, ...)
	if (issecretvalue and (issecretvalue(msg) or issecretvalue(sender))) then
		return
	end

	if (not Ready or type(msg) ~= "string" or msg == "" or type(sender) ~= "string" or sender == "") then
		return
	end

	if (not PlayerNameLower) then
		InitPlayer()

		if (not PlayerNameLower) then
			return
		end
	end

	local Updated = Linkify(msg, sender)

	if Updated then
		return false, Updated, sender, ...
	end
end

local Events = {
	"CHAT_MSG_CHANNEL",
	"CHAT_MSG_SAY",
	"CHAT_MSG_YELL",
	"CHAT_MSG_GUILD",
	"CHAT_MSG_OFFICER",
	"CHAT_MSG_PARTY",
	"CHAT_MSG_PARTY_LEADER",
	"CHAT_MSG_RAID",
	"CHAT_MSG_RAID_LEADER",
	"CHAT_MSG_WHISPER",
	"CHAT_MSG_INSTANCE_CHAT",
	"CHAT_MSG_INSTANCE_CHAT_LEADER"
}

local FilterAPI
local LinkHooked = false
local Frame = CreateFrame("Frame")

local function RegisterFilters()
	local AddFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
	local GetFilters = ChatFrameUtil and ChatFrameUtil.GetMessageEventFilters or ChatFrame_GetMessageEventFilters

	if (not AddFilter) then
		return
	end

	if (FilterAPI == AddFilter and not GetFilters) then
		return
	end

	for i = 1, #Events do
		local Event = Events[i]
		local Filters = GetFilters and GetFilters(Event)
		local Registered = false

		if Filters then
			for _, Filter in ipairs(Filters) do
				if (Filter == FindInvites) then
					Registered = true

					break
				end
			end
		end

		if (not Registered) then
			AddFilter(Event, FindInvites)
		end
	end

	FilterAPI = AddFilter
end

local function RegisterLinkHandler()
	if LinkHooked then
		return
	end

	if (EventRegistry and EventRegistry.RegisterCallback and (IsForever or Interface >= 120000 or not SetItemRef)) then
		EventRegistry:RegisterCallback("SetItemRef", function(_, link)
			InvitePlayer(link)
		end, Frame)

		LinkHooked = true
	elseif SetItemRef then
		hooksecurefunc("SetItemRef", InvitePlayer)

		LinkHooked = true
	end
end

local function Initialize()
	InitPlayer()
	RegisterFilters()
	RegisterLinkHandler()
end

Frame:RegisterEvent("ADDON_LOADED")
Frame:RegisterEvent("PLAYER_LOGIN")
Frame:RegisterEvent("PLAYER_ENTERING_WORLD")

Frame:SetScript("OnEvent", function(self, event, name)
	if (event == "ADDON_LOADED" and name == AddonName) then
		InitKeywords()

		Ready = true

		self:UnregisterEvent("ADDON_LOADED")

		if IsLoggedIn() then
			Initialize()
		end
	elseif (event == "PLAYER_LOGIN") then
		if Ready then
			Initialize()
		end

		self:UnregisterEvent("PLAYER_LOGIN")
	elseif (event == "PLAYER_ENTERING_WORLD" and Ready) then
		Initialize()
	end
end)
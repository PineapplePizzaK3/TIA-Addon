local _, ns = ...

-- Layer tab: my layer as read from creature GUIDs (Services/LayerDetect.lua), the layers other
-- members with the addon reported (Services/LayerShare.lua) and an invite request that only
-- prepares a whisper in the chat box. Layer IDs are raw zone IDs, never "Layer 1/2/3".
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local colors = Theme.colors

local Tab = {}
ns.LayerTab = Tab

local GREEN, AMBER = "|cff55cc66", "|cffffb347"

local SOURCES = { target = "alvo", mouseover = "mouse", nameplate = "placa de nome" }
local REASONS = {
	zone = "troca de zona",
	loading = "tela de carregamento",
	group = "entrou ou saiu de um grupo",
	start = "in\195\173cio",
}
local SHOW_VALUES = {
	{ value = "zone", label = "Minha zona" },
	{ value = "all", label = "Todas as zonas" },
}

function Tab.AgeText(seconds)
	if type(seconds) ~= "number" then
		return "-"
	end
	seconds = math.max(0, math.floor(seconds))
	if seconds < 10 then
		return "agora"
	elseif seconds < 60 then
		return ("h\195\161 %d s"):format(seconds)
	elseif seconds < 3600 then
		return ("h\195\161 %d min"):format(math.floor(seconds / 60))
	end
	return ("h\195\161 %d h %d min"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

local function infoText(parent, lines, height)
	local text = Theme.CreateText(parent, Theme.fonts.small, colors.textMuted)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetHeight(height)
	Theme.LimitLines(text, lines)
	return text
end

-- My layer --------------------------------------------------------------------------------------------

local function createStatus(parent)
	local panel = Components.CreatePanel(parent, "Meu layer")

	panel.Indicator = Components.CreateStatusIndicator(panel, "empty", "Layer desconhecido")
	panel.Indicator:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -8)
	Components.SetTooltip(panel.Indicator, "Layer ID", {
		"O n\195\186mero \195\169 o ID de zona lido do GUID de uma criatura, mostrado como vem do jogo.",
		"N\195\163o \195\169 \"Layer 1/2/3\": s\195\179 d\195\161 para comparar IDs da mesma zona.",
		"Perto de bordas de zona, criaturas da zona vizinha podem dar outro ID; por isso uma troca precisa de duas criaturas.",
	})
	panel.Indicator:EnableMouse(true)
	panel.Indicator:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	panel.Indicator:SetScript("OnLeave", Components.HideTooltip)

	panel.Rows = {}
	local previous = panel.Indicator
	for _, key in ipairs({ "Zona", "Leitura", "Outro ID" }) do
		local row = Components.CreateKeyValue(panel, key, 70)
		row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -4)
		row:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
		panel.Rows[key] = row
		previous = row
	end

	panel.Hint = infoText(panel, 3, 40)
	panel.Hint:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -6)
	panel.Hint:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	return panel
end

local function refreshStatus(panel)
	local Detect = ns.LayerDetect
	local state, reading = Detect.Get()
	local zone = Detect.CurrentZone()
	local epoch = ns.Util.Now()
	if state == "known" then
		panel.Indicator:SetStatus("ok", "Layer ID " .. reading.layerId)
		panel.Rows.Zona:SetValue(reading.zoneName ~= "" and reading.zoneName or "-")
		local source = SOURCES[reading.source] or reading.source or "?"
		panel.Rows.Leitura:SetValue(("%s (%s, %d criatura%s)"):format(
			Tab.AgeText(epoch - reading.at), source, reading.confirmations, reading.confirmations == 1 and "" or "s"))
		panel.Hint:SetText("Lido de criaturas desta zona. Muda sozinho se o jogo trocar voc\195\170 de layer; confira a idade da leitura.")
	else
		local texts = {
			unknown = { "empty", "Layer desconhecido" },
			instance = { "inactive", "Em inst\195\162ncia (sem layer)" },
			settling = { "loading", "Aguardando a troca de grupo" },
		}
		local item = texts[state] or texts.unknown
		panel.Indicator:SetStatus(item[1], item[2])
		panel.Rows.Zona:SetValue(zone.name ~= "" and zone.name or "-")
		local last = Detect.LastInvalidation()
		local reason = REASONS[last.reason] or last.reason
		panel.Rows.Leitura:SetValue(last.at > 0 and ("nenhuma desde %s (%s)"):format(reason, Tab.AgeText(epoch - last.at)) or "nenhuma ainda")
		panel.Hint:SetText(state == "instance"
			and "Inst\195\162ncias n\195\163o t\195\170m layer. A leitura volta quando voc\195\170 sair."
			or "Selecione ou passe o mouse sobre uma criatura (NPC ou monstro, n\195\163o jogador), ou deixe placas de nome aparecerem.")
	end
	local pending = Detect.Pending()
	panel.Rows["Outro ID"]:SetValue(pending and ("%s visto em %d criatura (precisa de %d)"):format(pending.layerId, pending.count, Detect.SWITCH_CONFIRMATIONS)
		or (reading and reading.previous and ("antes: %s"):format(reading.previous)) or "-")
end

-- Options ------------------------------------------------------------------------------------------------

local function save(panel, key, value)
	local ok, reason = ns.LayerShare.Set(key, value)
	panel.Feedback:Set(ok and "ok" or "error", ok and "Salvo." or reason)
	return ok
end

local function createOptions(page, parent)
	local panel = Components.CreatePanel(parent, "Op\195\167\195\181es")

	panel.Share = Forms.CreateToggle(panel, "Compartilhar meu layer com a guilda", {
		tooltip = "Compartilhar meu layer",
		tooltipLines = "Envia ID do layer, zona, hora da leitura, n\195\173vel e classe para membros com o addon (mensagem de addon no canal da guilda).",
		onChange = function(checked)
			save(panel, "share", checked)
			Tab.Refresh(page)
		end,
	})
	panel.Share:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -8)

	panel.Accept = Forms.CreateToggle(panel, "Aceito pedidos de layer", {
		tooltip = "Aceito pedidos de layer",
		tooltipLines = "Voc\195\170 aparece como dispon\195\173vel para convidar quem quer trocar de layer. Nada \195\169 feito automaticamente.",
		onChange = function(checked)
			save(panel, "acceptRequests", checked)
			Tab.Refresh(page)
		end,
	})
	panel.Accept:SetPoint("TOPLEFT", panel.Share, "BOTTOMLEFT", 0, -6)

	panel.MessageLabel = Forms.CreateLabel(panel, "Mensagem do pedido de invite (sussurro)")
	panel.MessageLabel:SetPoint("TOPLEFT", panel.Accept, "BOTTOMLEFT", 0, -10)
	panel.MessageLabel:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	panel.Message = Forms.CreateEditBox(panel, { width = 290, maxLetters = ns.LayerShare.WHISPER_MAX })
	panel.Message:SetPoint("TOPLEFT", panel.MessageLabel, "BOTTOMLEFT", 0, -3)

	panel.Save = Components.CreateButton(panel, "Salvar", {
		width = 70,
		tooltip = "Salvar mensagem",
		tooltipLines = "Usada pelo bot\195\163o Pedir invite. Voc\195\170 ainda revisa e envia no chat.",
		onClick = function()
			save(panel, "whisperText", panel.Message:GetValue())
			panel.Message:SetValue(ns.LayerShare.Settings().whisperText)
		end,
	})
	panel.Save:SetPoint("LEFT", panel.Message, "RIGHT", 6, 0)

	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("TOPLEFT", panel.Message, "BOTTOMLEFT", 0, -4)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	panel.Info = infoText(panel, 3, 42)
	panel.Info:SetPoint("TOPLEFT", panel.Feedback, "BOTTOMLEFT", 0, -6)
	panel.Info:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Info:SetText("N\195\163o h\195\161 API de layer: o ID vem de criaturas pr\195\179ximas. "
		.. "O que outros membros enviam n\195\163o \195\169 verificado pelo jogo; s\195\179 aparece quem tem o addon e est\195\161 online.")
	return panel
end

local function refreshOptions(panel)
	local settings = ns.LayerShare.Settings()
	panel.Share:SetChecked(settings.share)
	panel.Accept:SetChecked(settings.acceptRequests)
	if not panel.Message.Edit:HasFocus() then
		panel.Message:SetValue(settings.whisperText)
	end
end

-- Members -------------------------------------------------------------------------------------------------

local function layerCell(peer)
	local text = peer.layerId or (peer.state == "instance" and "inst\195\162ncia" or "desconhecido")
	if peer.relation == "different" then
		return AMBER .. text .. "|r"
	elseif peer.relation == "same" then
		return GREEN .. text .. "|r"
	end
	return Theme.Muted(text)
end

local RELATION_TEXT = {
	different = "Layer DIFERENTE do seu (mesma zona).",
	same = "Mesmo layer que voc\195\170.",
	unknown = "Mesma zona; um dos dois ainda n\195\163o tem leitura.",
	otherzone = "Outra zona: IDs de zonas diferentes n\195\163o s\195\163o compar\195\161veis.",
	instance = "Est\195\161 em uma inst\195\162ncia.",
}

local function peerTooltip(peer)
	local lines = {
		RELATION_TEXT[peer.relation] or "",
		("Layer ID: %s"):format(peer.layerId or "-"),
		("Zona: %s"):format(peer.zone ~= "" and peer.zone or "-"),
		("Leitura: %s%s"):format(Tab.AgeText(peer.age), peer.stale and " (antiga)" or ""),
		("N\195\173vel %s (%s)"):format(tostring(peer.level or "?"), peer.levelSource == "roster" and "do roster" or "informado pelo membro"),
		peer.accepts and (GREEN .. "Aceita pedidos de layer|r") or Theme.Muted("N\195\163o marcou que aceita pedidos"),
		Theme.Muted("Enviado pelo addon do membro; n\195\163o verificado pelo jogo."),
	}
	return lines
end

local function selectedPeer(page)
	local key = page.List:GetSelectedKey()
	if not key then
		return nil
	end
	for _, peer in ipairs(page.peers or {}) do
		if peer.name == key then
			return peer
		end
	end
	return nil
end

local function createMembers(page, parent)
	local panel = Components.CreatePanel(parent, "Membros com o addon")

	page.ZoneFilter = Forms.CreateDropdown(panel, {
		width = 190,
		prefix = "Mostrar: ",
		values = SHOW_VALUES,
		tooltipLines = "Layer IDs s\195\179 s\195\163o compar\195\161veis dentro da mesma zona.",
		onChange = function(value)
			ns.LayerShare.Set("showAllZones", value == "all")
			Tab.Refresh(page)
		end,
	})
	page.ZoneFilter:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -8)

	page.Ask = Components.CreateButton(panel, "Atualizar", {
		width = 100,
		tooltip = "Atualizar",
		tooltipLines = "Pede aos membros com o addon que enviem o layer deles (no m\195\161ximo uma vez por minuto).",
		onClick = function()
			local ok, reason = ns.LayerShare.Query()
			page.Feedback:Set(ok and "ok" or "error", ok and "Pedido enviado; as respostas chegam em alguns segundos." or reason)
		end,
	})
	page.Ask:SetPoint("LEFT", page.ZoneFilter, "RIGHT", 6, 0)

	page.List = Forms.CreateList(panel, {
		{ label = "Nome", width = 112 },
		{ label = "Nv", width = 28 },
		{ label = "Layer", width = 86 },
		{ label = "Zona", width = 100 },
		{ label = "Leitura" },
	}, {
		visibleRows = 9,
		onSelect = function()
			Tab.Refresh(page)
		end,
	})
	page.List:SetPoint("TOPLEFT", page.ZoneFilter, "BOTTOMLEFT", 0, -8)
	page.List:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	page.Groups = infoText(panel, 2, 28)
	page.Groups:SetPoint("TOPLEFT", page.List, "BOTTOMLEFT", 0, -4)
	page.Groups:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	page.Invite = Components.CreateButton(panel, "Pedir invite", {
		width = 120,
		tooltip = "Pedir invite",
		tooltipLines = "Abre o chat com /w Nome e a sua mensagem. Voc\195\170 revisa e aperta Enter; nada \195\169 enviado sozinho.",
		onClick = function()
			local peer = selectedPeer(page)
			local ok, detail = ns.LayerShare.RequestInvite(peer and peer.name)
			page.Feedback:Set(ok and "ok" or "error", ok and "Mensagem pronta no chat; aperte Enter para enviar." or detail)
		end,
	})
	page.Invite:SetPoint("TOPLEFT", page.Groups, "BOTTOMLEFT", 0, -4)

	page.Feedback = Forms.CreateFeedback(panel)
	page.Feedback:SetPoint("LEFT", page.Invite, "RIGHT", 8, 0)
	page.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	return panel
end

local function groupsText(groups)
	if #groups == 0 then
		return Theme.Muted("Sem leituras na sua zona para agrupar.")
	end
	local parts = {}
	for _, group in ipairs(groups) do
		local names = {}
		for _, name in ipairs(group.names) do
			names[#names + 1] = name:match("^(%S+)") or name
		end
		local who = #names > 0 and table.concat(names, ", ") or ""
		if group.mine then
			who = who ~= "" and ("voc\195\170, " .. who) or "voc\195\170"
		end
		parts[#parts + 1] = ("%s: %s"):format(group.mine and (GREEN .. group.layerId .. "|r") or (AMBER .. group.layerId .. "|r"), who)
	end
	return "Por ID nesta zona: " .. table.concat(parts, "  |  ")
end

local function refreshMembers(page)
	local settings = ns.LayerShare.Settings()
	page.ZoneFilter:SetValue(settings.showAllZones and "all" or "zone")
	local peers, mine = ns.LayerShare.List({ allZones = settings.showAllZones })
	page.peers = peers
	local rows = {}
	for _, peer in ipairs(peers) do
		local name = Theme.ClassColored(peer.name, peer.classFile)
		if peer.accepts then
			name = name .. GREEN .. " *|r"
		end
		rows[#rows + 1] = {
			key = peer.name,
			cells = {
				name,
				tostring(peer.level or "?"),
				layerCell(peer),
				peer.zone ~= "" and peer.zone or "-",
				Tab.AgeText(peer.age) .. (peer.stale and " (antiga)" or ""),
			},
			tooltip = peer.name,
			tooltipLines = peerTooltip(peer),
		}
	end
	page.List:SetData(rows)

	local guild = ns.GuildInfo.Get()
	if not guild.inGuild then
		page.List:SetEmptyState("empty", "Fora de uma guilda", "A troca de layers usa o canal da guilda.")
	elseif settings.showAllZones then
		page.List:SetEmptyState("empty", "Nenhum membro informou o layer", "S\195\179 aparecem membros online com o addon. Use Atualizar.")
	else
		page.List:SetEmptyState("empty", "Ningu\195\169m da sua zona informou", "Veja todas as zonas ou use Atualizar.")
	end
	page.Groups:SetText(groupsText(ns.LayerShare.Groups()))

	local peer = selectedPeer(page)
	if not peer then
		page.List:SetSelectedKey(nil)
		page.Invite:SetDisabledState(true, "Escolha um membro na lista.")
	elseif peer.relation == "same" then
		page.Invite:SetDisabledState(true, "Voc\195\170s j\195\161 est\195\163o no mesmo layer.")
	elseif peer.relation == "instance" then
		page.Invite:SetDisabledState(true, "Esse membro est\195\161 em uma inst\195\162ncia.")
	else
		page.Invite:SetDisabledState(false)
		page.Invite.tooltipWarning = not peer.accepts and "Esse membro n\195\163o marcou que aceita pedidos de layer." or nil
	end
	page.mineLayer = mine.layerId
end

-- Tab ------------------------------------------------------------------------------------------------------

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Layer", "Em qual layer voc\195\170 e os membros com o addon est\195\163o, e pedido de invite para trocar.")
	page.Status = createStatus(page)
	page.Options = createOptions(page, page)
	page.Members = createMembers(page, page)
	ns.Layout.Arrange(page, "layer", {
		status = page.Status,
		options = page.Options,
		members = page.Members,
	}, Theme.spacing.headingHeight)
end

function Tab.Refresh(page)
	refreshStatus(page.Status)
	refreshOptions(page.Options)
	refreshMembers(page)
end

function Tab.Tick(page)
	refreshStatus(page.Status)
	refreshMembers(page)
end

ns.Navigation.RegisterModule("layer", Tab)

ns.LayerShare.Subscribe(function()
	if ns.Navigation.GetSelected() == "layer" then
		ns.Navigation.Refresh()
	end
end)

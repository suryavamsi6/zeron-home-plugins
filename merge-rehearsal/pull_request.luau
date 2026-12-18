local Button = require("@ds/button")
local Links = require("./pull_request_link")

return function(zeron)
	local route = ui.shared("zeron.route", { name = "home" })
	local page = ui.shared("zeron.page_session", nil)
	local selection = ui.state("merge-rehearsal.pr-selection", nil)

	local function scope(readSession)
		local localSession = readSession()
		local shown = route:get()
		if type(localSession) ~= "table" or type(localSession.id) ~= "string" or localSession.id == ""
			or type(shown) ~= "table" or shown.name ~= "session" or shown.session ~= localSession.id
			or page:get() ~= localSession.id
		then return nil end
		return localSession.id, if type(shown.project) == "string" then shown.project else nil
	end

	local function replyLink(message)
		if type(message) ~= "table" or type(message.id) ~= "string" or message.id == ""
			or message.role ~= "assistant"
		then return nil end
		return Links.find(message.text)
	end

	-- This single-window selection is cleared by trusted page identity
	-- changes even if the old composer has already unmounted.
	ui.effect(function()
		local chosen, shown, sid = selection:get(), route:get(), page:get()
		if not chosen then return end
		local project = if type(shown) == "table" and type(shown.project) == "string" then shown.project else nil
		if type(shown) ~= "table" or shown.name ~= "session" or shown.session ~= chosen.session
			or sid ~= chosen.session or project ~= chosen.project
		then selection:set(nil) end
	end)

	zeron.place {
		-- In stock: the host mounts these actions only under a non-streaming
		-- hovered reply. The message ID comes from this exact ancestor.
		at = "#transcript >> .message-assistant >> .message-actions",
		after = function()
			local readSession = zeron.live("session")
			local readMessage = zeron.live("message")
			local target = ui.computed(function()
				if not scope(readSession) then return nil end
				return replyLink(readMessage())
			end)
			local alive = true
			ui.on_cleanup(function() alive = false end)
			return ui.show(function() return target:get() ~= nil end, Button {
				"Create PR", id = "merge-rehearsal-pick-pr", tone = "secondary", size = "xs",
				tooltip = "Review this reply's GitHub link above the composer",
				on_click = function()
					if not alive then return end
					local sid, project = scope(readSession)
					local message = readMessage()
					local current, displayed = replyLink(message), target:get()
					if sid and displayed and current and displayed.url == current.url then
						selection:set({ session = sid, project = project, id = message.id, url = current.url })
					end
				end,
			})
		end,
	}

	zeron.place {
		at = "#chat-composer",
		before = function()
			local readSession = zeron.live("session")
			local captured = readSession()
			local mountSession = if type(captured) == "table" then captured.id else nil
			local disposed = false
			local function review()
				local chosen = selection:get()
				local sid, project = scope(readSession)
				if disposed or not sid or not chosen or chosen.session ~= sid or chosen.project ~= project then return nil end
				local latest = replyLink(zeron.context_of("message", chosen.id))
				return if latest and latest.url == chosen.url then latest else nil
			end
			ui.effect(function()
				local chosen = selection:get()
				if chosen and chosen.session == mountSession and not review() then selection:set(nil) end
			end)
			ui.on_cleanup(function()
				disposed = true
				local chosen = selection:peek()
				if chosen and chosen.session == mountSession then selection:set(nil) end
			end)
			local function line(key, prefix)
				return ui.text {
					function()
						local link = review()
						return if link and link[key] then prefix .. link[key] else ""
					end,
					literal = true, wrap = true, font = "$font.mono", text_size = "$font.size.sm", color = "$text.primary",
				}
			end
			return ui.show(function() return review() ~= nil end, ui.column {
				id = "merge-rehearsal-pr-review", w_full = true, min_w = 0,
				rounded = "$radius.lg", bg = "$surface.raised", gap = "$space.2", p = "$space.3",
				ui.text { "Review PR link from this reply", color = "$text.primary", literal = true },
				line("repo", "Repository: "),
				ui.show(function() local link = review() return link ~= nil and link.base ~= nil end, line("base", "Base: ")),
				line("head", "Branch: "),
				line("url", ""),
				ui.text { "GitHub will verify the branch and show the form. Nothing is submitted here.", color = "$text.secondary", literal = true, wrap = true },
				ui.row {
					w_full = true, wrap = true, gap = "$space.2",
					Button { "Open on GitHub", tone = "secondary", size = "xs", on_click = function()
						local link = review()
						if not link then return end
						selection:set(nil)
						zeron.open_url(link.url)
					end },
					Button { "Dismiss", tone = "secondary", size = "xs", on_click = function()
						if review() then selection:set(nil) end
					end },
				},
			})
		end,
	}
end

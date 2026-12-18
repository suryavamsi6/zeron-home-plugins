local Button = require("@ds/button")
local Links = require("./pull_request_link")
local Direct = require("./github_submit")
local Motion = require("@ds/motion")

return function(zeron)
	local route = ui.shared("zeron.route", { name = "home" })
	local page = ui.shared("zeron.page_session", nil)
	local active = ui.state("merge-rehearsal.pr-card", nil :: any)
	-- No approval or prepared plan survives a plugin reload.
	active:set(nil)
	local generation = 0

	local function windowScope()
		local here = route:get()
		if type(here) ~= "table" or here.name ~= "session" or type(here.session) ~= "string"
			or here.session == "" or page:get() ~= here.session then return nil end
		return here.session, if type(here.project) == "string" then here.project else nil
	end

	local function replyLink(message)
		if type(message) ~= "table" or message.role ~= "assistant"
			or type(message.id) ~= "string" or message.id == "" then return nil end
		return Links.find(message.text)
	end

	local function isCurrent(pick)
		if not pick then return false end
		local sid, project = windowScope()
		if sid ~= pick.session or project ~= pick.project then return false end
		local link = replyLink(zeron.context_of("message", pick.message))
		return link ~= nil and link.url == pick.url
	end

	local engine = Direct.new(Direct.stock(zeron), function()
		local model = active:get()
		return model ~= nil and isCurrent(model.pick)
	end)

	local function clear()
		active:set(nil)
		engine:cancel()
	end

	ui.effect(function()
		local model = active:get()
		if model and not isCurrent(model.pick) then clear() end
	end)

	local function publish(pick, stage, plan, result)
		local old = active:peek()
		if old and old.pick.token == pick.token and isCurrent(pick) then
			active:set({ pick = pick, stage = stage, plan = plan, result = result })
		end
	end

	local function select(readSession, readMessage)
		local scope, message = readSession(), readMessage()
		local sid, project = windowScope()
		local link = replyLink(message)
		if not sid or type(scope) ~= "table" or scope.id ~= sid or not link then return end
		local was = active:peek()
		if was and was.stage == "submitting" then return end
		clear()
		generation += 1
		local pick = { session = sid, project = project, message = message.id, url = link.url, token = generation }
		active:set({ pick = pick, stage = "checking", link = link })
		engine:prepare({ repo = link.repo, head = link.head, base = link.base }, function(plan)
			publish(pick, if plan then "ready" else "unavailable", plan, nil)
		end)
	end

	local function confirm(token)
		local model = active:peek()
		if not model or model.pick.token ~= token or model.stage ~= "ready" or not model.plan
			or model.plan.existing or not isCurrent(model.pick) then return end
		local pick, plan = model.pick, model.plan
		publish(pick, "submitting", plan, nil)
		engine:submit(plan, function(result)
			publish(pick, if result then "done" else "failed", plan, result)
		end)
	end

	zeron.place {
		-- Stock Zeron only mounts the hovered, non-streaming message action row.
		at = ".message-actions",
		after = function()
			local readSession, readMessage = zeron.live("session"), zeron.live("message")
			local alive = true
			ui.on_cleanup(function() alive = false end)
			return ui.show(function()
				local scope, sid = readSession(), windowScope()
				return sid ~= nil and type(scope) == "table" and scope.id == sid and replyLink(readMessage()) ~= nil
			end, Button {
				"Create PR", id = "merge-rehearsal-pick-pr", tone = "secondary", size = "xs",
				tooltip = "Prepare a pull request for review",
				on_click = function() if alive then select(readSession, readMessage) end end,
			})
		end,
	}

	local function reviewCard(token)
		local function model()
			local row = active:get()
			return if row and row.pick.token == token and isCurrent(row.pick) then row else nil
		end

		local function field(label, pickValue)
			return ui.row {
				w_full = true, gap = "$space.2", wrap = true, min_w = 0,
				ui.text { label, color = "$text.secondary", text_size = "$font.size.xs", literal = true },
				ui.text { function()
					local row = model()
					return if row then pickValue(row) else ""
				end, color = "$text.primary", text_size = "$font.size.sm", font = "$font.mono", literal = true, wrap = true, min_w = 0 },
			}
		end

		local function target(key)
			return function(row)
				local linked = replyLink(zeron.context_of("message", row.pick.message))
				return if row.plan and row.plan[key] then row.plan[key]
					elseif linked and linked[key] then linked[key]
					else "Not verified yet"
			end
		end

		local function is(stage)
			local row = model()
			return row ~= nil and row.stage == stage
		end

		local function existing()
			local row = model()
			return if row and row.result then row.result.url
				elseif row and row.plan then row.plan.existing
				else nil
		end

		local function openFallback()
			local row = active:peek()
			if not row or row.pick.token ~= token or not isCurrent(row.pick)
				or (row.stage ~= "unavailable" and row.stage ~= "failed") then return end
			local current = replyLink(zeron.context_of("message", row.pick.message))
			if not current or current.url ~= row.pick.url then return end
			clear()
			zeron.open_url(current.url)
		end

		local function motionIn(dx, delay)
			local running = nil
			ui.on_cleanup(function() if running then running:revert() end end)
			ui.effect(function()
				if Motion.reduced() and running then running:revert(); running = nil end
			end)
			return function(el)
				if not Motion.reduced_now() then
					running = anime.animate(el, { opacity = { 0, 1 }, y = { dx, 0 }, delay = delay, duration = 190, ease = "out(3)" })
				end
			end
		end

		return ui.column {
			id = "merge-rehearsal-pr-review", w_full = true, max_w = 720, min_w = 0,
			pointer_events = "none", rounded = "$radius.lg", border = 1, border_color = "$border",
			bg = "$surface.raised", gap = "$space.2", p = "$space.3", on_mount = motionIn(7, 0),
			ui.row {
				w_full = true, gap = "$space.2", wrap = true, items = "center",
				ui.text { "Pull request", grow = 1, color = "$text.primary", text_size = "$font.size.md", literal = true },
				ui.text {
					function()
						local row = model()
						if not row then return "" end
						if row.stage == "checking" then return "Checking branches" end
						if row.stage == "submitting" then return "Creating on GitHub" end
						if row.stage == "done" or (row.plan and row.plan.existing) then return "Open on GitHub" end
						if row.stage == "ready" then return "Ready to create" end
						return "Direct creation unavailable"
					end,
					color = "$text.secondary", text_size = "$font.size.xs", literal = true,
				},
			},
			ui.row {
				w_full = true, border = 1, border_color = "$border", rounded = "$radius.md", p = "$space.2", gap = "$space.2",
				on_mount = motionIn(4, 42),
				ui.column {
					w = 10, items = "center", justify = "between", relative = true,
					ui.div { absolute = true, top = 5, bottom = 5, left = 4, w = 1, bg = "$border" },
					ui.div { w = 8, h = 8, rounded = 4, bg = "$accent" },
					ui.div { w = 8, h = 8, rounded = 4, bg = "$text.secondary" },
				},
				ui.column {
					grow = 1, min_w = 0, gap = "$space.1",
					field("Repository", target("repo")), field("Head", target("head")), field("Base", target("base")),
					ui.show(function() local row = model(); return row ~= nil and row.plan ~= nil end, field("PR title", target("title"))),
				},
			},
			ui.text {
				function()
					if is("done") then return "GitHub confirmed this pull request." end
					if is("failed") or is("unavailable") then return "Check GitHub manually. Nothing will be pushed from here." end
					return "Only the pull request will be created. No commits or pushes."
				end,
				literal = true, color = "$text.secondary", text_size = "$font.size.xs", wrap = true,
			},
			ui.row {
				w_full = true, gap = "$space.2", wrap = true,
				ui.show(function() return is("ready") and existing() == nil end, Button {
					"Create pull request", tone = "primary", size = "xs", pointer_events = "auto", on_click = function() confirm(token) end,
				}),
				ui.show(function() return existing() ~= nil end, Button {
					"View pull request", tone = "secondary", size = "xs", pointer_events = "auto", on_click = function()
						local link = existing()
						if link then zeron.open_url(link) end
					end,
				}),
				ui.show(function() return is("unavailable") or is("failed") end, Button {
					"Open GitHub form manually", tone = "secondary", size = "xs", pointer_events = "auto", on_click = openFallback,
				}),
				ui.show(function() return not is("submitting") end, Button {
					"Dismiss", tone = "secondary", size = "xs", pointer_events = "auto", on_click = function()
						local row = active:peek()
						if row and row.pick.token == token and row.stage ~= "submitting" then clear() end
					end,
				}),
			},
		}
	end

	zeron.place {
		at = "#chat-composer",
		before = function()
			-- Stock's #chat-composer-dock is absolute and is the containing
			-- block. The SDK's plain wrapper is not relative. Only our
			-- controls opt into pointer input; the overlay occupies no flow box.
			return ui.row {
				absolute = true, left = 0, right = 0, bottom = "100%",
				justify = "center", pointer_events = "none", px = "$space.4", pb = "$space.7",
				ui.presence(function()
					local row = active:get()
					return if row and isCurrent(row.pick) then tostring(row.pick.token) else nil
				end, function(key) return reviewCard(tonumber(key)) end, { w_full = true, max_w = 720, pointer_events = "none" }),
			}
		end,
	}
end

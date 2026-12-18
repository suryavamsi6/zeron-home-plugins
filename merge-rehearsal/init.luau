local zeron = require("./zeron")("merge-rehearsal")
local Button = require("@ds/button")
local Motion = require("@ds/motion")

local files = {
	{ "Reconcile branch graph layout", "src/components/BranchGraph.tsx", "aa8b104", "Keep both changes" },
	{ "Refresh branch color tokens", "src/styles/tokens.css", "83be6f1", "Keep incoming tokens" },
	{ "Update branch graph assertions", "tests/branch-graph.test.ts", "a21c846", "Keep updated assertions" },
}
local ink = {
	text = "$text.primary",
	muted = "$text.secondary",
	warning = "$zeron.tone.warning.ink",
	success = "$zeron.tone.success.ink",
	merged = "$zeron.pr.merged",
}

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
local frames, frameMs = 4, 72

-- Replace only the unresolved part of each word. All punctuation and spaces
-- retain their positions, and replay is independent of random state.
local function scramble(value, frame)
	if frame == nil or frame >= frames then return value end
	local position = 0
	return (string.gsub(value, "[A-Za-z]+", function(word)
		local reveal = math.floor(#word * frame / frames)
		return (string.gsub(word, "[A-Za-z]", function(letter)
			position += 1
			reveal -= 1
			if reveal >= 0 then return letter end
			local i = ((position * 13 + frame * 11 + string.byte(letter)) % #alphabet) + 1
			if string.upper(letter) == string.sub(alphabet, i, i) then i = (i % #alphabet) + 1 end
			return string.sub(alphabet, i, i)
		end))
	end))
end

local function small(value, color)
	return ui.text { value, literal = true, color = color or ink.muted, text_size = "$font.size.xs", line_height = "$font.line.xs" }
end

local function mono(value)
	return ui.text { value, literal = true, color = ink.muted, font = "$font.mono", text_size = "$font.size.xs", line_height = "$font.line.xs", shrink = 0 }
end

local function badge(value, color, wash)
	return ui.row {
		gap = "$space.1", px = "$space.2", py = "$space.1", rounded = "$radius.sm", items = "center", shrink = 0,
		bg = wash or "$surface.sunken",
		ui.div { w = 6, h = 6, rounded = 3, bg = color, shrink = 0, aria_hidden = true },
		small(value, color),
	}
end

local function rail(color, head, tail)
	local above = ui.div { absolute = true, w = 1, left = 7, top = 0, bottom = "50%", bg = "$border.strong" }
	return ui.div {
		w = 16, self = "stretch", shrink = 0, relative = true, aria_hidden = true,
		if type(head) == "function" then ui.show(head, above) elseif head then above else nil,
		if tail then ui.div { absolute = true, w = 1, left = 7, top = "50%", bottom = 0, bg = "$border.strong" } else nil,
		ui.div { absolute = true, left = 4, top = "50%", y = -3, w = 7, h = 7, rounded = 4, bg = color },
	}
end

local function decoded(value, frame, color)
	local function showing()
		local current = frame:get()
		return current ~= nil and current < frames
	end
	return ui.div {
		relative = true, w_full = true, role = "status", label = value,
		-- A stable, named wrapper remains accessible even when the
		-- final copy is transparent to reserve its exact layout.
		ui.text {
			value, literal = true, aria_hidden = true, font = "$font.mono", color = color,
			text_size = "$font.size.xs", line_height = "$font.line.xs", truncate = true, w_full = true,
			opacity = function() return if showing() then 0 else 1 end,
		},
		ui.show(showing, ui.text {
			function() return scramble(value, frame:get()) end, literal = true, aria_hidden = true, pointer_events = "none",
			absolute = true, top = 0, left = 0, right = 0, font = "$font.mono", color = color,
			text_size = "$font.size.xs", line_height = "$font.line.xs", truncate = true,
		}),
	}
end

local function card()
	local phase, resolved = ui.use_state("idle"), ui.use_state(0)
	local openFrame, mergeFrame = ui.use_state(nil), ui.use_state(nil)
	local fileFrames = { ui.use_state(nil), ui.use_state(nil), ui.use_state(nil) }
	local panelRef, filesRef, progressRef = ui.ref(), { ui.ref(), ui.ref(), ui.ref() }, ui.ref()
	local generation, disposed, active = 0, false, nil

	local function stop()
		generation += 1
		local previous = active
		active = nil
		if previous then previous:revert() end
	end

	local function clearFrames()
		openFrame:set(nil)
		mergeFrame:set(nil)
		for _, frame in ipairs(fileFrames) do frame:set(nil) end
	end

	local function settle(final, count)
		stop()
		clearFrames()
		resolved:set(count)
		phase:set(final)
	end

	local function sequence()
		local timeline = anime.createTimeline({ autoplay = false })
		local run = generation
		local function call(at, fn)
			timeline:call(function()
				if generation == run and not disposed then fn() end
			end, at)
		end
		local function reveal(target, at, change)
			for i = 0, frames do
				local frame = i
				call(at + frame * frameMs, function()
					target:set(frame)
					if frame == 0 and change then change() end
				end)
			end
		end
		local function animate(target, at, offset)
			timeline:add(target, { y = { offset, 0 }, opacity = { 0.72, 1 }, duration = 235, ease = "out(3)" }, at)
		end
		active = timeline
		return timeline, call, reveal, animate
	end

	local function play()
		if disposed then return end
		if Motion.reduced_now() then settle("ready", #files); return end
		settle("preparing", 0)
		local t, call, reveal, animate = sequence()
		animate(panelRef, 0, 4)
		reveal(openFrame, 380, function() phase:set("open") end)
		call(1310, function() phase:set("resolving") end)
		animate(progressRef, 1310, 3)
		for i, target in ipairs(filesRef) do
			local ordinal, at = i, 1730 + (i - 1) * 575
			reveal(fileFrames[i], at, function() resolved:set(ordinal) end)
			animate(target, at, 3)
		end
		call(3360, function() phase:set("ready") end)
		animate(progressRef, 3360, 3)
		call(3620, clearFrames)
		t:play()
	end

	local function merge()
		if disposed or phase:peek() ~= "ready" then return end
		if Motion.reduced_now() then settle("merged", #files); return end
		settle("merging", #files)
		local t, call, reveal, animate = sequence()
		reveal(mergeFrame, 320, function() phase:set("merged") end)
		animate(progressRef, 320, 3)
		call(650, clearFrames)
		t:play()
	end

	ui.effect(function()
		if Motion.reduced() then
			local now = phase:peek()
			if now ~= "idle" then
				settle(if now == "merging" or now == "merged" then "merged" else "ready", #files)
			end
		end
	end)
	ui.on_cleanup(function()
		disposed = true
		stop()
	end)

	local function is(wanted)
		return function() return phase:get() == wanted end
	end
	local function hasMerge()
		local current = phase:get()
		return current == "resolving" or current == "ready" or current == "merging" or current == "merged"
	end
	local function hasChecks()
		local current = phase:get()
		return current == "ready" or current == "merging" or current == "merged"
	end
	local function conflictCount()
		local remaining = #files - resolved:get()
		return if remaining == 1 then "1 conflict" else string.format("%d conflicts", remaining)
	end

	local graph = { w_full = true, gap = 0 }
	table.insert(graph, ui.show(hasMerge, ui.row {
		w_full = true, min_w = 0, gap = "$space.2", px = "$space.2", items = "center", rounded = "$radius.sm", bg = "$surface.sunken",
		rail(ink.merged, false, true),
		ui.column {
			grow = 1, min_w = 0, gap = "$space.1", py = "$space.2",
			ui.text { "Merge main into feature/branch-graph", literal = true, truncate = true, color = ink.text, text_size = "$font.size.sm", weight = "$font.weight.medium" },
			small("Simulated merge commit"),
		},
		mono("e4f208c"),
	}))
	for i, file in ipairs(files) do
		local ordinal = i
		local function done() return resolved:get() >= ordinal end
		local function dotColor() return if done() then ink.success else ink.warning end
		table.insert(graph, ui.row {
			ref = filesRef[i], min_w = 0, w_full = true, gap = "$space.2", px = "$space.2", rounded = "$radius.sm", items = "center",
			hover = { bg = "$hover" },
			tooltip = function() return file[2] .. ": " .. (if done() then file[4] else "conflict with main") end,
			rail(dotColor, if i == 1 then hasMerge else true, true),
			ui.column {
				min_w = 0, grow = 1, gap = "$space.1", py = "$space.2",
				ui.text { file[1], literal = true, truncate = true, color = ink.text, text_size = "$font.size.sm" },
				ui.text { file[2], literal = true, truncate = true, tooltip = file[2], color = ink.muted, font = "$font.mono", text_size = "$font.size.xs", line_height = "$font.line.xs" },
				ui.show(function() return not done() end, small("Conflict · resolution pending", ink.warning)),
				ui.show(done, decoded(file[4], fileFrames[i], ink.success)),
			},
			mono(file[3]),
		})
	end
	table.insert(graph, ui.row {
		w_full = true, min_w = 0, gap = "$space.2", px = "$space.2", items = "center",
		rail("$border.strong", true, false),
		ui.column { min_w = 0, grow = 1, py = "$space.2", small("Branch from main") },
		mono("015df27"),
	})
	local checks = { w_full = true, wrap = true, gap = "$space.1" }
	for _, name in ipairs({ "Tests · 42 passed", "Lint passed", "Types passed", "Preview ready" }) do
		table.insert(checks, badge(name, ink.success, "$zeron.tone.success.wash"))
	end

	return ui.column {
		w_full = true, min_w = 0, gap = "$space.3", p = "$space.4",
		bg = "$surface.raised", border = 1, border_color = "$border", rounded = "$radius.lg",
		ui.row { w_full = true, wrap = true, gap = "$space.2", items = "center", mono("MERGE REHEARSAL / SAMPLE DATA"), mono("#128") },
		ui.column {
			ref = panelRef, w_full = true, min_w = 0, gap = "$space.1",
			ui.text { "A clean merge, one file at a time", wrap = true, color = ink.text, text_size = "$font.size.lg", weight = "$font.weight.semibold" },
			ui.text { "feature/branch-graph into main · no repository changes", wrap = true, font = "$font.mono", color = ink.muted, text_size = "$font.size.xs", line_height = "$font.line.xs" },
		},
		ui.column {
			w_full = true, min_w = 0, gap = "$space.1", bg = "$surface.base", border = 1, border_color = "$border.subtle", rounded = "$radius.md",
			ui.row {
				w_full = true, wrap = true, gap = "$space.2", px = "$space.2", py = "$space.2", items = "center",
				ui.show(is("idle"), badge("Sample PR", ink.muted)),
				ui.show(is("preparing"), badge("Preparing", ink.muted)),
				ui.show(function() return phase:get() == "open" or phase:get() == "resolving" or phase:get() == "ready" or phase:get() == "merging" end, badge("Open", ink.success, "$zeron.tone.success.wash")),
				ui.show(is("merged"), badge("Merged", ink.merged)),
				ui.show(function() return phase:get() ~= "idle" and phase:get() ~= "preparing" end, small(conflictCount)),
			},
			ui.div { h = 1, bg = "$border.subtle", w_full = true, aria_hidden = true },
			ui.column(graph),
		},
		ui.column {
			ref = progressRef, w_full = true, min_w = 0, gap = "$space.2",
			ui.show(hasChecks, ui.row(checks)),
			ui.show(is("idle"), small("Three sample conflicts · play to rehearse")),
			ui.show(is("preparing"), small("Preparing the sample pull request")),
			ui.show(is("open"), decoded("Pull request opened", openFrame, ink.success)),
			ui.show(is("resolving"), small(function() return string.format("Resolving · %d of %d resolved", resolved:get(), #files) end)),
			ui.show(is("ready"), small("Ready to merge (simulation only)", ink.success)),
			ui.show(is("merging"), small("Simulating the merge")),
			ui.show(is("merged"), decoded("Merged into main (simulation only)", mergeFrame, ink.merged)),
		},
		ui.row {
			w_full = true, wrap = true, gap = "$space.2",
			Button { "Play / replay", on_click = play },
			Button { "Reset", tone = "secondary", on_click = function() if not disposed then settle("idle", 0) end end },
			ui.show(is("ready"), Button { "Simulate merge", tone = "secondary", on_click = merge }),
		},
	}
end

zeron.place {
	at = ".message-assistant >> .md-code.lang-merge-rehearsal",
	after = card,
}

zeron.place {
	at = "slot:git.branch",
	after = require("./pull_request")(zeron),
}

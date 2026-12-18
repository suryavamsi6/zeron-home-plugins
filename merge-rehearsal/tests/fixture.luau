local placement, prPlacement
local activeBranch, activeSession, activePage
local opened = {}
local appReduced, systemReduced = false, false
local timelines, effects, disposes = {}, {}, {}
function require(name)
	if name == "./zeron" then
		return function(id)
			assert(id == "merge-rehearsal")
			return {
				place = function(spec)
					if spec.at == "slot:git.branch" then assert(not prPlacement); prPlacement = spec
					else assert(not placement); placement = spec end
				end,
				live = function(key)
					assert(key == "git_branch" or key == "session")
					return if key == "git_branch" then function() return activeBranch end else function() return activeSession end
				end,
				open_url = function(url) table.insert(opened, url) end,
			}
		end
	elseif name == "./pull_request" then
		return loadReview()
	elseif name == "@ds/dialog" then
		return { Dialog = function(props) props.kind = "dialog"; return props end }
	elseif name == "@ds/motion" then
		local function reduced() return appReduced or systemReduced end
		return { reduced = reduced, reduced_now = reduced }
	end
	assert(name == "@ds/button", name)
	return function(props) props.kind = "button"; return props end
end
local function state(value)
	return {
		get = function() return value end,
		peek = function() return value end,
		set = function(_, nextValue) value = nextValue end,
	}
end
local function node(kind)
	return function(props) props.kind = kind; return props end
end
ui = {
	use_state = state, ref = function() return {} end,
	shared = function(key) assert(key == "zeron.page_session"); return { get = function() return activePage end } end,
	column = node("column"), row = node("row"), div = node("div"), text = node("text"),
	show = function(test, child) return { kind = "conditional", test = test, child } end,
	effect = function(fn) table.insert(effects, fn); fn() end,
	on_cleanup = function(fn) table.insert(disposes, fn) end,
}
anime = {
	createTimeline = function(config)
		assert(config.autoplay == false)
		local t = { callbacks = {}, animations = {}, reverted = false, started = false }
		function t:add(target, props, at) table.insert(self.animations, { target, props, at }) end
		function t:call(fn, at) table.insert(self.callbacks, { fn = fn, at = at, order = #self.callbacks + 1 }) end
		function t:play()
			self.started = true
			table.sort(self.callbacks, function(a, b) return a.at < b.at or (a.at == b.at and a.order < b.order) end)
		end
		function t:revert() self.reverted = true end
		table.insert(timelines, t)
		return t
	end,
}
local function visit(tree, fn, showAll)
	if tree.kind == "conditional" and not showAll and not tree.test() then return end
	fn(tree)
	for _, child in ipairs(tree) do
		if type(child) == "table" then visit(child, fn, showAll) end
	end
end
local function find(tree, predicate)
	local found
	visit(tree, function(n) if not found and predicate(n) then found = n end end)
	return found
end
local function countText(tree, label)
	local count = 0
	visit(tree, function(n)
		if n.kind == "text" and (if type(n[1]) == "function" then n[1]() else n[1]) == label then count += 1 end
	end)
	return count
end
local function has(tree, label) return countText(tree, label) > 0 end
local function button(tree, label)
	return assert(find(tree, function(n) return n.kind == "button" and n[1] == label end), label).on_click
end
local function untilAt(timeline, time)
	for _, event in ipairs(timeline.callbacks) do
		if event.at <= time and not event.fired then event.fired = true; event.fn() end
	end
end
local function glyphs(tree, label)
	local stable = assert(find(tree, function(n) return n.role == "status" and n.label == label end), label)
	assert(stable[1].aria_hidden == true, "accessible wording is on the stable status wrapper")
	local decorative = find(stable, function(n) return n.kind == "text" and type(n[1]) == "function" end)
	if decorative then
		assert(decorative.aria_hidden == true and decorative.pointer_events == "none")
		return decorative[1]()
	end
	assert(stable[1].opacity() == 1)
	return stable[1][1]
end
local function assertScramble(before, after)
	assert(before ~= after and #before == #after)
	for i = 1, #after do
		local character = string.sub(after, i, i)
		if not string.match(character, "[A-Za-z]") then
			assert(string.sub(before, i, i) == character, "punctuation and spaces retain their slots")
		end
	end
end
-- REAL_PLUGIN_ENTRY --
assert(placement.at == ".message-assistant >> .md-code.lang-merge-rehearsal")
local card, unrelated = placement.after(), placement.after()
local pending = "Conflict · resolution pending"
assert(#timelines == 0 and has(card, "Sample PR") and countText(card, pending) == 3)
assert(not has(card, "Merge main into feature/branch-graph"))

local function themePaint(name)
	local used = {}
	visit(card, function(n)
		for _, key in ipairs({ "bg", "color", "border_color", "font" }) do
			local value = n[key]
			if type(value) == "function" then value = value() end
			if value ~= nil then
				assert(type(value) == "string" and string.sub(value, 1, 1) == "$", "hard-coded theme property " .. key)
				used[value] = name .. ":" .. value
			end
		end
	end, true)
	return used
end

button(card, "Play / replay")()
local first = timelines[1]
assert(first.started and #first.animations == 6 and has(card, "Preparing"))
untilAt(first, 380)
assert(has(card, "Open") and has(card, "3 conflicts"))
local label = "Pull request opened"
local seed1 = glyphs(card, label)
assertScramble(seed1, label)
untilAt(first, 452)
local seed2 = glyphs(card, label)
assertScramble(seed2, label)
assert(seed1 ~= seed2)
assert(themePaint("light")["$surface.raised"] == "light:$surface.raised")
assert(themePaint("dark")["$zeron.pr.merged"] == "dark:$zeron.pr.merged")
assert(themePaint("custom")["$font.mono"] == "custom:$font.mono")
assert(#timelines == 1 and glyphs(card, label) == seed2, "repaint must not restart or advance motion")
untilAt(first, 668)
assert(glyphs(card, label) == label)
untilAt(first, 1310)
assert(countText(card, "Merge main into feature/branch-graph") == 1 and has(card, "3 conflicts"))
untilAt(first, 1730)
assert(has(card, "2 conflicts") and has(card, "Resolving · 1 of 3 resolved"))
assertScramble(glyphs(card, "Keep both changes"), "Keep both changes")
untilAt(first, 2305)
assert(has(card, "1 conflict") and has(card, "Resolving · 2 of 3 resolved"))
assert(glyphs(card, "Keep both changes") == "Keep both changes", "older text must not decode again")
untilAt(first, 2880)
assert(has(card, "0 conflicts") and countText(card, pending) == 0)
untilAt(first, 3620)
assert(has(card, "Ready to merge (simulation only)") and has(card, "Tests · 42 passed"))
assert(has(card, "Lint passed") and has(card, "Types passed") and has(card, "Preview ready"))
assert(has(unrelated, "Sample PR") and countText(unrelated, pending) == 3)

button(card, "Simulate merge")()
local second = timelines[2]
assert(first.reverted and has(card, "Simulating the merge"))
untilAt(second, 320)
local merged = "Merged into main (simulation only)"
assertScramble(glyphs(card, merged), merged)
untilAt(second, 650)
assert(glyphs(card, merged) == merged)

button(card, "Play / replay")()
local third = timelines[3]
assert(second.reverted)
untilAt(third, 380)
assert(glyphs(card, label) == seed1, "replay must be deterministic")
button(card, "Reset")()
untilAt(third, 9999)
assert(third.reverted and has(card, "Sample PR") and countText(card, pending) == 3)

appReduced = true
button(card, "Play / replay")()
assert(#timelines == 3 and has(card, "Ready to merge (simulation only)"))
assert(glyphs(card, "Keep both changes") == "Keep both changes")
button(card, "Simulate merge")()
assert(#timelines == 3 and glyphs(card, merged) == merged)
appReduced = false
button(card, "Play / replay")()
local fourth = timelines[4]
untilAt(fourth, 380)
systemReduced = true
effects[1]()
untilAt(fourth, 9999)
assert(fourth.reverted and has(card, "Ready to merge (simulation only)") and #timelines == 4)
systemReduced = false
effects[1]()
assert(#timelines == 4, "restoring animation must not replay existing text")

button(card, "Play / replay")()
local fifth = timelines[5]
disposes[1]()
untilAt(fifth, 9999)
assert(fifth.reverted and has(card, "Preparing"), "unmounted callbacks must be inert")
assert(has(unrelated, "Sample PR"))
print("PASS: exact marker, independent cards, vertical history, deterministic and accessible decode, semantic theme repaint, app/OS reduced motion, replay, reset and cleanup")

assert(prPlacement.at == "slot:git.branch", "the stock composer does not expose verified branch evidence")
local before = #effects
local review = prPlacement.after()
assert(#effects == before + 1)
local refresh = effects[#effects]
local dialog = assert(find(review, function(n) return n.kind == "dialog" end))
local function stockButton()
	return find(review, function(n) return n.kind == "button" and n.id == "merge-rehearsal-create-pr" end)
end
local feature = {
	session = "chat-1", device = "device-1", cwd = "/fixture/repo",
	branch = "feature/readme", upstream = "origin/feature/readme", base = "origin/main", remote = "origin",
	remote_url = "https://github.com/sample/test-repo.git", pushed = true,
	ahead = 0, behind = 0, base_ahead = 3, head = string.rep("a", 40),
}
local function loadBranch(overrides)
	activeBranch = table.clone(feature)
	for key, value in pairs(overrides or {}) do activeBranch[key] = value end
	refresh()
end
assert(not stockButton() and not dialog.open:peek() and #opened == 0)
activeSession, activePage = { id = "chat-1" }, "chat-1"
for _, values in ipairs({
	{ base_ahead = 0 }, { base_ahead = -1 }, { base_ahead = 1.25 },
	{ base_ahead = math.huge }, { base_ahead = "1" }, { base_ahead = false }, { pushed = false },
	{ ahead = 1 }, { behind = 1 }, { ahead = false },
	{ upstream = false }, { upstream = "fork/feature/readme" }, { upstream = "origin/other" },
	{ branch = false }, { branch = "" }, { branch = "(detached)", upstream = false },
	{ branch = "main", upstream = "origin/main" },
	{ base = false }, { base = "main" }, { base = "upstream/main" },
	{ base = "origin/../main" }, { base = "origin/main?expand=1" },
	{ head = "" }, { head = "initial" }, { head = string.rep("g", 40) },
	{ device = false }, { cwd = false }, { session = "chat-other" },
	{ remote_url = "https://github.com.evil.example/sample/repo" },
	{ remote_url = "https://github.com@evil.example/sample/repo" },
	{ remote_url = "https://github.com/sample/../" },
	{ remote_url = "ssh://git@github.com:2222/sample/repo" },
	{ remote_url = "https://github.com/sample/repo?token=fixture" },
	{ remote_url = "git@example.com:sample/repo" },
	{ branch = "feature/new\nline", upstream = "origin/feature/new\nline" },
	{ branch = "feature/side..ways", upstream = "origin/feature/side..ways" },
	{ branch = "feature/bad\\path", upstream = "origin/feature/bad\\path" },
	{ branch = "feature/hidden/.secret", upstream = "origin/feature/hidden/.secret" },
}) do
	loadBranch(values)
	assert(not stockButton(), "ineligible Git snapshot exposed the action")
end
loadBranch()
assert(stockButton() and not dialog.open:peek())
assert(dialog.confirm.disabled())
dialog.confirm.on_click()
assert(#opened == 0, "direct confirm, without review, must stay inert")
stockButton().on_click()
assert(dialog.open:peek() and not dialog.confirm.disabled() and #opened == 0)
local fields = dialog.build()
assert(has(fields, "Repository: sample/test-repo") and has(fields, "Base: main") and has(fields, "Compare: feature/readme"))
dialog.open:set(false)
dialog.confirm.on_click()
assert(#opened == 0, "cancelled review must never open")
stockButton().on_click()
dialog.confirm.on_click()
assert(#opened == 1 and opened[1] == "https://github.com/sample/test-repo/compare/main...feature/readme?expand=1")
dialog.confirm.on_click()
assert(#opened == 1 and not dialog.open:peek(), "review is single-use")

stockButton().on_click()
activeBranch = table.clone(feature)
activeBranch.branch, activeBranch.upstream = "feature/other", "origin/feature/other"
activeBranch.head = string.rep("b", 40)
dialog.confirm.on_click()
assert(#opened == 1, "switch before reactive refresh must not open a stale destination")
refresh()
assert(not dialog.open:peek() and stockButton())
stockButton().on_click()
activePage = "chat-2"
refresh()
assert(not stockButton() and not dialog.open:peek())
dialog.confirm.on_click()
assert(#opened == 1, "different active session must not use previous approval")

activeSession, activePage = nil, "chat-1"
loadBranch()
assert(stockButton(), "a tracked Git slot may use the host's active session if the tab has no local context")
stockButton().on_click()
loadBranch({ cwd = "/fixture/new-checkout" })
assert(not stockButton() and not dialog.open:peek(), "old Git evidence following a new checkout must be withheld")
loadBranch({ cwd = "/fixture/new-checkout", head = string.rep("c", 40), branch = "feature/docs+api", upstream = "origin/feature/docs+api", remote_url = "git@github.com:sample/test-repo.git" })
assert(stockButton())
stockButton().on_click()
dialog.confirm.on_click()
assert(opened[2] == "https://github.com/sample/test-repo/compare/main...feature/docs%2Bapi?expand=1")
assert(#timelines == 5, "real browser handoff must not play fake PR progress")
print("PASS: trusted pushed GitHub snapshot only; invalid/base/diverged/stale branches hidden; exact explicit one-use review; allowed origin; no simulated outcome")

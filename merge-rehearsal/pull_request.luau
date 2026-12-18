local Button = require("@ds/button")
local Dialog = require("@ds/dialog").Dialog

local function github(remote)
	if type(remote) ~= "string" or #remote > 200 then return nil end
	local owner, repo = string.match(remote, "^https://github%.com/([^/]+)/([^/]+)/?$")
	if not owner then owner, repo = string.match(remote, "^git@github%.com:([^/]+)/([^/]+)$") end
	if not owner then owner, repo = string.match(remote, "^ssh://git@github%.com/([^/]+)/([^/]+)$") end
	if not owner or not repo then return nil end
	repo = string.gsub(repo, "%.git$", "")
	if #owner > 39 or not string.match(owner, "^[A-Za-z0-9][A-Za-z0-9%-]*$")
		or #repo > 100 or repo == "." or repo == ".." or not string.match(repo, "^[A-Za-z0-9_.%-]+$")
	then return nil end
	return owner .. "/" .. repo
end

local function branchName(value)
	if type(value) ~= "string" or #value == 0 or #value > 240 or not utf8.len(value)
		or string.match(value, "[%z%c%s~^:?%[%*\\]")
		or string.find(value, "..", 1, true) or string.find(value, "@{", 1, true) or value == "@"
		or string.sub(value, 1, 1) == "-" or string.sub(value, 1, 1) == "/"
		or string.sub(value, -1) == "/" or string.sub(value, -1) == "." or string.find(value, "//", 1, true)
	then return nil end
	for part in string.gmatch(value, "[^/]+") do
		if string.sub(part, 1, 1) == "." or string.sub(part, -5) == ".lock" then return nil end
	end
	return value
end

local function encoded(value)
	return (string.gsub(value, "[^A-Za-z0-9%-%._~/]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

local function tuple(...)
	local values = table.pack(...)
	local parts = {}
	for i = 1, values.n do
		local value = tostring(values[i] or "")
		table.insert(parts, tostring(#value) .. ":" .. value)
	end
	return table.concat(parts)
end

local function identify(branch, session)
	if type(branch) ~= "table" or type(session) ~= "table" or type(session.id) ~= "string" or session.id == ""
		or branch.session ~= session.id or type(branch.cwd) ~= "string" or branch.cwd == ""
		or type(branch.device) ~= "string" or branch.device == "" then return nil end
	return tuple(branch.session, branch.device, branch.cwd)
end

local function qualify(branch, scope)
	if not scope then return nil end
	local repo = github(branch.remote_url)
	local head = branchName(branch.branch)
	local remote = branch.remote
	if not repo or not head or type(remote) ~= "string" or not string.match(remote, "^[A-Za-z0-9_.%-]+$")
		or branch.upstream ~= remote .. "/" .. head or type(branch.base) ~= "string"
		or string.sub(branch.base, 1, #remote + 1) ~= remote .. "/" then return nil end
	local base = branchName(string.sub(branch.base, #remote + 2))
	local oid = branch.head
	local count = branch.base_ahead
	if not base or head == base or type(oid) ~= "string" or not string.match(oid, "^%x+$") or (#oid ~= 40 and #oid ~= 64)
		or branch.pushed ~= true or branch.ahead ~= 0 or branch.behind ~= 0
		or type(count) ~= "number" or count < 1 or count == math.huge or count ~= math.floor(count) then return nil end
	local evidence = tuple(repo, remote, base, head, oid, count)
	return {
		evidence = evidence,
		key = tuple(scope, evidence),
		repo = repo,
		base = base,
		head = head,
		url = "https://github.com/" .. repo .. "/compare/" .. encoded(base) .. "..." .. encoded(head) .. "?expand=1",
	}
end

return function(zeron)
	return function()
		local readBranch = zeron.live("git_branch")
		local readScopedSession = zeron.live("session")
		local pageSession = ui.shared("zeron.page_session", nil)
		local function readSession()
			local page = pageSession:get()
			local scoped = readScopedSession()
			if type(page) ~= "string" or page == "" or (scoped ~= nil and (type(scoped) ~= "table" or scoped.id ~= page)) then return nil end
			return { id = page }
		end
		local available, reviewed = ui.use_state(nil), ui.use_state(nil)
		local open = ui.use_state(false)
		local lastScope, lastEvidence, waitForNew = nil, nil, nil
		ui.effect(function()
			local branch = readBranch()
			local scope = identify(branch, readSession())
			local next = qualify(branch, scope)
			-- The stock Git view can temporarily pair a new checkout with
			-- its prior status. On a scope switch, don't reuse identical
			-- Git evidence until the native view reports a new snapshot.
			if scope and lastScope and scope ~= lastScope then waitForNew = lastEvidence end
			if scope then lastScope = scope end
			if next and next.evidence == waitForNew then next = nil end
			if next then lastEvidence, waitForNew = next.evidence, nil end
			available:set(next)
			local approval = reviewed:peek()
			if approval and (not next or approval.key ~= next.key) then
				reviewed:set(nil)
				open:set(false)
			end
		end)
		local function current()
			local branch = readBranch()
			local watching = available:peek()
			local fresh = qualify(branch, identify(branch, readSession()))
			return if fresh and watching and fresh.key == watching.key then fresh else nil
		end
		local function canOpen()
			local approved = reviewed:get()
			local latest = available:get()
			return approved ~= nil and latest ~= nil and approved.key == latest.key
		end
		local function reviewField(label, key)
			return ui.text {
				function()
					local target = reviewed:get()
					return if target then label .. target[key] else ""
				end,
				literal = true, wrap = true, color = "$text.primary", font = "$font.mono", text_size = "$font.size.sm",
			}
		end

		return ui.row {
			shrink = 0, items = "center",
			ui.show(function() return available:get() ~= nil end, Button {
				"Create PR",
				id = "merge-rehearsal-create-pr",
				tone = "secondary", size = "xs",
				tooltip = "Review on GitHub. The plugin won't submit a pull request.",
				on_click = function()
					local next = current()
					if not next then return end
					reviewed:set(next)
					open:set(true)
				end,
			}),
			Dialog {
				open = open,
				title = "Review pull request destination",
				body = "Zeron reports a pushed branch with commits ahead of the base shown below. Review the comparison on GitHub and submit there. This plugin won't commit, push, submit, or merge.",
				cancel = "Cancel",
				confirm = {
					label = "Open GitHub compare",
					disabled = function() return not canOpen() end,
					keep_open = true,
					on_click = function()
						local approval = reviewed:peek()
						local latest = current()
						if not open:peek() or not approval or not latest or approval.key ~= latest.key then return end
						open:set(false)
						reviewed:set(nil)
						zeron.open_url(latest.url)
					end,
				},
				build = function()
					return ui.column { w_full = true, gap = "$space.2",
						reviewField("Repository: ", "repo"),
						reviewField("Base: ", "base"),
						reviewField("Compare: ", "head"),
					}
				end,
			},
		}
	end
end

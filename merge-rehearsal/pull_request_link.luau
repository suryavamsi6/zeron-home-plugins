-- A deliberately small allowlist, not a general URL or Markdown parser.
local function ref(raw)
	if #raw == 0 or #raw > 240 or string.find(raw, "[^A-Za-z0-9_./%+%%%-%@]") then return nil end
	local value = string.gsub(raw, "%%(%x%x)", function(hex)
		local byte = tonumber(hex, 16)
		if byte == 47 or byte == 43 or byte == 64 then return string.char(byte) end
		return "%" .. hex
	end)
	if string.find(value, "%%") or string.sub(value, 1, 1) == "-" or string.sub(value, 1, 1) == "/"
		or string.sub(value, -1) == "/" or string.sub(value, -1) == "." or value == "@"
		or string.find(value, "..", 1, true) or string.find(value, "//", 1, true)
	then return nil end
	for part in string.gmatch(value, "[^/]+") do
		if string.sub(part, 1, 1) == "." or string.sub(part, -5) == ".lock" then return nil end
	end
	return value
end

local function parse(url)
	if type(url) ~= "string" or #url > 760 then return nil end
	local owner, repo, path = string.match(url, "^https://github%.com/([^/]+)/([^/]+)/(.+)$")
	if not owner or #owner > 39 or not string.match(owner, "^[A-Za-z0-9][A-Za-z0-9%-]*$")
		or #repo > 100 or repo == "." or repo == ".." or not string.match(repo, "^[A-Za-z0-9_.%-]+$")
	then return nil end
	local query = string.find(path, "?", 1, true)
	if query then
		if string.sub(path, query) ~= "?expand=1" or string.sub(path, 1, 8) ~= "compare/" then return nil end
		path = string.sub(path, 1, query - 1)
	end
	local head = string.match(path, "^pull/new/(.+)$")
	local base
	if head then
		head = ref(head)
	else
		local left, right = string.match(path, "^compare/(.-)%.%.%.(.+)$")
		if not left then return nil end
		base, head = ref(left), ref(right)
		if not base or head == base then return nil end
	end
	if not head then return nil end
	return { url = url, repo = owner .. "/" .. repo, head = head, base = base }
end

local function find(text)
	if type(text) ~= "string" or #text > 65536 then return nil end
	local chosen, ambiguous, fence, comment, html, quoting = nil, false, nil, false, false, false
	local function add(url)
		local target = parse(url)
		if target then
			if chosen and chosen.url ~= target.url then ambiguous = true end
			chosen = target
		end
	end
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		line = string.gsub(line, "\r$", "")
		local indent, body = string.match(line, "^( *)(.*)$")
		local marker = string.match(body, "^(`+)")
		if not marker then marker = string.match(body, "^(~+)") end
		if fence then
			if marker and #marker >= #fence and string.sub(marker, 1, 1) == string.sub(fence, 1, 1)
				and string.match(string.sub(body, #marker + 1), "^%s*$")
			then fence = nil end
		elseif quoting or string.match(body, "^>") or string.match(body, "^[-+*]%s+>") or string.match(body, "^%d+[.)]%s+>") then
			-- A paragraph may continue a block quote without another ">".
			quoting = not string.match(line, "^%s*$")
		elseif marker and #marker >= 3 and #indent < 4 then
			fence = marker
		elseif comment or string.find(line, "<!--", 1, true) then
			comment = not string.find(line, "-->", 1, true)
		elseif html or string.find(line, "</?[A-Za-z][A-Za-z0-9%-]*[%s/>]") then
			html = not string.match(line, "^%s*$")
		elseif #indent < 4 and #line <= 8192 and not string.match(body, "^[>%s]")
			and not string.find(line, "`", 1, true) and not string.find(line, "\\", 1, true)
		then
			-- Accept ordinary inline links, but never images, labels that are
			-- themselves URLs, or angle-bracket HTML. Match autolinks/bare URLs
			-- only as standalone tokens, not inside other link syntax.
			local unlinked = string.gsub(line, "()%[([^%[%]<>]+)%]%(([^%s%)]+)%)", function(at, label, url)
				local target = string.match(url, "^<([^<>]+)>$") or url
				local shown = string.match(label, "^%s*(.-)%s*$")
				if string.sub(line, math.max(1, at - 1), at - 1) ~= "!"
					and (not string.find(shown, "://", 1, true) or shown == target)
				then add(target) end
				return " "
			end)
			-- Links wrapped by Markdown emphasis/punctuation or a nontrivial
			-- HTML construct are ambiguous here. A narrow rejection is safer.
			if not string.find(unlinked, "[%[%]{}]") then
				for token in string.gmatch(unlinked, "%S+") do
					local wrapped = string.match(token, "^<(https://[^<>]+)>$")
					if wrapped then add(wrapped)
					elseif not string.find(token, "[<>]") then add(token) end
				end
			end
		end
	end
	return if ambiguous then nil else chosen
end

return { parse = parse, find = find }

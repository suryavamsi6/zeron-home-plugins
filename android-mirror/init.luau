-- Android Mirror: a live Android emulator/device display in Zeron's side panel.
-- Frames are captured over adb (screencap + pull) and drawn in a
-- panel tab; taps, swipes, keys and text are injected back over adb input.
-- Agents drive the same primitives through this plugin's tools.

local zeron = require("./zeron")("android-mirror")

local PanelHome = require("@ds/panel_home")
local Button = require("@ds/button")
local IconButtonModule = require("@ds/icon_button")
local IconButton = IconButtonModule.IconButton
local TextField = require("@ds/text_field")
local Icon = require("@ds/icon")

-- ---------------------------------------------------------------------------
-- Shared state (keyed: one mirror, shared by every open tab)
-- ---------------------------------------------------------------------------

local streaming = ui.state("android-mirror.streaming", true)
local devices = ui.state("android-mirror.devices", {} :: { any })
local chosen = ui.state("android-mirror.chosen", "")
local frame_src = ui.state("android-mirror.frame_src", "")
local frame_count = ui.state("android-mirror.frame_count", 0)
local frame_w = ui.state("android-mirror.frame_w", 0)
local frame_h = ui.state("android-mirror.frame_h", 0)
local problem = ui.state("android-mirror.problem", "" :: string)
local latency = ui.state("android-mirror.latency", 0)
local capturing = false
local refreshing = false
local rotation = 0
local next_scan = 0

local ROTATIONS = 8
local KEYCODES = {
	back = 4, home = 3, recents = 187, power = 26,
	volup = 24, voldown = 25, enter = 66, del = 67,
}

-- ---------------------------------------------------------------------------
-- Paths and adb helpers
-- ---------------------------------------------------------------------------

local function run(program: string, args: { string }, timeout: number?): any
	return zeron.run(program, args, { timeout = timeout or 30 })
end

local function errtext(err: any): string
	local text = if type(err) == "table" and err.message then tostring(err.message) else tostring(err)
	local rest = string.match(text, "^[%a_]+: (.*)$") or text
	if #rest > 160 then
		rest = string.sub(rest, 1, 160) .. "…"
	end
	return rest
end

local function say(text: string)
	problem:set(text)
end

-- Parse `adb devices` output into { { serial, state } }.
local function parse_devices(out: string): { any }
	local list = {}
	local ready = { device = true, unauthorized = true, offline = true, recovery = true, sideload = true }
	for line in string.gmatch(out, "[^\r\n]+") do
		local serial, state = string.match(line, "^(%S+)%s+(%a+)%s*$")
		if serial and state and ready[state] and not string.find(serial, "^%*") then
			table.insert(list, { serial = serial, state = state })
		end
	end
	return list
end

-- The sandbox has no getenv. Recent Windows adb reports its local log
-- path with escaped backslashes. Never use a path supplied by a device.
local root: string? = nil
local function data_root(): string
	if root then return root end
	local r = run("adb", { "server-status" }, 10):await()
	local log = string.match(r.stdout or "", 'log_absolute_path:%s*"([^"]+)"') or ""
	log = string.gsub(log, "\\\\", "\\")
	local base = string.match(log, "^(%a:\\.+\\AppData\\Local)\\Temp\\[^\\]+$")
	assert(base, "Expected Windows adb server-status with a standard Local\\Temp log path")
	root = base
	return base
end

local function expand_path(path: string): string
	local out = string.gsub(path, "/", "\\")
	if string.sub(out, 1, 2) == "~\\" then
		local rest = string.sub(out, 3)
		if string.sub(rest, 1, 7) == ".zeron\\" then
			return data_root() .. "\\Zeron\\" .. string.sub(rest, 8)
		end
		return string.gsub(data_root(), "\\AppData\\Local$", "") .. "\\" .. rest
	end
	return out
end

local function select_device(serial: string)
	if chosen:peek() ~= serial then
		frame_src:set("")
		frame_w:set(0)
		frame_h:set(0)
		frame_count:set(0)
		chosen:set(serial)
	end
end

local function discover(): { any }
	local r = run("adb", { "devices" }, 15):await()
	if r.status ~= 0 then
		error("adb devices: " .. errtext(r.stderr ~= "" and r.stderr or r.stdout), 0)
	end
	local list = parse_devices(r.stdout)
	devices:set(list)
	local serial = ""
	for _, d in list do
		if d.state == "device" and (serial == "" or d.serial == chosen:peek()) then
			serial = d.serial
		end
	end
	select_device(serial)
	if serial == "" then
		frame_src:set("")
		say(if #list == 0 then "No devices. Start an emulator or plug a phone in." else "No ready device. Check USB authorization or wait for boot.")
	else
		say("")
	end
	next_scan = os.clock() + 5
	return list
end

local function refresh_devices()
	if refreshing then return end
	refreshing = true
	ui.task(function()
		local ok, err = pcall(discover)
		refreshing = false
		if not ok then
			select_device("")
			devices:set({})
			say(errtext(err))
			next_scan = os.clock() + 5
		end
	end)
end

local function active_device(): string?
	local serial = chosen:peek()
	return if serial ~= "" then serial else nil
end

-- Keep the tool's capture separate from the panel's in-flight PNG.
local function screenshot(dev: string, remote: string, dest: string)
	local shot = run("adb", { "-s", dev, "shell", "screencap " .. remote }, 20):await()
	if shot.status ~= 0 then
		error("screencap: " .. errtext(shot.stderr ~= "" and shot.stderr or shot.stdout), 0)
	end
	local pulled = run("adb", { "-s", dev, "pull", remote, dest }, 20):await()
	if pulled.status ~= 0 then
		error("pull: " .. errtext(pulled.stderr ~= "" and pulled.stderr or pulled.stdout), 0)
	end
end

-- Bound to the panel. Discover devices that boot after the tab opens;
-- never start an emulator. A slow pull must not overlap the next capture.
local function tick()
	if not streaming:peek() or not zeron.window(true).shown or capturing or refreshing then return end
	local dev = active_device()
	if not dev then
		if os.clock() >= next_scan then refresh_devices() end
		return
	end
	capturing = true
	local started = os.clock()
	rotation = (rotation + 1) % ROTATIONS
	local name = "zmirror-f" .. tostring(rotation) .. ".png"
	ui.task(function()
		local ok, err = pcall(function()
			local dest = data_root() .. "\\Zeron\\plugins\\android-mirror\\" .. name
			screenshot(dev, "/sdcard/.zmirror.png", dest)
		end)
		capturing = false
		if dev ~= active_device() or not streaming:peek() then return end
		if not ok then
			frame_src:set("")
			say(errtext(err))
			if os.clock() >= next_scan then refresh_devices() end
			return
		end
		frame_src:set(name)
		frame_count:set(frame_count:peek() + 1)
		latency:set(math.floor((os.clock() - started) * 1000))
		say("")
	end)
end

-- ---------------------------------------------------------------------------
-- Input injection
-- ---------------------------------------------------------------------------

local function input(args: { string })
	local dev = active_device()
	if not dev or not streaming:peek() or frame_src:peek() == "" then
		return
	end
	local words = "input"
	for _, a in args do
		words = words .. " " .. a
	end
	ui.task(function()
		local r = run("adb", { "-s", dev, "shell", words }, 10):await()
		if r.status ~= 0 then zeron.toast(errtext(r.stderr)) end
	end)
end

local function tap(x: number, y: number)
	input({ "tap", tostring(math.floor(x + 0.5)), tostring(math.floor(y + 0.5)) })
end

local function swipe(x1: number, y1: number, x2: number, y2: number, ms: number)
	input({
		"swipe",
		tostring(math.floor(x1 + 0.5)), tostring(math.floor(y1 + 0.5)),
		tostring(math.floor(x2 + 0.5)), tostring(math.floor(y2 + 0.5)),
		tostring(math.max(10, math.floor(ms))),
	})
end

local function keyevent(code: number)
	input({ "keyevent", tostring(code) })
end

-- Quote as one Android shell word. input text uses %s for spaces.
local function text_word(text: string): string
	assert(text ~= "" and not string.find(text, "[^ -~]"), "Expected printable ASCII text")
	assert(not string.find(text, "%s", 1, true), "Literal %s is not supported by adb input text")
	local word = string.gsub(text, " ", "%%s")
	return "'" .. string.gsub(word, "'", "'\\''") .. "'"
end

local function type_text(text: string)
	local ok, word = pcall(text_word, text)
	if ok then input({ "text", word }) else zeron.toast(errtext(word)) end
end

-- ---------------------------------------------------------------------------
-- Agent tools
-- ---------------------------------------------------------------------------

local function tool_device(args: any): string
	if type(args.device) == "string" and args.device ~= "" then
		return args.device
	end
	if not active_device() then discover() end
	local dev = active_device()
	if not dev then error("No Android device is ready", 0) end
	return dev
end

local function shell(dev: string, args: { string }, timeout: number?): any
	local r = run("adb", { "-s", dev, "shell", table.concat(args, " ") }, timeout or 20):await()
	if r.status ~= 0 then
		error("adb shell: " .. errtext(r.stderr ~= "" and r.stderr or r.stdout), 0)
	end
	return r
end

zeron.tool {
	name = "android_devices",
	run = function(_args: any, _call: any): any
		return { devices = discover() }
	end,
}

zeron.tool {
	name = "android_capture",
	run = function(args: any, call: any): any
		local dev = tool_device(args)
		local dest = type(args.path) == "string" and args.path or nil
		if not dest then
			-- default: beside the calling chat's checkout, where the agent can read it
			local cwd = nil
			if call and call.chat then
				local s = zeron.sessions()[call.chat]
				cwd = s and s.cwd
			end
			if type(cwd) == "string" and cwd ~= "" then
				dest = expand_path(cwd) .. "\\.android-mirror.png"
			else
				dest = data_root() .. "\\Temp\\zmirror-agent.png"
			end
		end
		dest = expand_path(dest)
		assert(string.match(dest, "^%a:\\") and string.match(string.lower(dest), "%.png$"), "Expected an absolute Windows PNG path")
		screenshot(dev, "/sdcard/.zmirror-agent.png", dest)
		local size = shell(dev, { "wm", "size" }, 10)
		local w, h = string.match(size.stdout or "", ".*%s(%d+)x(%d+)")
		return { path = dest, device = dev, width = tonumber(w), height = tonumber(h) }
	end,
}

zeron.tool {
	name = "android_tap",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		assert(type(args.x) == "number" and type(args.y) == "number", "x and y must be numbers")
		shell(dev, { "input", "tap", tostring(math.floor(args.x)), tostring(math.floor(args.y)) }, 10)
		return { ok = true, device = dev }
	end,
}

zeron.tool {
	name = "android_swipe",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		local ms = if type(args.duration) == "number" then args.duration else 300
		shell(dev, {
			"input", "swipe",
			tostring(math.floor(args.x1)), tostring(math.floor(args.y1)),
			tostring(math.floor(args.x2)), tostring(math.floor(args.y2)),
			tostring(math.floor(ms)),
		}, 10)
		return { ok = true, device = dev }
	end,
}

zeron.tool {
	name = "android_key",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		local code = args.key
		if type(code) == "string" then
			code = KEYCODES[string.lower(code)]
		end
		assert(type(code) == "number", "key must be a number or one of back/home/recents/power/volup/voldown/enter/del")
		shell(dev, { "input", "keyevent", tostring(code) }, 10)
		return { ok = true, device = dev }
	end,
}

zeron.tool {
	name = "android_text",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		assert(type(args.text) == "string", "text must be a string")
		shell(dev, { "input", "text", text_word(args.text) }, 10)
		return { ok = true, device = dev }
	end,
}

zeron.tool {
	name = "android_install",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		assert(type(args.apk) == "string" and args.apk ~= "", "apk must be a path")
		local r = run("adb", { "-s", dev, "install", "-r", expand_path(args.apk) }, 300):await()
		if r.status ~= 0 or string.find(r.stdout .. r.stderr, "[Ff]ailure") then
			error("install failed: " .. errtext(r.stdout .. " " .. r.stderr), 0)
		end
		return { ok = true, device = dev, output = r.stdout }
	end,
}

zeron.tool {
	name = "android_launch",
	run = function(args: any, _call: any): any
		local dev = tool_device(args)
		assert(type(args.package) == "string" and args.package ~= "", "package must be a package name")
		assert(string.match(args.package, "^[%a_][%w_.]*$"), "Invalid Android package")
		local r
		if type(args.activity) == "string" and args.activity ~= "" then
			assert(string.match(args.activity, "^[%w_.$]+$"), "Invalid Android activity")
			r = shell(dev, { "am", "start", "-n", "'" .. args.package .. "/" .. args.activity .. "'" }, 15)
		else
			r = shell(dev, { "monkey", "-p", args.package, "-c", "android.intent.category.LAUNCHER", "1" }, 15)
		end
		local output = (r.stdout or "") .. " " .. (r.stderr or "")
		if string.find(output, "Error:") or string.find(output, "Error type") or string.find(output, "No activities found") then
			error("launch failed: " .. errtext(output), 0)
		end
		return { ok = true, device = dev }
	end,
}

-- ---------------------------------------------------------------------------
-- The mirror view
-- ---------------------------------------------------------------------------

local function key_button(icon: any, label: string, code: number): Node
	return IconButton {
		icon = icon :: any,
		label = label,
		tooltip = label,
		tone = "quiet",
		size = "md",
		on_click = function()
			keyevent(code)
		end,
	}
end

local function mirror_area(): Node
	-- pointer bookkeeping for tap/swipe detection
	local pressing = ui.use_state(false)
	local start_x = ui.use_state(0)
	local start_y = ui.use_state(0)
	local start_t = ui.use_state(0)
	local last_x = ui.use_state(0)
	local last_y = ui.use_state(0)
	local box_w = ui.use_state(0)
	local box_h = ui.use_state(0)

	local function to_device(lx: number, ly: number): (number, number)
		local w, h = box_w:peek(), box_h:peek()
		local dw, dh = frame_w:peek(), frame_h:peek()
		if w <= 0 or h <= 0 or dw <= 0 or dh <= 0 then
			return 0, 0
		end
		return math.clamp(lx / w * dw, 0, dw - 1), math.clamp(ly / h * dh, 0, dh - 1)
	end

	return ui.div {
		w_full = true,
		max_w = 480,
		aspect = function(): number
			local w, h = frame_w:get(), frame_h:get()
			if w > 0 and h > 0 then
				return w / h
			end
			return 9 / 19
		end,
		relative = true,
		overflow = "hidden",
		rounded = "$radius.lg",
		bg = "#000000",
		cursor = "pointer",
		focusable = true,
		label = "Android screen. Tap or drag to control the device.",
		on_click = function(_e: any)
			-- coordinate-free in plugin context; kept for focus/activation only
		end,
		on_resize = function(size: any)
			box_w:set(size.w)
			box_h:set(size.h)
		end,
		on_press = function(e: any)
			pressing:set(true)
			start_x:set(e.local_x)
			start_y:set(e.local_y)
			last_x:set(e.local_x)
			last_y:set(e.local_y)
			start_t:set(os.clock())
		end,
		on_pointer_move = function(e: any)
			if not pressing:peek() then
				return
			end
			last_x:set(e.local_x)
			last_y:set(e.local_y)
		end,
		on_release = function(e: any)
			if not pressing:peek() then
				return
			end
			pressing:set(false)
			local dt = (os.clock() - start_t:peek()) * 1000
			local x1, y1 = to_device(start_x:peek(), start_y:peek())
			-- release events may not carry coordinates; fall back to the last move
			local ex = if type(e) == "table" and type(e.local_x) == "number" then e.local_x else last_x:peek()
			local ey = if type(e) == "table" and type(e.local_y) == "number" then e.local_y else last_y:peek()
			local x2, y2 = to_device(ex, ey)
			-- decide from the drag distance in device pixels, not from whether
			-- move events fired: they may not reach plugins at all.
			local dist = math.abs(x2 - x1) + math.abs(y2 - y1)
			if frame_w:peek() <= 0 or box_w:peek() <= 0 or box_h:peek() <= 0 then
				return
			end
			if dist > 60 then
				-- input swipe interpolates uniformly, so duration sets the fling
				-- velocity; real drag times are too slow to read as a fling.
				swipe(x1, y1, x2, y2, math.clamp(dist / 3, 100, 280))
			elseif dt >= 500 then
				-- a held press: long-press on the device
				swipe(x1, y1, x1, y1, math.min(dt, 2000))
			else
				tap(x1, y1)
			end
		end,
		on_wheel = function(e: any): boolean?
			local dw, dh = frame_w:peek(), frame_h:peek()
			if dw <= 0 or dh <= 0 then
				return nil
			end
			local cx, cy = dw / 2, dh / 2
			local dy = if type(e.dy) == "number" then e.dy else 0
			if math.abs(dy) < 1 then
				return nil
			end
			local travel = dh / 3
			if dy < 0 then
				swipe(cx, cy + travel / 2, cx, cy - travel / 2, 220)
			else
				swipe(cx, cy - travel / 2, cx, cy + travel / 2, 220)
			end
			return true
		end,
		ui.image {
			src = function(): string
				return frame_src:get()
			end,
			w_full = true,
			h_full = true,
			fit = "contain",
			pointer_events = "none",
			aria_hidden = true,
			on_load = function(size: any)
				if size.w > 0 and size.h > 0 then
					if frame_w:peek() ~= size.w or frame_h:peek() ~= size.h then
						frame_w:set(size.w)
						frame_h:set(size.h)
					end
				end
			end,
		},
	}
end

local function empty_state(): Node
	return ui.column {
		w_full = true,
		gap = "$space.3",
		items = "center",
		py = "$space.6",
		ui.div {
			color = "$text.tertiary",
			Icon { name = "smartphone" :: any, size = 32 },
		},
		ui.text {
			function(): string
				local p = problem:get()
				if p ~= "" then
					return p
				end
				if streaming:get() then
					return "Waiting for the first frame…"
				end
				return "The mirror is paused."
			end,
			text_size = "$font.size.sm",
			color = "$text.secondary",
			align = "center",
		},
	}
end

local function mirror_tab(_tab: any): Node
	local typed = ui.use_state("")
	-- re-discover devices when the tab opens
	refresh_devices()
	-- the mirror's heartbeat, tied to this tab's lifetime
	local interval = math.max(150, math.floor(tonumber(zeron.setting("interval"):peek()) or 500))
	ui.every(interval, tick)

	return ui.column {
		w_full = true,
		h_full = true,
		gap = "$space.2",
		px = "$space.2",
		py = "$space.2",

		-- toolbar: device picker, refresh, stream toggle
		ui.row {
			w_full = true,
			gap = "$space.2",
			items = "center",
			ui.text {
				function(): string
					local list = devices:get()
					local now = chosen:get()
					if now ~= "" then
						return now
					end
					if #list == 0 then
						return "No device"
					end
					return list[1] and list[1].serial or "No device"
				end,
				grow = 1,
				min_w = 0,
				truncate = true,
				text_size = "$font.size.sm",
				color = "$text.secondary",
			},
			Button {
				"Next device",
				size = "sm",
				tone = "secondary",
				on_click = function()
					local ready = {}
					local current = 0
					for _, d in devices:peek() do
						if d.state == "device" then
							table.insert(ready, d.serial)
							if d.serial == chosen:peek() then current = #ready end
						end
					end
					if #ready > 1 then select_device(ready[current % #ready + 1]) else refresh_devices() end
				end,
			},
			IconButton {
				icon = "refresh" :: any,
				label = "Refresh devices",
				tooltip = "Refresh devices",
				tone = "quiet",
				size = "sm",
				on_click = function()
					refresh_devices()
				end,
			},
			Button {
				ui.text {
					function(): string
						return if streaming:get() then "Pause" else "Resume"
					end,
					text_size = "$font.size.sm",
				},
				tone = "secondary",
				size = "sm",
				on_click = function()
					streaming:set(not streaming:peek())
				end,
			},
		},

		-- the screen, or why there is none
		ui.scroll {
			w_full = true,
			grow = 1,
			min_h = 0,
			ui.column {
				w_full = true,
				gap = "$space.2",
				items = "center",
				ui.show(function(): boolean
					return frame_src:get() ~= ""
				end, mirror_area()),
				ui.show(function(): boolean
					return frame_src:get() == ""
				end, empty_state()),
			},
		},

		-- navigation keys
		ui.row {
			w_full = true,
			gap = "$space.1",
			items = "center",
			justify = "center",
			key_button("arrow-left", "Back", KEYCODES.back),
			key_button("smartphone", "Home", KEYCODES.home),
			key_button("list", "Recents", KEYCODES.recents),
			ui.div { w = 12, h = 1 },
			key_button("check", "Enter", KEYCODES.enter),
			key_button("alt-arrow-up", "Volume up", KEYCODES.volup),
			key_button("alt-arrow-down", "Volume down", KEYCODES.voldown),
		},

		-- type text into the device
		ui.row {
			w_full = true,
			gap = "$space.2",
			items = "center",
			TextField {
				value = typed,
				placeholder = "Type into the device…",
				name = "Type into the device",
				size = "sm",
				grow = 1,
				w_full = true,
				icon = "keyboard" :: any,
				clearable = true,
				on_commit = function(text: string)
					if text ~= "" then
						type_text(text)
						typed:set("")
					end
				end,
			},
			Button {
				"Type",
				tone = "secondary",
				size = "sm",
				on_click = function()
					local text = typed:peek()
					if text ~= "" then
						type_text(text)
						typed:set("")
					end
				end,
			},
		},

		-- status line
		ui.row {
			w_full = true,
			gap = "$space.2",
			items = "center",
			ui.text {
				function(): string
					local n = frame_count:get()
					if n == 0 then
						return ""
					end
					local ms = latency:get()
					local w, h = frame_w:get(), frame_h:get()
					return string.format("%dx%d · %d ms/frame · %d frames", w, h, ms, n)
				end,
				grow = 1,
				min_w = 0,
				truncate = true,
				text_size = "$font.size.xs",
				color = "$text.tertiary",
			},
		},
	}
end

zeron.tab("mirror", function(tab: any): Node
	return mirror_tab(tab)
end)

-- Only accept our frame basenames from keyed state across hot reloads.
if not string.match(frame_src:peek(), "^zmirror%-f[0-7]%.png$") then
	frame_src:set("")
end

-- ---------------------------------------------------------------------------
-- Panel home row
-- ---------------------------------------------------------------------------

local function open_mirror(panel: any)
	panel.open_tab { kind = "mirror", title = "Android", icon = "smartphone", data = { key = "mirror" } }
end


zeron.place {
	at = "hook:panel.empty",
	after = function(): Node
		local panel = zeron.context("panel")
		if not panel then
			return ui.div {}
		end
		-- the A key while the panel home is focused opens the mirror,
		-- as the built-in rows' letters do
		local key = zeron.live("panel_key")
		local now = key()
		local seen = if type(now) == "table" then now.n else nil
		ui.effect(function()
			local k = key()
			if type(k) ~= "table" or k.n == seen then
				return
			end
			seen = k.n
			local letter = string.upper(tostring(k.key or ""))
			if letter == "A" then
				ui.after(0, function()
					open_mirror(panel)
				end)
			end
		end)
		return PanelHome.Choice {
			id = "android-mirror-open",
			icon = "smartphone" :: any,
			label = "Android mirror",
			key = "A",
			on_click = function()
				open_mirror(panel)
			end,
		}
	end,
}

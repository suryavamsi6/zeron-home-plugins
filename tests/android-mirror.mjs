// npm install --no-save --no-package-lock luau-web && node tests/android-mirror.mjs
import { readFileSync } from 'node:fs';
import { LuauState } from 'luau-web';
const src = readFileSync(new URL('../android-mirror/init.luau', import.meta.url), 'utf8');
const state = await LuauState.createAsync();
try {
  const test = state.loadstring(String.raw`
local handlers, calls = {}, {}
local list = 'phone\tdevice\nemulator-5554\tdevice\n'
local status = 0
local sdk = {
    tab = function() end, place = function() end,
    tool = function(t) handlers[t.name] = t.run end,
    window = function() return {shown = true} end,
    run = function(program, args)
        assert(program == 'adb')
        table.insert(calls, args)
        local out = ''
        if args[1] == 'devices' then out = list end
        if args[1] == 'server-status' then out = [[log_absolute_path: "C:\\Users\\Test User\\AppData\\Local\\Temp\\adb.log"]] end
        if args[4] == 'wm size' then out = 'Physical size: 1080x2400\nOverride size: 720x1600' end
        return {await = function() return {status = status, stdout = out, stderr = 'failed'} end}
    end,
}
local function require(path)
    if path == './zeron' then return function() return sdk end end
    return {}
end
local ui = {
    task = function(fn) fn() end,
    state = function(_, v)
        return {peek = function() return v end, set = function(_, n) v = n end}
    end,
}
${src}
assert(#calls == 0, 'plugin startup must be idle')
handlers.android_key({key='home'})
assert(calls[2][2] == 'phone' and calls[2][4] == 'input keyevent 3')
handlers.android_text({device='emulator-5554', text='hello & world'})
assert(calls[3][2] == 'emulator-5554' and calls[3][4] == "input text 'hello%s&%sworld'")
assert(not pcall(handlers.android_launch, {package='bad;name'}))
assert(#calls == 3)
status = 1
assert(not pcall(handlers.android_tap, {x=10,y=20}))
status = 0
tick()
assert(frame_src:peek() == 'zmirror-f1.png', problem:peek())
assert(calls[#calls][5] == [[C:\Users\Test User\AppData\Local\Zeron\plugins\android-mirror\zmirror-f1.png]])
local capture = handlers.android_capture({path='~/.zeron/scratch/test.png'})
assert(capture.path == [[C:\Users\Test User\AppData\Local\Zeron\scratch\test.png]])
assert(capture.width == 720 and capture.height == 1600)
assert(calls[#calls-1][4] == '/sdcard/.zmirror-agent.png')
list = 'phone\toffline\nemulator-5554\tdevice\n'
handlers.android_devices()
assert(chosen:peek() == 'emulator-5554' and frame_src:peek() == '')
list = ''
handlers.android_devices()
assert(not pcall(handlers.android_key, {key='home'}))
`, 'android-mirror', true);
  await test();
  console.log('Android Mirror mocked adb checks passed');
} finally {
  state.destroy();
}

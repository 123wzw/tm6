function love.conf(t)
    local jit = jit or {}
    local os_name = jit.os or (package.config:sub(1,1) == "\\" and "Windows") or "Windows"

    if os_name == "Windows" then
        local ffi = require("ffi")
        local kernel32 = ffi.load("kernel32.dll")
        ffi.cdef[[
            DWORD SetDllDirectoryA(const char* lpPathName);
        ]]
        pcall(function()
            local baseDir = arg and arg[0] and arg[0]:match("^(.*[\\/])") or ""
            if baseDir ~= "" then
                kernel32.SetDllDirectoryA(baseDir .. "lib\\win")
            end
        end)

        package.cpath = "lib/win/?.dll;lib/?.dll;" .. package.cpath
    end

    t.identity = "audio_terrain_editor"
    t.version = "11.5"
    t.console = true
    t.accelerometerjoystick = false
    t.externalstorage = false

    t.window.title = "Audio Terrain Editor — 音频驱动生成艺术编辑器"
    t.window.icon = nil
    t.window.width = 1600
    t.window.height = 900
    t.window.borderless = false
    t.window.resizable = true
    t.window.minwidth = 1024
    t.window.minheight = 600
    t.window.fullscreen = false
    t.window.fullscreentype = "desktop"
    t.window.vsync = 1
    t.window.msaa = 0
    t.window.display = 1
    t.window.highdpi = false

    t.modules.audio = true
    t.modules.data = true
    t.modules.event = true
    t.modules.font = true
    t.modules.graphics = true
    t.modules.image = true
    t.modules.joystick = false
    t.modules.keyboard = true
    t.modules.math = true
    t.modules.mouse = true
    t.modules.physics = false
    t.modules.sound = true
    t.modules.system = true
    t.modules.thread = true
    t.modules.timer = true
    t.modules.touch = false
    t.modules.video = false
    t.modules.window = true
end

local ExportPipeline = {}
ExportPipeline.__index = ExportPipeline

local ENCRYPTION_KEY = string.char(0x7F, 0x3A, 0x9C, 0xD4, 0x2B, 0x8E, 0x15, 0xF2,
                                   0x69, 0x4D, 0xA1, 0x07, 0xC8, 0xE3, 0x5B, 0x71)

local function xorEncryptDecrypt(data, key)
    local result = {}
    local keyLen = #key
    for i = 1, #data do
        local byte = string.byte(data, i)
        local keyByte = string.byte(key, ((i - 1) % keyLen) + 1)
        result[i] = string.char(bit.bxor(byte, keyByte))
    end
    return table.concat(result)
end

local function generateRuntimeKey()
    local key = ""
    for i = 1, 16 do
        key = key .. string.char(math.random(0, 255))
    end
    return key
end

local RUNTIME_TEMPLATE = [[
local ffi = require("ffi")
local jit = jit or {}

local function xorDecrypt(data, key)
    local result = {}
    local keyLen = #key
    for i = 1, #data do
        local byte = string.byte(data, i)
        local keyByte = string.byte(key, ((i - 1) % keyLen) + 1)
        result[i] = string.char(bit.bxor(byte, keyByte))
    end
    return table.concat(result)
end

local ENCRYPTED_ASSETS = %s
local ASSET_KEY = %s

local function loadEncryptedAsset(path)
    local data = love.filesystem.read(path .. ".enc")
    if data then
        return xorDecrypt(data, ASSET_KEY)
    end
    return nil
end

local function setupDLLPath()
    local os_name = jit.os or "Windows"
    local libDir
    if os_name == "Windows" then libDir = "lib/win/"
    elseif os_name == "Linux" then libDir = "lib/linux/"
    elseif os_name == "OS X" then libDir = "lib/osx/"
    else libDir = "lib/win/" end

    if love and love.filesystem then
        local srcDir = love.filesystem.getSourceBaseDirectory and love.filesystem.getSourceBaseDirectory() or ""
        if srcDir ~= "" then
            package.cpath = srcDir .. "/" .. libDir .. "?.dll;" .. srcDir .. "/?.dll;" .. package.cpath
        end
    end
end

setupDLLPath()

local terrainGen = require("modules.terrain_generator")
local audioEngine = require("modules.audio_engine")
local nodeEditor = require("modules.node_editor")

local engine = audioEngine:new()
engine:init()
local terrain = terrainGen:new()
terrain:init()
local nodes = nodeEditor:new()
nodes:init()

local exportData = %s
if exportData then
    nodes:deserialize(exportData.nodeGraph or {})
end

local audioPath = %s
if audioPath and audioPath ~= "nil" then
    local decryptedPath = audioPath
    if ENCRYPTED_ASSETS and ENCRYPTED_ASSETS[audioPath] then
        local decrypted = loadEncryptedAsset(audioPath)
        if decrypted then
            local tempFile = love.filesystem.getSaveDirectory() .. "/_temp_" .. audioPath
            local f = io.open(tempFile, "wb")
            if f then
                f:write(decrypted)
                f:close()
                decryptedPath = tempFile
            end
        end
    end
    engine:loadFile(decryptedPath)
end

local isPlaying = false

function love.load()
    if audioPath and audioPath ~= "nil" then
        engine:play()
        isPlaying = true
    end
end

function love.update(dt)
    if isPlaying then
        local playTime = engine:getPlaybackTime()
        local duration = engine:getDuration()
        if playTime >= duration then
            engine:seek(0)
            engine:play()
        end
        local spectrum = engine:getSpectrumAtTime(playTime)
        local params = engine:mapSpectrumToParams(spectrum)
        local onsetStrength, onsetDist = engine:getRecentOnset(playTime, 0.3)
        params.onsetStrength = onsetStrength
        params.onsetDistance = onsetDist
        terrain:updateFromParams(params, dt)
    end
end

function love.draw()
    terrain:draw({ x = 0, y = 0, w = love.graphics.getWidth(), h = love.graphics.getHeight() })
end

function love.keypressed(key)
    if key == "space" then
        if isPlaying then
            engine:pause()
            isPlaying = false
        else
            engine:play()
            isPlaying = true
        end
    elseif key == "escape" then
        love.event.quit()
    end
end

function love.quit()
    engine:destroy()
end
]]

function ExportPipeline:new()
    local o = setmetatable({}, self)
    o.tempDir = nil
    o.progress = 0
    o.status = ""
    o.luaJITPath = "luajit"
    return o
end

function ExportPipeline:init()
end

function ExportPipeline:export(project, outputPath)
    self.progress = 0
    self.status = "准备导出..."

    local ok, err = self:validateProject(project)
    if not ok then return false, err end

    self.progress = 0.1
    self.status = "创建临时目录..."

    local tempDir = self:createTempDir()
    if not tempDir then return false, "无法创建临时目录" end
    self.tempDir = tempDir

    self.progress = 0.2
    self.status = "复制项目文件..."

    ok, err = self:copyProjectFiles(project, tempDir)
    if not ok then self:cleanup(); return false, err end

    self.progress = 0.35
    self.status = "加密资源文件..."

    local runtimeKey = generateRuntimeKey()
    local encryptedAssets = {}

    if project.audioPath and project.audioPath ~= "" then
        local filename = self:getFilename(project.audioPath)
        local assetPath = "assets/" .. filename
        if self:encryptAsset(assetPath, runtimeKey) then
            encryptedAssets[assetPath] = true
            if love.filesystem.getInfo(assetPath) then
                love.filesystem.remove(assetPath)
            end
        end
    end

    self.progress = 0.5
    self.status = "编译 Lua 字节码..."

    ok, err = self:compileBytecode(tempDir)
    if not ok then
        self.status = "字节码编译失败，使用源码模式: " .. tostring(err)
    end

    self.progress = 0.7
    self.status = "生成运行时入口..."

    ok, err = self:generateRuntime(project, tempDir, encryptedAssets, runtimeKey)
    if not ok then self:cleanup(); return false, err end

    self.progress = 0.85
    self.status = "打包 .love 文件..."

    ok, err = self:packLoveFile(tempDir, outputPath)
    if not ok then self:cleanup(); return false, err end

    self.progress = 1.0
    self.status = "导出完成"
    self:cleanup()
    return true
end

function ExportPipeline:validateProject(project)
    if not project then return false, "无项目数据" end
    if not project.audioPath or project.audioPath == "" then
        return false, "项目未包含音频文件"
    end
    return true
end

function ExportPipeline:createTempDir()
    local tempBase = love.filesystem.getSaveDirectory()
    local tempName = "export_" .. os.time() .. "_" .. math.random(1000, 9999)
    local tempPath = tempBase .. "/" .. tempName

    local ok = love.filesystem.createDirectory(tempName)
    if not ok then
        return nil
    end

    return tempPath
end

function ExportPipeline:copyProjectFiles(project, tempDir)
    local dirsToCreate = {
        "modules", "libs", "libs/ffi", "core", "shaders", "assets", "lib", "lib/win", "lib/linux", "lib/osx"
    }

    for _, dir in ipairs(dirsToCreate) do
        love.filesystem.createDirectory(dir)
    end

    local filesToCopy = {
        "modules/audio_engine.lua",
        "modules/terrain_generator.lua",
        "modules/node_editor.lua",
        "libs/ffi/sndfile.lua",
        "libs/ffi/fftw3.lua",
        "core/config.lua",
        "core/project.lua",
    }

    for _, filepath in ipairs(filesToCopy) do
        if love.filesystem.getInfo(filepath) then
            local content = love.filesystem.read(filepath)
            if content then
                local ok = love.filesystem.write(filepath, content)
                if not ok then
                    return false, "无法复制文件: " .. filepath
                end
            end
        end
    end

    local dllFiles = {
        { path = "lib/win/libsndfile-1.dll", required = true },
        { path = "lib/win/libfftw3-3.dll", required = true },
        { path = "lib/win/lua51.dll", required = false },
    }

    for _, dll in ipairs(dllFiles) do
        if love.filesystem.getInfo(dll.path) then
            local content = love.filesystem.read(dll.path)
            if content then
                love.filesystem.write(dll.path, content)
            end
        elseif dll.required then
            local srcDir = love.filesystem.getSourceBaseDirectory and love.filesystem.getSourceBaseDirectory() or ""
            if srcDir ~= "" then
                local f = io.open(srcDir .. "/" .. dll.path, "rb")
                if f then
                    local data = f:read("*a")
                    f:close()
                    love.filesystem.write(dll.path, data)
                end
            end
        end
    end

    if project.audioPath and project.audioPath ~= "" then
        local filename = self:getFilename(project.audioPath)
        local audioContent = self:readExternalFile(project.audioPath)
        if audioContent then
            love.filesystem.write("assets/" .. filename, audioContent)
        end
    end

    return true
end

function ExportPipeline:compileBytecode(tempDir)
    local luaFiles = {
        "modules/audio_engine.lua",
        "modules/terrain_generator.lua",
        "modules/node_editor.lua",
        "libs/ffi/sndfile.lua",
        "libs/ffi/fftw3.lua",
        "core/config.lua",
        "core/project.lua",
    }

    local compiledCount = 0
    local failedCount = 0

    for _, filepath in ipairs(luaFiles) do
        if love.filesystem.getInfo(filepath) then
            local outputPath = filepath:gsub("%.lua$", ".luac")
            local ok = self:compileSingleFile(filepath, outputPath)
            if ok then
                compiledCount = compiledCount + 1
            else
                failedCount = failedCount + 1
            end
        end
    end

    if failedCount > 0 and compiledCount == 0 then
        return false, "所有字节码编译失败"
    end

    return true
end

function ExportPipeline:compileSingleFile(inputPath, outputPath)
    local content = love.filesystem.read(inputPath)
    if not content then return false end

    local chunk, err = load(content, "@" .. inputPath, "t")
    if not chunk then
        return false, "语法错误: " .. tostring(err)
    end

    local ok, compiled = pcall(string.dump, chunk, true)
    if ok and compiled then
        love.filesystem.write(outputPath, compiled)
        return true
    end

    return false
end

function ExportPipeline:encryptAsset(filepath, runtimeKey)
    local content = love.filesystem.read(filepath)
    if not content then
        local f = io.open(filepath, "rb")
        if f then
            content = f:read("*a")
            f:close()
        end
    end
    if not content then return false end

    local encrypted = xorEncryptDecrypt(content, runtimeKey)
    love.filesystem.write(filepath .. ".enc", encrypted)
    return true
end

function ExportPipeline:generateRuntime(project, tempDir, encryptedAssets, runtimeKey)
    local nodeGraphData = "{}"
    if project.nodeGraph then
        local serializer = require("core.serializer")
        nodeGraphData = serializer:serialize(project.nodeGraph) or "{}"
    end

    local audioPath = "nil"
    if project.audioPath and project.audioPath ~= "" then
        local filename = self:getFilename(project.audioPath)
        audioPath = '"' .. "assets/" .. filename .. '"'
    end

    local assetsList = "{}"
    if encryptedAssets and next(encryptedAssets) then
        local serializer = require("core.serializer")
        assetsList = serializer:serialize(encryptedAssets) or "{}"
    end

    local keyLiteral = ""
    for i = 1, #runtimeKey do
        keyLiteral = keyLiteral .. string.format("\\x%02X", string.byte(runtimeKey, i))
    end
    local keyString = '"' .. keyLiteral .. '"'

    local runtimeCode = string.format(RUNTIME_TEMPLATE, assetsList, keyString, nodeGraphData, audioPath)

    love.filesystem.write("main.lua", runtimeCode)

    local confCode = [[
function love.conf(t)
    local jit = jit or {}
    local os_name = jit.os or "Windows"
    if os_name == "Windows" then
        package.cpath = "lib/win/?.dll;lib/?.dll;" .. package.cpath
        local ffi = require("ffi")
        pcall(function()
            local kernel32 = ffi.load("kernel32.dll")
            ffi.cdef[[DWORD SetDllDirectoryA(const char*);]]
            local baseDir = arg and arg[0] and arg[0]:match("^(.*[\\/])") or ""
            if baseDir ~= "" then
                kernel32.SetDllDirectoryA(baseDir .. "lib\\win")
            end
        end)
    end
    t.identity = "audio_terrain_game"
    t.version = "11.5"
    t.console = false
    t.window.title = "Audio Terrain Game"
    t.window.width = 1280
    t.window.height = 720
    t.window.resizable = true
    t.modules.audio = true
    t.modules.sound = true
end
]]
    love.filesystem.write("conf.lua", confCode)

    return true
end

function ExportPipeline:packLoveFile(tempDir, outputPath)
    local files = love.filesystem.getDirectoryItems("")
    local allFiles = {}

    local function collectFiles(baseDir)
        local items = love.filesystem.getDirectoryItems(baseDir)
        for _, item in ipairs(items) do
            local path = baseDir == "" and item or baseDir .. "/" .. item
            local info = love.filesystem.getInfo(path)
            if info then
                if info.type == "file" then
                    table.insert(allFiles, path)
                elseif info.type == "directory" then
                    collectFiles(path)
                end
            end
        end
    end

    collectFiles("")

    local zip = self:createZipArchive(allFiles)
    if not zip then return false, "无法创建 ZIP 存档" end

    love.filesystem.write("temp_export.love", zip)

    local finalPath = outputPath or "exported_game.love"
    local content = love.filesystem.read("temp_export.love")
    if content then
        local ok = love.filesystem.write(finalPath, content)
        if not ok then return false, "无法写入输出文件" end
    end

    return true
end

function ExportPipeline:createZipArchive(fileList)
    local localHeaders = {}
    local centralHeaders = {}
    local fileDatas = {}

    for _, filepath in ipairs(fileList) do
        local content = love.filesystem.read(filepath)
        if content then
            local data = self:compressFile(filepath, content)
            table.insert(fileDatas, data)
        end
    end

    if #fileDatas == 0 then return nil end

    local offset = 0
    local parts = {}

    for i, fdata in ipairs(fileDatas) do
        local nameBytes = {}
        for c in fdata.name:gmatch(".") do
            table.insert(nameBytes, string.byte(c))
        end

        local crc = self:crc32(fdata.content)
        local contentLen = #fdata.content
        local nameLen = #nameBytes

        local header = self:packLocalFileHeader(crc, contentLen, contentLen, nameLen, 0)
        table.insert(parts, header)
        table.insert(parts, fdata.name)
        table.insert(parts, fdata.content)

        local centralEntry = self:packCentralDirEntry(crc, contentLen, contentLen, nameLen, 0, offset)
        table.insert(centralHeaders, centralEntry)
        offset = offset + #header + nameLen + contentLen
    end

    for _, ch in ipairs(centralHeaders) do
        table.insert(parts, ch)
    end

    local centralDirSize = 0
    for _, ch in ipairs(centralHeaders) do
        centralDirSize = centralDirSize + #ch
    end

    local endRecord = self:packEndRecord(#centralHeaders, centralDirSize, offset)
    table.insert(parts, endRecord)

    return table.concat(parts)
end

function ExportPipeline:compressFile(filepath, content)
    return { name = filepath, content = content }
end

function ExportPipeline:packLocalFileHeader(crc, compressedSize, uncompressedSize, nameLen, extraLen)
    local h = ""
    h = h .. string.char(0x50, 0x4B, 0x03, 0x04)
    h = h .. self:packU16(20)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU32(crc)
    h = h .. self:packU32(compressedSize)
    h = h .. self:packU32(uncompressedSize)
    h = h .. self:packU16(nameLen)
    h = h .. self:packU16(extraLen)
    return h
end

function ExportPipeline:packCentralDirEntry(crc, compressedSize, uncompressedSize, nameLen, extraLen, offset)
    local h = ""
    h = h .. string.char(0x50, 0x4B, 0x01, 0x02)
    h = h .. self:packU16(20)
    h = h .. self:packU16(20)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU32(crc)
    h = h .. self:packU32(compressedSize)
    h = h .. self:packU32(uncompressedSize)
    h = h .. self:packU16(nameLen)
    h = h .. self:packU16(extraLen)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU32(0)
    h = h .. self:packU32(offset)
    return h
end

function ExportPipeline:packEndRecord(numEntries, centralDirSize, centralDirOffset)
    local h = ""
    h = h .. string.char(0x50, 0x4B, 0x05, 0x06)
    h = h .. self:packU16(0)
    h = h .. self:packU16(0)
    h = h .. self:packU16(numEntries)
    h = h .. self:packU16(numEntries)
    h = h .. self:packU32(centralDirSize)
    h = h .. self:packU32(centralDirOffset)
    h = h .. self:packU16(0)
    return h
end

function ExportPipeline:packU16(val)
    return string.char(val % 256, math.floor(val / 256) % 256)
end

function ExportPipeline:packU32(val)
    return string.char(
        val % 256,
        math.floor(val / 256) % 256,
        math.floor(val / 65536) % 256,
        math.floor(val / 16777216) % 256
    )
end

function ExportPipeline:crc32(data)
    local crc = 0xFFFFFFFF
    local table = self:crcTable()
    for i = 1, #data do
        local byte = string.byte(data, i)
        crc = (crc >> 8) ~ table[(crc ~ byte) % 256 + 1]
    end
    return crc ~ 0xFFFFFFFF
end

function ExportPipeline:crcTable()
    if self._crcTable then return self._crcTable end
    self._crcTable = {}
    for i = 0, 255 do
        local crc = i
        for _ = 1, 8 do
            if crc % 2 == 1 then
                crc = (crc >> 1) ~ 0xEDB88320
            else
                crc = crc >> 1
            end
        end
        self._crcTable[i + 1] = crc
    end
    return self._crcTable
end

function ExportPipeline:getFilename(path)
    return path:match("([^/\\]+)$") or path
end

function ExportPipeline:readExternalFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

function ExportPipeline:cleanup()
    if self.tempDir then
        self.tempDir = nil
    end
end

function ExportPipeline:getProgress()
    return self.progress, self.status
end

return ExportPipeline

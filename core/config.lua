local Config = {}
Config.__index = Config

local DEFAULT_CONFIG = {
    window = {
        width = 1600,
        height = 900,
        fullscreen = false,
        vsync = true,
    },
    audio = {
        fftSize = 2048,
        hopSize = 512,
        smoothingFactor = 0.85,
        lowBandMax = 300,
        midBandMax = 2000,
    },
    terrain = {
        gridW = 64,
        gridH = 64,
        cellSize = 8,
        lerpSpeed = 3.0,
        noiseScale = 3,
    },
    editor = {
        gridSize = 20,
        nodeWidth = 160,
        portRadius = 6,
        showGrid = true,
        snapToGrid = false,
        autoSave = true,
        autoSaveInterval = 60,
    },
    export = {
        compileBytecode = true,
        embedAudio = true,
        stripDebug = true,
    },
    recent = {},
    maxRecent = 10,
}

function Config:new()
    local o = setmetatable({}, self)
    o.data = {}
    o.filepath = "config.lua"
    for k, v in pairs(DEFAULT_CONFIG) do
        if type(v) == "table" then
            o.data[k] = {}
            for sk, sv in pairs(v) do
                o.data[k][sk] = sv
            end
        else
            o.data[k] = v
        end
    end
    return o
end

function Config:init()
end

function Config:load()
    local content = love.filesystem.read(self.filepath)
    if not content then return false end

    local func, err = loadstring(content)
    if not func then return false end

    local ok, data = pcall(func)
    if not ok or type(data) ~= "table" then return false end

    self:_mergeConfig(self.data, data)
    return true
end

function Config:save()
    local Serializer = require("core.serializer")
    local serialized = Serializer:serialize(self.data)
    if serialized then
        love.filesystem.write(self.filepath, serialized)
    end
end

function Config:_mergeConfig(target, source)
    for k, v in pairs(source) do
        if type(v) == "table" and type(target[k]) == "table" then
            self:_mergeConfig(target[k], v)
        else
            target[k] = v
        end
    end
end

function Config:get(keyPath)
    local keys = {}
    for k in keyPath:gmatch("[^.]+") do
        table.insert(keys, k)
    end

    local current = self.data
    for _, k in ipairs(keys) do
        if type(current) ~= "table" then return nil end
        current = current[k]
    end
    return current
end

function Config:set(keyPath, value)
    local keys = {}
    for k in keyPath:gmatch("[^.]+") do
        table.insert(keys, k)
    end

    local current = self.data
    for i = 1, #keys - 1 do
        local k = keys[i]
        if type(current[k]) ~= "table" then
            current[k] = {}
        end
        current = current[k]
    end
    current[keys[#keys]] = value
end

function Config:addRecent(filepath)
    local recent = self.data.recent or {}

    for i, v in ipairs(recent) do
        if v == filepath then
            table.remove(recent, i)
            break
        end
    end

    table.insert(recent, 1, filepath)

    while #recent > (self.data.maxRecent or 10) do
        table.remove(recent)
    end

    self.data.recent = recent
end

function Config:getRecent()
    return self.data.recent or {}
end

return Config

local Project = {}
Project.__index = Project

function Project:new()
    local o = setmetatable({}, self)
    o.name = "未命名项目"
    o.audioPath = ""
    o.nodeGraph = nil
    o.terrainSettings = {
        gridW = 64,
        gridH = 64,
        cellSize = 8,
        noiseScale = 3,
        heightScale = 2.0,
        seed = math.random(1, 10000)
    }
    o.exportSettings = {
        windowWidth = 1280,
        windowHeight = 720,
        windowTitle = "Audio Terrain Game",
        fullscreen = false,
        vsync = true
    }
    o.metadata = {
        created = os.date("%Y-%m-%d %H:%M:%S"),
        modified = os.date("%Y-%m-%d %H:%M:%S"),
        version = "1.0"
    }
    o.dirty = false
    o.projectDir = ""
    return o
end

function Project:init()
end

function Project:setAudioPath(path)
    self.audioPath = path or ""
    self.dirty = true
    self.metadata.modified = os.date("%Y-%m-%d %H:%M:%S")
end

function Project:setName(name)
    self.name = name or "未命名项目"
    self.dirty = true
end

function Project:setTerrainSettings(settings)
    for k, v in pairs(settings or {}) do
        self.terrainSettings[k] = v
    end
    self.dirty = true
    self.metadata.modified = os.date("%Y-%m-%d %H:%M:%S")
end

function Project:setNodeGraph(graphData)
    self.nodeGraph = graphData
    self.dirty = true
    self.metadata.modified = os.date("%Y-%m-%d %H:%M:%S")
end

function Project:setExportSettings(settings)
    for k, v in pairs(settings or {}) do
        self.exportSettings[k] = v
    end
    self.dirty = true
end

function Project:save(filepath)
    local Serializer = require("core.serializer")
    local data = {
        name = self.name,
        audioPath = self.audioPath,
        terrainSettings = self.terrainSettings,
        exportSettings = self.exportSettings,
        metadata = self.metadata,
        nodeGraph = self.nodeGraph
    }

    local serialized = Serializer:serialize(data)
    if not serialized then
        return false, "序列化失败"
    end

    local path = filepath or (self.name .. ".ateproj")
    local ok = love.filesystem.write(path, serialized)
    if ok then
        self.dirty = false
        self.projectDir = path
    end
    return ok
end

function Project:load(filepath)
    local content = love.filesystem.read(filepath)
    if not content then
        return false, "无法读取项目文件"
    end

    local Serializer = require("core.serializer")
    local data = Serializer:deserialize(content)
    if not data then
        return false, "反序列化失败"
    end

    self.name = data.name or "未命名项目"
    self.audioPath = data.audioPath or ""
    self.terrainSettings = data.terrainSettings or self.terrainSettings
    self.exportSettings = data.exportSettings or self.exportSettings
    self.metadata = data.metadata or self.metadata
    self.nodeGraph = data.nodeGraph
    self.dirty = false
    self.projectDir = filepath

    return true
end

function Project:isDirty()
    return self.dirty
end

function Project:newProject()
    self.name = "未命名项目"
    self.audioPath = ""
    self.nodeGraph = nil
    self.terrainSettings = {
        gridW = 64,
        gridH = 64,
        cellSize = 8,
        noiseScale = 3,
        heightScale = 2.0,
        seed = math.random(1, 10000)
    }
    self.metadata = {
        created = os.date("%Y-%m-%d %H:%M:%S"),
        modified = os.date("%Y-%m-%d %H:%M:%S"),
        version = "1.0"
    }
    self.dirty = false
end

function Project:serialize()
    return {
        name = self.name,
        audioPath = self.audioPath,
        terrainSettings = self.terrainSettings,
        exportSettings = self.exportSettings,
        metadata = self.metadata,
        nodeGraph = self.nodeGraph
    }
end

return Project

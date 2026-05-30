local EditorApp = {}
EditorApp.__index = EditorApp

function EditorApp.new()
    local self = setmetatable({}, EditorApp)
    self.project = require("core.project"):new()
    self.config = require("core.config"):new()
    self.audioEngine = require("modules.audio_engine"):new()
    self.terrainGen = require("modules.terrain_generator"):new()
    self.nodeEditor = require("modules.node_editor"):new()
    self.exportPipeline = require("modules.export_pipeline"):new()

    self.ui = {
        toolbar = require("ui.toolbar"):new(),
        waveform = require("ui.waveform_timeline"):new(),
        nodeGraph = require("ui.node_graph"):new(),
        preview = require("ui.preview_window"):new(),
    }

    self.config:load()

    self.activePanel = "waveform"
    self.isPlaying = false
    self.currentTime = 0
    self.totalDuration = 0
    self.spectrumData = nil
    self.terrainParams = nil
    self.projectLoaded = false
    self.dockLayout = {
        toolbar = { x = 0, y = 0, w = 1600, h = 32 },
        waveform = { x = 0, y = 32, w = 1000, h = 250 },
        nodeGraph = { x = 0, y = 282, w = 1000, h = 618 },
        preview = { x = 1000, y = 32, w = 600, h = 868 },
    }
    self.statusMessage = "就绪 — 请打开或创建项目"
    self.showAbout = false
    return self
end

function EditorApp:init()
    self.project:init()
    self.audioEngine:init()
    self.terrainGen:init()
    self.nodeEditor:init()

    for _, panel in pairs(self.ui) do
        if panel.init then panel:init() end
    end

    self:updateDockLayout(love.graphics.getWidth(), love.graphics.getHeight())
    love.keyboard.setKeyRepeat(true)
end

function EditorApp:updateDockLayout(w, h)
    local d = self.dockLayout
    d.toolbar.w = w
    d.waveform.w = w * 0.625
    d.waveform.h = h * 0.28
    d.nodeGraph.x = 0
    d.nodeGraph.y = d.waveform.y + d.waveform.h
    d.nodeGraph.w = w * 0.625
    d.nodeGraph.h = h - d.nodeGraph.y
    d.preview.x = w * 0.625
    d.preview.y = d.toolbar.h
    d.preview.w = w - d.preview.x
    d.preview.h = h - d.toolbar.h
end

function EditorApp:update(dt)
    if self.isPlaying and self.spectrumData then
        local actualTime = self.audioEngine:getPlaybackTime()
        local duration = self.audioEngine:getDuration()

        if self.ui.waveform.loopEnabled then
            if actualTime > self.ui.waveform.loopEnd then
                local loopLen = self.ui.waveform.loopEnd - self.ui.waveform.loopStart
                local excess = actualTime - self.ui.waveform.loopEnd
                local newTime = self.ui.waveform.loopStart + (excess % loopLen)
                self.audioEngine:seek(newTime)
                actualTime = newTime
            elseif actualTime < self.ui.waveform.loopStart then
                self.audioEngine:seek(self.ui.waveform.loopStart)
                actualTime = self.ui.waveform.loopStart
            end
        elseif actualTime >= duration then
            self:stopPlayback()
        end

        if actualTime < duration then
            self.currentTime = actualTime
            self.ui.waveform:setCursorPos(actualTime)
            self.spectrumData = self.audioEngine:getSpectrumAtTime(actualTime)
            self.terrainParams = self.audioEngine:mapSpectrumToParams(self.spectrumData)

            local onsetStrength, onsetDist = self.audioEngine:getRecentOnset(actualTime, 0.3)
            self.terrainParams.onsetStrength = onsetStrength
            self.terrainParams.onsetDistance = onsetDist

            self.terrainGen:updateFromParams(self.terrainParams, dt)
        end
    end

    self.ui.toolbar:update(dt)
    self.ui.waveform:update(dt)
    self.ui.nodeGraph:update(dt)
    self.ui.preview:update(dt)
end

function EditorApp:draw()
    love.graphics.clear(0.12, 0.12, 0.14, 1)

    self:drawPanel(self.dockLayout.waveform, function()
        self.ui.waveform:draw(self.dockLayout.waveform)
    end)

    self:drawPanel(self.dockLayout.nodeGraph, function()
        self.ui.nodeGraph:draw(self.dockLayout.nodeGraph)
    end)

    self:drawPanel(self.dockLayout.preview, function()
        self.ui.preview:draw(self.dockLayout.preview, self.terrainGen)
    end)

    self:drawPanel(self.dockLayout.toolbar, function()
        self.ui.toolbar:draw(self.dockLayout.toolbar)
    end)

    self:drawStatusBar()
end

function EditorApp:drawPanel(rect, drawFn)
    love.graphics.setColor(0.08, 0.08, 0.1, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h)
    love.graphics.setColor(0.25, 0.25, 0.3, 1)
    love.graphics.rectangle("line", rect.x, rect.y, rect.w, rect.h)
    love.graphics.stencil(function() love.graphics.rectangle("fill", rect.x + 1, rect.y + 1, rect.w - 2, rect.h - 2) end, "replace", 1)
    love.graphics.setStencilTest("greater", 0)
    drawFn()
    love.graphics.setStencilTest()
end

function EditorApp:drawStatusBar()
    local h = 24
    local y = love.graphics.getHeight() - h
    love.graphics.setColor(0.1, 0.1, 0.12, 1)
    love.graphics.rectangle("fill", 0, y, love.graphics.getWidth(), h)
    love.graphics.setColor(0.4, 0.4, 0.45, 1)
    love.graphics.rectangle("line", 0, y, love.graphics.getWidth(), h)
    love.graphics.setColor(0.7, 0.7, 0.75, 1)
    love.graphics.print(self.statusMessage, 8, y + 4)

    local timeStr = string.format("%.2f / %.2f", self.currentTime, self.totalDuration)
    love.graphics.print(timeStr, love.graphics.getWidth() - 120, y + 4)
end

function EditorApp:loadAudioFile(filepath)
    local ok, err = self.audioEngine:loadFile(filepath)
    if not ok then
        self.statusMessage = "加载失败: " .. tostring(err)
        return false
    end
    self.totalDuration = self.audioEngine:getDuration()
    self.ui.waveform:setAudioData(self.audioEngine:getWaveformData())
    self.ui.waveform:setOnsets(self.audioEngine.onsets)
    self.spectrumData = self.audioEngine:getSpectrumAtTime(0)
    self.terrainParams = self.audioEngine:mapSpectrumToParams(self.spectrumData)

    self.ui.waveform:enableLoop(0, math.min(8, self.totalDuration))

    self.statusMessage = "已加载: " .. filepath
    self.project:setAudioPath(filepath)
    return true
end

function EditorApp:startPlayback()
    if not self.audioEngine:isLoaded() then
        self.statusMessage = "请先加载音频文件"
        return
    end
    self.isPlaying = true
    self.audioEngine:play()
    self.statusMessage = "播放中..."
end

function EditorApp:pausePlayback()
    self.isPlaying = false
    self.audioEngine:pause()
    self.statusMessage = "已暂停"
end

function EditorApp:stopPlayback()
    self.isPlaying = false
    self.currentTime = 0
    self.audioEngine:stop()
    self.statusMessage = "已停止"
end

function EditorApp:seekTo(time)
    self.currentTime = math.max(0, math.min(time, self.totalDuration))
    self.audioEngine:seek(self.currentTime)
end

function EditorApp:exportProject(outputPath)
    self.statusMessage = "正在导出..."
    local ok, err = self.exportPipeline:export(self.project, outputPath)
    if ok then
        self.statusMessage = "导出成功: " .. outputPath
    else
        self.statusMessage = "导出失败: " .. tostring(err)
    end
    return ok
end

function EditorApp:keypressed(key, scancode, isrepeat)
    if key == "space" and not isrepeat then
        if self.isPlaying then
            self:pausePlayback()
        else
            self:startPlayback()
        end
    elseif key == "escape" then
        self:stopPlayback()
    elseif key == "l" and not isrepeat then
        local looped = self.ui.waveform:toggleLoop()
        if looped then
            self.statusMessage = "循环播放: " .. string.format("%.1f-%.1fs", self.ui.waveform.loopStart, self.ui.waveform.loopEnd)
        else
            self.statusMessage = "循环播放已关闭"
        end
    elseif key == "g" and (love.keyboard.isDown("lctrl") or love.keyboard.isDown("rctrl")) then
        local group = self.ui.nodeGraph.editor:groupSelectedNodes()
        if group then
            self.statusMessage = "已分组: " .. #self.ui.nodeGraph.editor:getSelectedNodes() .. " 个节点 → 复合节点"
        else
            self.statusMessage = "请至少选中 2 个以上节点进行分组"
        end
    elseif key == "u" and (love.keyboard.isDown("lctrl") or love.keyboard.isDown("rctrl")) then
        local sel = self.ui.nodeGraph.editor.selectedNode
        if sel then
            self.ui.nodeGraph.editor:ungroupNode(sel)
            self.statusMessage = "已解组"
        end
    end
end

function EditorApp:handleToolbarAction(action)
    if not action then return end
    if action == "play" then
        self:startPlayback()
    elseif action == "pause" then
        self:pausePlayback()
    elseif action == "stop" then
        self:stopPlayback()
    elseif action == "open_audio" then
        self:openAudioDialog()
    elseif action == "export" then
        self:exportProject("exported_game.love")
    elseif action == "new_project" then
        self.project:newProject()
        self:stopPlayback()
        self.statusMessage = "新项目已创建"
    elseif action == "save_project" then
        self.project:save()
        self.statusMessage = "项目已保存"
    elseif action == "open_project" then
        self.statusMessage = "请拖放 .ateproj 文件"
    elseif action == "save_as" then
        self.project:save("copy.ateproj")
        self.statusMessage = "项目已另存为"
    elseif action == "add_audio_input" then
        self.ui.nodeGraph.editor:addNode("audio_input", 50, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_fft" then
        self.ui.nodeGraph.editor:addNode("fft_analyze", 300, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_band_split" then
        self.ui.nodeGraph.editor:addNode("band_split", 300, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_noise" then
        self.ui.nodeGraph.editor:addNode("noise_gen", 300, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_math" then
        self.ui.nodeGraph.editor:addNode("math_op", 450, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_smooth" then
        self.ui.nodeGraph.editor:addNode("smooth", 450, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_map_range" then
        self.ui.nodeGraph.editor:addNode("map_range", 450, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "add_terrain_output" then
        self.ui.nodeGraph.editor:addNode("terrain_output", 600, 100 + self.ui.nodeGraph.editor.nextNodeId * 30)
    elseif action == "reset_view" then
        self.ui.nodeGraph.editor.pan = { x = 0, y = 0 }
        self.ui.nodeGraph.editor.zoom = 1
    end
end

function EditorApp:openAudioDialog()
    self.statusMessage = "请拖放音频文件(.mp3/.wav/.ogg/.flac)到窗口"
end

function EditorApp:mousepressed(x, y, button, istouch, presses)
    local action = self.ui.toolbar:mousepressed(x, y, button)
    if action then
        self:handleToolbarAction(action)
        return
    end

    local wfRect = self.dockLayout.waveform
    if x >= wfRect.x and x <= wfRect.x + wfRect.w and
       y >= wfRect.y and y <= wfRect.y + wfRect.h then
        local wfAction = self.ui.waveform:mousepressed(x, y, button, wfRect)
        if wfAction == "seek" then
            self:seekTo(self.ui.waveform.cursorPos)
        end
        return
    end

    self.ui.nodeGraph:mousepressed(x, y, button)
    self.ui.preview:mousepressed(x, y, button)
end

function EditorApp:mousereleased(x, y, button, istouch, presses)
    for _, panel in pairs(self.ui) do
        if panel.mousereleased then panel:mousereleased(x, y, button) end
    end
end

function EditorApp:mousemoved(x, y, dx, dy, istouch)
    local wfRect = self.dockLayout.waveform
    local wfAction = self.ui.waveform:mousemoved(x, y, dx, dy, wfRect)
    if wfAction == "seeking" or wfAction == "seek" then
        self:seekTo(self.ui.waveform.cursorPos)
    end

    for name, panel in pairs(self.ui) do
        if name ~= "waveform" and panel.mousemoved then
            panel:mousemoved(x, y, dx, dy)
        end
    end
end

function EditorApp:wheelmoved(x, y)
    for _, panel in pairs(self.ui) do
        if panel.wheelmoved then panel.wheelmoved(x, y) end
    end
end

function EditorApp:filedropped(file)
    local path = file:getFilename()
    if path:match("%.mp3$") or path:match("%.wav$") or path:match("%.ogg$") or path:match("%.flac$") then
        self:loadAudioFile(path)
    end
end

function EditorApp:resize(w, h)
    self:updateDockLayout(w, h)
end

local app

function love.load(args)
    app = EditorApp.new()
    app:init()
end

function love.update(dt)
    app:update(dt)
end

function love.draw()
    app:draw()
end

function love.keypressed(key, scancode, isrepeat)
    app:keypressed(key, scancode, isrepeat)
end

function love.mousepressed(x, y, button, istouch, presses)
    app:mousepressed(x, y, button, istouch, presses)
end

function love.mousereleased(x, y, button, istouch, presses)
    app:mousereleased(x, y, button, istouch, presses)
end

function love.mousemoved(x, y, dx, dy, istouch)
    app:mousemoved(x, y, dx, dy, istouch)
end

function love.wheelmoved(x, y)
    app:wheelmoved(x, y)
end

function love.filedropped(file)
    app:filedropped(file)
end

function love.resize(w, h)
    app:resize(w, h)
end

function love.quit()
    app.config:save()
end

return EditorApp

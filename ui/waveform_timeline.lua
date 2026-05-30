local WaveformTimeline = {}
WaveformTimeline.__index = WaveformTimeline

function WaveformTimeline:new()
    local o = setmetatable({}, self)
    o.audioData = nil
    o.scrollX = 0
    o.zoomLevel = 1.0
    o.cursorPos = 0
    o.duration = 0
    o.draggingCursor = false
    o.selectionStart = nil
    o.selectionEnd = nil
    o.spectrumBins = nil
    o.showSpectrum = true
    o.showWaveform = true
    o.font = nil

    o.loopEnabled = false
    o.loopStart = 0
    o.loopEnd = 0
    o.draggingLoopStart = false
    o.draggingLoopEnd = false
    o.draggingLoopBody = false
    o.loopDragOffset = 0

    o.handleWidth = 8
    return o
end

function WaveformTimeline:init()
    self.font = love.graphics.newFont(10)
end

function WaveformTimeline:setAudioData(data)
    self.audioData = data
    if data then
        self.duration = data.duration or 0
    end
end

function WaveformTimeline:setSpectrumData(spectrumData)
    self.spectrumBins = spectrumData and spectrumData.full or nil
end

function WaveformTimeline:setCursorPos(time)
    self.cursorPos = time
end

function WaveformTimeline:update(dt)
end

function WaveformTimeline:draw(rect)
    love.graphics.setColor(0.06, 0.06, 0.08, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h)

    self:drawRuler(rect)
    self:drawLoopRegion(rect)
    self:drawOnsetMarkers(rect)
    self:drawWaveform(rect)
    if self.showSpectrum then
        self:drawSpectrumOverlay(rect)
    end
    self:drawCursor(rect)
    self:drawLoopHandles(rect)
    self:drawFrequencyLabels(rect)
    self:drawPanelLabel(rect)
end

function WaveformTimeline:setOnsets(onsets)
    self.onsets = onsets
end

function WaveformTimeline:enableLoop(startTime, endTime)
    self.loopEnabled = true
    self.loopStart = startTime or 0
    self.loopEnd = endTime or (self.duration > 0 and math.min(self.duration, 8) or 8)
    if self.loopStart >= self.loopEnd then
        self.loopEnd = math.min(self.loopStart + 4, self.duration)
    end
end

function WaveformTimeline:disableLoop()
    self.loopEnabled = false
end

function WaveformTimeline:toggleLoop()
    if self.loopEnabled then
        self:disableLoop()
    else
        self:enableLoop()
    end
    return self.loopEnabled
end

function WaveformTimeline:isInLoop(time)
    if not self.loopEnabled then return false end
    return time >= self.loopStart and time <= self.loopEnd
end

function WaveformTimeline:wrapToLoop(time)
    if not self.loopEnabled then return time end
    if self.loopEnd <= self.loopStart then return time end
    local loopLen = self.loopEnd - self.loopStart
    if time < self.loopStart then return self.loopStart end
    if time > self.loopEnd then
        return self.loopStart + ((time - self.loopStart) % loopLen)
    end
    return time
end

function WaveformTimeline:timeToPixel(time, rect)
    if self.duration <= 0 then return rect.x end
    return rect.x + (time / self.duration) * rect.w * self.zoomLevel - self.scrollX
end

function WaveformTimeline:pixelToTime(pixelX, rect)
    if self.duration <= 0 then return 0 end
    local t = ((pixelX - rect.x + self.scrollX) / (rect.w * self.zoomLevel)) * self.duration
    return math.max(0, math.min(self.duration, t))
end

function WaveformTimeline:drawLoopRegion(rect)
    if not self.loopEnabled then return end
    if self.loopStart >= self.loopEnd then return end

    local x1 = self:timeToPixel(self.loopStart, rect)
    local x2 = self:timeToPixel(self.loopEnd, rect)
    local regionW = x2 - x1

    if regionW > 0 then
        love.graphics.setColor(0.2, 0.5, 0.85, 0.15)
        love.graphics.rectangle("fill", x1, rect.y + 18, regionW, rect.h - 18)

        love.graphics.setColor(0.3, 0.6, 0.95, 0.5)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", x1, rect.y + 18, regionW, rect.h - 18)
        love.graphics.setLineWidth(1)
    end
end

function WaveformTimeline:drawLoopHandles(rect)
    if not self.loopEnabled then return end

    local x1 = self:timeToPixel(self.loopStart, rect)
    local x2 = self:timeToPixel(self.loopEnd, rect)
    local hw = self.handleWidth

    love.graphics.setColor(0.3, 0.65, 1.0, 0.9)
    love.graphics.rectangle("fill", x1 - hw / 2, rect.y + 18, hw, rect.h - 18)
    love.graphics.rectangle("fill", x2 - hw / 2, rect.y + 18, hw, rect.h - 18)

    love.graphics.setColor(1, 1, 1, 0.8)
    love.graphics.rectangle("fill", x1 - hw / 2 + 2, rect.y + rect.h / 2 - 6, hw - 4, 12)
    love.graphics.rectangle("fill", x2 - hw / 2 + 2, rect.y + rect.h / 2 - 6, hw - 4, 12)
end

function WaveformTimeline:hitTestLoopHandle(x, y, rect)
    if not self.loopEnabled then return nil end
    if y < rect.y + 18 or y > rect.y + rect.h then return nil end

    local x1 = self:timeToPixel(self.loopStart, rect)
    local x2 = self:timeToPixel(self.loopEnd, rect)
    local hw = self.handleWidth

    if math.abs(x - x1) < hw + 2 then
        return "start"
    elseif math.abs(x - x2) < hw + 2 then
        return "end"
    elseif x > x1 and x < x2 then
        return "body"
    end

    return nil
end

function WaveformTimeline:drawOnsetMarkers(rect)
    if not self.onsets or not self.onsets.times or #self.onsets.times == 0 then return end
    if self.duration <= 0 then return end

    for i, t in ipairs(self.onsets.times) do
        local x = rect.x + (t / self.duration) * rect.w * self.zoomLevel - self.scrollX
        if x >= rect.x and x <= rect.x + rect.w then
            local strength = self.onsets.strengths and self.onsets.strengths[i] or 0.5
            local h = 15 + strength * 25

            love.graphics.setColor(1.0, 0.4, 0.15, 0.35 + strength * 0.35)
            love.graphics.rectangle("fill", x - 1, rect.y + 18, 2, h)

            love.graphics.setColor(1.0, 0.6, 0.2, 0.6 + strength * 0.4)
            love.graphics.circle("fill", x, rect.y + 18, 3 + strength * 3)
        end
    end
end

function WaveformTimeline:drawRuler(rect)
    local rulerH = 18
    love.graphics.setColor(0.1, 0.1, 0.13, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rulerH)

    if self.duration <= 0 then return end

    love.graphics.setColor(0.4, 0.4, 0.45, 1)
    love.graphics.setLineWidth(1)

    local pixelsPerSecond = (rect.w / self.duration) * self.zoomLevel
    local tickInterval = 1
    if pixelsPerSecond < 20 then tickInterval = 10
    elseif pixelsPerSecond < 50 then tickInterval = 5
    elseif pixelsPerSecond < 100 then tickInterval = 2
    end

    for t = 0, self.duration, tickInterval do
        local x = rect.x + (t / self.duration) * rect.w * self.zoomLevel - self.scrollX
        if x >= rect.x and x <= rect.x + rect.w then
            love.graphics.line(x, rect.y, x, rect.y + rulerH)
            love.graphics.setColor(0.6, 0.6, 0.65, 1)
            love.graphics.setFont(self.font)
            local label = string.format("%d:%02d", math.floor(t / 60), t % 60)
            love.graphics.print(label, x + 2, rect.y + 3)
            love.graphics.setColor(0.4, 0.4, 0.45, 1)
        end
    end
end

function WaveformTimeline:drawWaveform(rect)
    if not self.audioData or not self.audioData.peaks then
        love.graphics.setColor(0.3, 0.3, 0.35, 0.5)
        love.graphics.setFont(love.graphics.newFont(12))
        love.graphics.printf("拖放音频文件到此处", rect.x, rect.y + rect.h / 2 - 8, rect.w, "center")
        return
    end

    local peaks = self.audioData.peaks
    local rms = self.audioData.rms or {}
    local numPoints = #peaks
    if numPoints == 0 then return end

    local drawY = rect.y + 20
    local drawH = rect.h - 30
    local centerY = drawY + drawH / 2
    local amplitude = drawH / 2 * 0.85

    for i = 1, numPoints do
        local x = rect.x + ((i - 1) / numPoints) * rect.w * self.zoomLevel - self.scrollX
        if x >= rect.x - 1 and x <= rect.x + rect.w + 1 then
            local peak = peaks[i] or 0
            local rmsVal = rms[i] or 0

            love.graphics.setColor(0.2, 0.5, 0.8, 0.3)
            local peakH = peak * amplitude
            love.graphics.line(x, centerY - peakH, x, centerY + peakH)

            love.graphics.setColor(0.3, 0.7, 1.0, 0.7)
            local rmsH = rmsVal * amplitude
            love.graphics.line(x, centerY - rmsH, x, centerY + rmsH)
        end
    end

    love.graphics.setColor(0.3, 0.3, 0.4, 0.5)
    love.graphics.line(rect.x, centerY, rect.x + rect.w, centerY)
end

function WaveformTimeline:drawSpectrumOverlay(rect)
    if not self.spectrumBins then return end

    local drawY = rect.y + rect.h - 60
    local drawH = 50
    local numBins = #self.spectrumBins
    if numBins == 0 then return end

    local binWidth = rect.w / numBins
    for i, val in ipairs(self.spectrumBins) do
        local h = val * drawH * 10
        h = math.min(h, drawH)
        local t = i / numBins
        love.graphics.setColor(0.2 + t * 0.6, 0.8 - t * 0.4, 0.3, 0.4)
        love.graphics.rectangle("fill", rect.x + (i - 1) * binWidth, drawY + drawH - h, binWidth - 1, h)
    end
end

function WaveformTimeline:drawCursor(rect)
    if self.duration <= 0 then return end
    local x = rect.x + (self.cursorPos / self.duration) * rect.w

    love.graphics.setColor(1, 0.3, 0.3, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.line(x, rect.y, x, rect.y + rect.h)
    love.graphics.setLineWidth(1)

    love.graphics.setColor(1, 0.3, 0.3, 1)
    love.graphics.polygon("fill", x - 5, rect.y, x + 5, rect.y, x, rect.y + 8)
end

function WaveformTimeline:drawFrequencyLabels(rect)
    local labelY = rect.y + rect.h - 8
    love.graphics.setFont(self.font)
    love.graphics.setColor(0.4, 0.4, 0.45, 0.8)
    love.graphics.print("低频 (地形)", rect.x + 4, labelY)
    love.graphics.print("中频 (植被)", rect.x + rect.w * 0.35, labelY)
    love.graphics.print("高频 (敌人)", rect.x + rect.w * 0.7, labelY)
end

function WaveformTimeline:drawPanelLabel(rect)
    love.graphics.setColor(0.5, 0.5, 0.55, 0.6)
    love.graphics.setFont(self.font)
    love.graphics.print("WAVEFORM TIMELINE", rect.x + 4, rect.y + 3)

    if self.loopEnabled then
        love.graphics.setColor(0.3, 0.65, 1.0, 0.9)
        local loopText = string.format("LOOP: %.1f-%.1fs [L]", self.loopStart, self.loopEnd)
        love.graphics.print(loopText, rect.x + 150, rect.y + 3)
    end
end

function WaveformTimeline:mousepressed(x, y, button, rect)
    if button == 1 then
        local handleHit = rect and self:hitTestLoopHandle(x, y, rect)
        if handleHit then
            if handleHit == "start" then
                self.draggingLoopStart = true
            elseif handleHit == "end" then
                self.draggingLoopEnd = true
            elseif handleHit == "body" then
                self.draggingLoopBody = true
                self.loopDragOffset = x - self:timeToPixel(self.loopStart, rect)
                self.loopDragRange = self.loopEnd - self.loopStart
            end
            return "loop_drag"
        end

        if not rect or (x >= rect.x and x <= rect.x + rect.w and y >= rect.y and y <= rect.y + rect.h) then
            self.draggingCursor = true
            self:updateCursorFromMouse(x, rect)
            return "seek"
        end
    end
    return nil
end

function WaveformTimeline:mousereleased(x, y, button)
    self.draggingCursor = false
    self.draggingLoopStart = false
    self.draggingLoopEnd = false
    self.draggingLoopBody = false
end

function WaveformTimeline:mousemoved(x, y, dx, dy, rect)
    if self.draggingLoopStart and rect then
        local newStart = self:pixelToTime(x, rect)
        if newStart < self.loopEnd - 0.1 then
            self.loopStart = math.max(0, newStart)
        end
        return "loop_adjust"
    elseif self.draggingLoopEnd and rect then
        local newEnd = self:pixelToTime(x, rect)
        if newEnd > self.loopStart + 0.1 then
            self.loopEnd = math.min(self.duration, newEnd)
        end
        return "loop_adjust"
    elseif self.draggingLoopBody and rect then
        local newStart = self:pixelToTime(x - self.loopDragOffset, rect)
        newStart = math.max(0, math.min(newStart, self.duration - self.loopDragRange))
        self.loopStart = newStart
        self.loopEnd = newStart + self.loopDragRange
        return "loop_move"
    elseif self.draggingCursor then
        self:updateCursorFromMouse(x, rect)
        return "seeking"
    end
    return nil
end

function WaveformTimeline:updateCursorFromMouse(mx, rect)
    if self.duration <= 0 then return end
    if not rect then
        local t = (mx / love.graphics.getWidth()) * self.duration * (1 / self.zoomLevel) + (self.scrollX / love.graphics.getWidth()) * self.duration
        self.cursorPos = math.max(0, math.min(t, self.duration))
    else
        self.cursorPos = self:pixelToTime(mx, rect)
    end
end

function WaveformTimeline:wheelmoved(x, y)
    if y > 0 then
        self.zoomLevel = math.min(20, self.zoomLevel * 1.2)
    elseif y < 0 then
        self.zoomLevel = math.max(0.1, self.zoomLevel / 1.2)
    end
end

return WaveformTimeline

local PreviewWindow = {}
PreviewWindow.__index = PreviewWindow

function PreviewWindow:new()
    local o = setmetatable({}, self)
    o.cameraX = 0
    o.cameraY = 0
    o.cameraZoom = 1.0
    o.isDragging = false
    o.showStats = true
    o.showOverlay = true
    o.renderMode = "terrain"
    o.font = nil
    o.smallFont = nil
    o.time = 0
    return o
end

function PreviewWindow:init()
    self.font = love.graphics.newFont(11)
    self.smallFont = love.graphics.newFont(9)
end

function PreviewWindow:update(dt)
    self.time = self.time + dt
end

function PreviewWindow:draw(rect, terrainGen)
    love.graphics.setColor(0.04, 0.04, 0.06, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h)

    if terrainGen then
        terrainGen:draw(rect)
    else
        love.graphics.setColor(0.3, 0.3, 0.35, 0.5)
        love.graphics.setFont(self.font)
        love.graphics.printf("REAL-TIME PREVIEW", rect.x, rect.y + rect.h / 2 - 8, rect.w, "center")
    end

    self:drawVignette(rect)

    if self.showOverlay then
        self:drawOverlay(rect, terrainGen)
    end

    self:drawPanelLabel(rect)
end

function PreviewWindow:drawVignette(rect)
    local cx = rect.x + rect.w / 2
    local cy = rect.y + rect.h / 2
    local maxR = math.sqrt(rect.w * rect.w + rect.h * rect.h) / 2

    for i = 0, 4 do
        local t = i / 4
        local r = maxR * (0.7 + t * 0.3)
        local alpha = t * 0.12
        love.graphics.setColor(0, 0, 0, alpha)
        love.graphics.circle("fill", cx, cy, r)
    end
end

function PreviewWindow:drawOverlay(rect, terrainGen)
    local ox = rect.x + 8
    local oy = rect.y + 24
    local lineH = 14

    love.graphics.setColor(0, 0, 0, 0.4)
    love.graphics.rectangle("fill", ox - 4, oy - 2, 200, lineH * 7 + 4, 3)

    love.graphics.setFont(self.smallFont)
    love.graphics.setColor(0.6, 0.8, 1.0, 0.9)

    if terrainGen then
        local p = terrainGen.params
        local stats = terrainGen:getStats()

        love.graphics.print(string.format("地形高度: %.3f", p.terrainHeight), ox, oy)
        love.graphics.print(string.format("植被密度: %.3f", p.vegetationDensity), ox, oy + lineH)
        love.graphics.print(string.format("敌人频率: %.3f", p.enemyFrequency), ox, oy + lineH * 2)
        love.graphics.print(string.format("频谱质心: %.1f Hz", p.spectralCentroid), ox, oy + lineH * 3)
        love.graphics.print(string.format("RMS 能量: %.4f", p.rms), ox, oy + lineH * 4)
        love.graphics.print(string.format("植被数: %d  敌人数: %d", stats.vegetationCount, stats.enemyCount), ox, oy + lineH * 5)
        love.graphics.print(string.format("粒子数: %d", stats.particleCount), ox, oy + lineH * 6)
    else
        love.graphics.print("等待数据...", ox, oy)
    end

    self:drawMiniBars(rect, terrainGen)
end

function PreviewWindow:drawMiniBars(rect, terrainGen)
    if not terrainGen then return end

    local barX = rect.x + 8
    local barY = rect.y + rect.h - 80
    local barW = 180
    local barH = 12
    local spacing = 18

    local params = {
        { label = "低频(地形)", value = terrainGen.params.terrainHeight, color = { 0.3, 0.5, 0.9 } },
        { label = "中频(植被)", value = terrainGen.params.vegetationDensity, color = { 0.3, 0.8, 0.4 } },
        { label = "高频(敌人)", value = terrainGen.params.enemyFrequency, color = { 0.9, 0.3, 0.3 } },
    }

    for i, p in ipairs(params) do
        local y = barY + (i - 1) * spacing

        love.graphics.setColor(0.1, 0.1, 0.12, 0.8)
        love.graphics.rectangle("fill", barX, y, barW, barH, 2)

        local fillW = math.min(1, p.value) * barW
        love.graphics.setColor(p.color[1], p.color[2], p.color[3], 0.8)
        love.graphics.rectangle("fill", barX, y, fillW, barH, 2)

        love.graphics.setColor(0.7, 0.7, 0.75, 0.9)
        love.graphics.setFont(self.smallFont)
        love.graphics.print(p.label, barX, y - 10)
    end
end

function PreviewWindow:drawPanelLabel(rect)
    love.graphics.setColor(0.5, 0.5, 0.55, 0.6)
    love.graphics.setFont(self.smallFont)
    love.graphics.print("REAL-TIME PREVIEW", rect.x + 4, rect.y + 3)
end

function PreviewWindow:mousepressed(x, y, button)
    if button == 1 then
        self.isDragging = true
    elseif button == 3 then
        self.cameraX = 0
        self.cameraY = 0
        self.cameraZoom = 1.0
    end
end

function PreviewWindow:mousereleased(x, y, button)
    self.isDragging = false
end

function PreviewWindow:mousemoved(x, y, dx, dy)
    if self.isDragging then
        self.cameraX = self.cameraX + dx
        self.cameraY = self.cameraY + dy
    end
end

function PreviewWindow:wheelmoved(x, y)
    if y > 0 then
        self.cameraZoom = math.min(5, self.cameraZoom * 1.1)
    elseif y < 0 then
        self.cameraZoom = math.max(0.2, self.cameraZoom / 1.1)
    end
end

return PreviewWindow

local TerrainGenerator = {}
TerrainGenerator.__index = TerrainGenerator

local GRID_W = 64
local GRID_H = 64
local CELL_SIZE = 8

function TerrainGenerator:new()
    local o = setmetatable({}, self)
    o.gridW = GRID_W
    o.gridH = GRID_H
    o.cellSize = CELL_SIZE
    o.heightMap = {}
    o.vegetationMap = {}
    o.enemyMap = {}
    o.colorMap = {}
    o.entities = { vegetation = {}, enemies = {}, particles = {} }
    o.params = {
        terrainHeight = 0,
        vegetationDensity = 0,
        enemyFrequency = 0,
        bassEnergy = 0,
        midEnergy = 0,
        highEnergy = 0,
        spectralCentroid = 0,
        rms = 0,
        colorShift = 0,
        timeWarp = 0
    }
    o.prevParams = {}
    o.lerpSpeed = 3.0
    o.noiseOffset = { x = 0, y = 0 }
    o.time = 0
    o.camera = { x = 0, y = 0, zoom = 1 }
    o.canvas = nil
    o.terrainMesh = nil
    o.seed = math.random(1, 10000)
    o:initializeMaps()
    return o
end

function TerrainGenerator:init()
    self.canvas = love.graphics.newCanvas(self.gridW * self.cellSize, self.gridH * self.cellSize)
    self:generateTerrain()
end

function TerrainGenerator:initializeMaps()
    for y = 1, self.gridH do
        self.heightMap[y] = {}
        self.vegetationMap[y] = {}
        self.enemyMap[y] = {}
        self.colorMap[y] = {}
        for x = 1, self.gridW do
            self.heightMap[y][x] = 0
            self.vegetationMap[y][x] = 0
            self.enemyMap[y][x] = 0
            self.colorMap[y][x] = { 0.2, 0.3, 0.15, 1 }
        end
    end
end

function TerrainGenerator:updateFromParams(params, dt)
    self.time = self.time + dt

    local onsetStrength = params.onsetStrength or 0
    local onsetDistance = params.onsetDistance or 1
    local onsetPulse = 0
    if onsetStrength > 0.5 then
        onsetPulse = (onsetStrength - 0.5) * 2
    end

    if onsetPulse > 0.3 then
        self.lastOnsetStrength = onsetPulse
        self.lastOnsetTime = self.time
        local cx = math.random(self.gridW / 4, self.gridW * 3 / 4)
        local cy = math.random(self.gridH / 4, self.gridH * 3 / 4)
        self:triggerOnsetImpact(cx, cy, onsetPulse)
    end

    for k, v in pairs(params) do
        local prev = self.prevParams[k] or v
        self.params[k] = prev + (v - prev) * math.min(1, self.lerpSpeed * dt)
        self.prevParams[k] = self.params[k]
    end

    self.params.onsetPulse = onsetPulse
    self.params.onsetStrength = onsetStrength

    self:generateTerrain()
    self:updateVegetation(dt)
    self:updateEnemies(dt)
    self:updateParticles(dt)
    self.noiseOffset.x = self.noiseOffset.x + dt * 0.5 * (1 + self.params.timeWarp)
    self.noiseOffset.y = self.noiseOffset.y + dt * 0.3
end

function TerrainGenerator:triggerOnsetImpact(cx, cy, strength)
    local impactRadius = math.floor(5 + strength * 20)
    local impactHeight = strength * 1.5

    for y = math.max(1, cy - impactRadius), math.min(self.gridH, cy + impactRadius) do
        for x = math.max(1, cx - impactRadius), math.min(self.gridW, cx + impactRadius) do
            local dx = x - cx
            local dy = y - cy
            local dist = math.sqrt(dx * dx + dy * dy)
            local falloff = 1 - (dist / impactRadius)
            if falloff > 0 then
                local bump = math.sin(falloff * math.pi) * impactHeight * falloff
                if not self.impactBumps then self.impactBumps = {} end
                local key = x .. "_" .. y
                self.impactBumps[key] = (self.impactBumps[key] or 0) + bump * 0.3
            end
        end
    end

    if strength > 0.7 then
        self:createCrack(cx, cy, strength)
    end
end

function TerrainGenerator:createCrack(cx, cy, strength)
    if not self.cracks then self.cracks = {} end

    local numCracks = math.floor(2 + strength * 4)
    for i = 1, numCracks do
        local angle = (i / numCracks) * math.pi * 2 + math.random() * 0.5
        local crackLen = 5 + math.floor(strength * 15)
        local crack = { points = {} }
        local px, py = cx, cy
        table.insert(crack.points, { x = px, y = py })

        for j = 1, crackLen do
            angle = angle + (math.random() - 0.5) * 0.6
            px = px + math.cos(angle) * 1.5
            py = py + math.sin(angle) * 1.5
            table.insert(crack.points, { x = px, y = py })
        end
        crack.strength = strength
        crack.time = self.time
        table.insert(self.cracks, crack)
    end

    while #self.cracks > 20 do
        table.remove(self.cracks, 1)
    end
end

function TerrainGenerator:generateTerrain()
    local heightScale = 0.3 + self.params.terrainHeight * 2.0
    local vegDensity = self.params.vegetationDensity
    local enemyFreq = self.params.enemyFrequency
    local colorShift = self.params.colorShift

    for y = 1, self.gridH do
        for x = 1, self.gridW do
            local nx = (x / self.gridW + self.noiseOffset.x) * 3
            local ny = (y / self.gridH + self.noiseOffset.y) * 3

            local h = love.math.noise(nx, ny) * heightScale
            h = h + love.math.noise(nx * 2, ny * 2, self.seed) * heightScale * 0.5
            h = h + love.math.noise(nx * 4, ny * 4, self.seed + 100) * heightScale * 0.25

            if self.impactBumps then
                local key = x .. "_" .. y
                if self.impactBumps[key] then
                    h = h + self.impactBumps[key]
                end
            end

            if self.cracks then
                local crackDepth = self:sampleCrackDepth(x, y)
                h = h - crackDepth * 0.5
            end

            self.heightMap[y][x] = h

            local vegNoise = love.math.noise(nx * 1.5 + 50, ny * 1.5 + 50, self.seed + 200)
            self.vegetationMap[y][x] = vegNoise * vegDensity

            local enemyNoise = love.math.noise(nx * 3 + 100, ny * 3 + 100, self.seed + 300)
            self.enemyMap[y][x] = enemyNoise * enemyFreq

            local r = 0.2 + h * 0.3 + colorShift * 0.3
            local g = 0.25 + h * 0.4 + vegDensity * 0.2
            local b = 0.1 + colorShift * 0.5
            local a = 0.8 + h * 0.2
            self.colorMap[y][x] = { r, g, b, a }
        end
    end
end

function TerrainGenerator:sampleCrackDepth(x, y)
    if not self.cracks or #self.cracks == 0 then return 0 end

    local totalDepth = 0
    for _, crack in ipairs(self.cracks) do
        local age = self.time - crack.time
        local fade = math.max(0, 1 - age / 5)

        for i = 1, #crack.points - 1 do
            local p1 = crack.points[i]
            local p2 = crack.points[i + 1]

            local dist = self:pointToSegmentDist(x, y, p1.x, p1.y, p2.x, p2.y)
            if dist < 3 then
                local crackWidth = 3 - dist
                local depth = (crack.strength * 0.8) * (1 - dist / 3) * fade
                totalDepth = totalDepth + depth
            end
        end
    end
    return math.min(1, totalDepth)
end

function TerrainGenerator:pointToSegmentDist(px, py, x1, y1, x2, y2)
    local dx = x2 - x1
    local dy = y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then
        return math.sqrt((px - x1)^2 + (py - y1)^2)
    end

    local t = math.max(0, math.min(1, ((px - x1) * dx + (py - y1) * dy) / (len * len)))
    local projX = x1 + t * dx
    local projY = y1 + t * dy
    return math.sqrt((px - projX)^2 + (py - projY)^2)
end

function TerrainGenerator:updateVegetation(dt)
    self.entities.vegetation = {}
    local maxVeg = math.floor(self.params.vegetationDensity * 200)

    for i = 1, maxVeg do
        local gx = love.math.random(1, self.gridW)
        local gy = love.math.random(1, self.gridH)
        local vegVal = self.vegetationMap[gy] and self.vegetationMap[gy][gx] or 0
        if vegVal > 0.3 then
            local h = self.heightMap[gy][gx]
            table.insert(self.entities.vegetation, {
                x = gx * self.cellSize + love.math.random(-2, 2),
                y = gy * self.cellSize + love.math.random(-2, 2),
                height = 3 + vegVal * 12,
                width = 2 + vegVal * 4,
                color = { 0.1 + h * 0.2, 0.4 + vegVal * 0.4, 0.1, 0.9 },
                sway = love.math.random() * math.pi * 2
            })
        end
    end
end

function TerrainGenerator:updateEnemies(dt)
    self.entities.enemies = {}
    local maxEnemies = math.floor(self.params.enemyFrequency * 50)

    for i = 1, maxEnemies do
        local gx = love.math.random(1, self.gridW)
        local gy = love.math.random(1, self.gridH)
        local enemyVal = self.enemyMap[gy] and self.enemyMap[gy][gx] or 0
        if enemyVal > 0.4 then
            local h = self.heightMap[gy][gx]
            table.insert(self.entities.enemies, {
                x = gx * self.cellSize,
                y = gy * self.cellSize,
                size = 4 + enemyVal * 6,
                height = h,
                color = { 0.8 + enemyVal * 0.2, 0.1, 0.2, 0.9 },
                phase = love.math.random() * math.pi * 2,
                speed = 0.5 + enemyVal * 2
            })
        end
    end
end

function TerrainGenerator:updateParticles(dt)
    local maxParticles = math.floor(self.params.rms * 100)
    while #self.entities.particles < maxParticles do
        table.insert(self.entities.particles, {
            x = love.math.random(0, self.gridW * self.cellSize),
            y = love.math.random(0, self.gridH * self.cellSize),
            vx = love.math.random(-20, 20),
            vy = love.math.random(-20, 20),
            life = love.math.random(1, 3),
            maxLife = 3,
            size = love.math.random(1, 3),
            color = { 0.9, 0.8, 0.3, 0.6 }
        })
    end

    local i = 1
    while i <= #self.entities.particles do
        local p = self.entities.particles[i]
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.life = p.life - dt
        p.color[4] = 0.6 * (p.life / p.maxLife)
        if p.life <= 0 then
            table.remove(self.entities.particles, i)
        else
            i = i + 1
        end
    end
end

function TerrainGenerator:renderToCanvas()
    if not self.canvas then return end

    love.graphics.setCanvas(self.canvas)
    love.graphics.clear(0.05, 0.05, 0.08, 1)

    local cs = self.cellSize
    for y = 1, self.gridH do
        for x = 1, self.gridW do
            local h = self.heightMap[y][x]
            local c = self.colorMap[y][x]
            love.graphics.setColor(c[1], c[2], c[3], c[4])
            local drawH = h * cs * 0.5
            love.graphics.rectangle("fill", (x - 1) * cs, (y - 1) * cs - drawH, cs - 1, cs - 1 + drawH)
        end
    end

    for _, veg in ipairs(self.entities.vegetation) do
        love.graphics.setColor(veg.color[1], veg.color[2], veg.color[3], veg.color[4])
        local sway = math.sin(self.time * 2 + veg.sway) * 2
        love.graphics.rectangle("fill", veg.x - veg.width / 2, veg.y - veg.height + sway, veg.width, veg.height)
    end

    for _, enemy in ipairs(self.entities.enemies) do
        local pulse = 1 + 0.2 * math.sin(self.time * enemy.speed * 4 + enemy.phase)
        love.graphics.setColor(enemy.color[1], enemy.color[2], enemy.color[3], enemy.color[4])
        local s = enemy.size * pulse
        love.graphics.circle("fill", enemy.x, enemy.y - enemy.height * cs, s)
    end

    for _, p in ipairs(self.entities.particles) do
        love.graphics.setColor(p.color[1], p.color[2], p.color[3], p.color[4])
        love.graphics.circle("fill", p.x, p.y, p.size)
    end

    love.graphics.setCanvas()
end

function TerrainGenerator:draw(rect)
    self:renderToCanvas()

    if self.canvas then
        local cw = self.canvas:getWidth()
        local ch = self.canvas:getHeight()
        local scale = math.min(rect.w / cw, rect.h / ch) * self.camera.zoom
        local drawW = cw * scale
        local drawH = ch * scale
        local drawX = rect.x + (rect.w - drawW) / 2
        local drawY = rect.y + (rect.h - drawH) / 2

        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.canvas, drawX, drawY, 0, scale, scale)
    end
end

function TerrainGenerator:getHeightAt(wx, wy)
    local gx = math.floor(wx / self.cellSize) + 1
    local gy = math.floor(wy / self.cellSize) + 1
    if self.heightMap[gy] and self.heightMap[gy][gx] then
        return self.heightMap[gy][gx]
    end
    return 0
end

function TerrainGenerator:getStats()
    return {
        gridW = self.gridW,
        gridH = self.gridH,
        vegetationCount = #self.entities.vegetation,
        enemyCount = #self.entities.enemies,
        particleCount = #self.entities.particles,
        avgHeight = self.params.terrainHeight,
        avgVegetation = self.params.vegetationDensity,
        avgEnemy = self.params.enemyFrequency
    }
end

return TerrainGenerator

local Toolbar = {}
Toolbar.__index = Toolbar

function Toolbar:new()
    local o = setmetatable({}, self)
    o.buttons = {}
    o.hoveredButton = nil
    o.showFileMenu = false
    o.showAddMenu = false
    o.showViewMenu = false
    o:initButtons()
    return o
end

function Toolbar:init()
end

function Toolbar:initButtons()
    self.buttons = {
        { id = "file", label = "文件", x = 0, y = 0, w = 48, h = 24, action = "toggle_file_menu" },
        { id = "add", label = "添加", x = 52, y = 0, w = 48, h = 24, action = "toggle_add_menu" },
        { id = "view", label = "视图", x = 104, y = 0, w = 48, h = 24, action = "toggle_view_menu" },
        { id = "sep1", label = "|", x = 156, y = 0, w = 12, h = 24, action = nil },
        { id = "play", label = "▶", x = 172, y = 0, w = 32, h = 24, action = "play" },
        { id = "pause", label = "⏸", x = 208, y = 0, w = 32, h = 24, action = "pause" },
        { id = "stop", label = "⏹", x = 244, y = 0, w = 32, h = 24, action = "stop" },
        { id = "sep2", label = "|", x = 280, y = 0, w = 12, h = 24, action = nil },
        { id = "open_audio", label = "打开音频", x = 296, y = 0, w = 72, h = 24, action = "open_audio" },
        { id = "export", label = "导出游戏", x = 372, y = 0, w = 72, h = 24, action = "export" },
    }
end

function Toolbar:update(dt)
    local mx, my = love.mouse.getPosition()
    self.hoveredButton = nil
    for _, btn in ipairs(self.buttons) do
        if btn.action and mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
            self.hoveredButton = btn.id
        end
    end
end

function Toolbar:draw(rect)
    love.graphics.setColor(0.14, 0.14, 0.17, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h)

    for _, btn in ipairs(self.buttons) do
        if btn.action then
            if self.hoveredButton == btn.id then
                love.graphics.setColor(0.25, 0.25, 0.3, 1)
            else
                love.graphics.setColor(0.18, 0.18, 0.22, 1)
            end
            love.graphics.rectangle("fill", btn.x, btn.y + 4, btn.w, btn.h, 3)

            love.graphics.setColor(0.8, 0.8, 0.85, 1)
            love.graphics.printf(btn.label, btn.x, btn.y + 8, btn.w, "center")
        else
            love.graphics.setColor(0.3, 0.3, 0.35, 1)
            love.graphics.printf(btn.label, btn.x, btn.y + 8, btn.w, "center")
        end
    end

    if self.showFileMenu then
        self:drawDropdownMenu(rect.x, rect.h, {
            { label = "新建项目", action = "new_project" },
            { label = "打开项目", action = "open_project" },
            { label = "保存项目", action = "save_project" },
            { label = "另存为...", action = "save_as" },
        })
    end

    if self.showAddMenu then
        self:drawDropdownMenu(52, rect.h, {
            { label = "音频输入节点", action = "add_audio_input" },
            { label = "FFT分析节点", action = "add_fft" },
            { label = "频段分离节点", action = "add_band_split" },
            { label = "噪声生成器节点", action = "add_noise" },
            { label = "数学运算节点", action = "add_math" },
            { label = "平滑滤波节点", action = "add_smooth" },
            { label = "范围映射节点", action = "add_map_range" },
            { label = "地形输出节点", action = "add_terrain_output" },
        })
    end

    if self.showViewMenu then
        self:drawDropdownMenu(104, rect.h, {
            { label = "重置视图", action = "reset_view" },
            { label = "适应窗口", action = "fit_window" },
        })
    end
end

function Toolbar:drawDropdownMenu(x, y, items)
    local w, h = 160, #items * 26 + 8
    love.graphics.setColor(0.15, 0.15, 0.18, 0.97)
    love.graphics.rectangle("fill", x, y, w, h, 4)
    love.graphics.setColor(0.3, 0.3, 0.35, 1)
    love.graphics.rectangle("line", x, y, w, h, 4)

    local mx, my = love.mouse.getPosition()
    for i, item in ipairs(items) do
        local iy = y + 4 + (i - 1) * 26
        if mx >= x and mx <= x + w and my >= iy and my <= iy + 24 then
            love.graphics.setColor(0.2, 0.3, 0.5, 0.8)
            love.graphics.rectangle("fill", x + 2, iy, w - 4, 24, 2)
        end
        love.graphics.setColor(0.85, 0.85, 0.9, 1)
        love.graphics.print(item.label, x + 12, iy + 4)
    end
end

function Toolbar:mousepressed(x, y, button)
    if button ~= 1 then return nil end

    if self.showFileMenu or self.showAddMenu or self.showViewMenu then
        local menuX, menuItems
        if self.showFileMenu then menuX = 0; menuItems = {
            { action = "new_project" }, { action = "open_project" },
            { action = "save_project" }, { action = "save_as" }
        }
        elseif self.showAddMenu then menuX = 52; menuItems = {
            { action = "add_audio_input" }, { action = "add_fft" },
            { action = "add_band_split" }, { action = "add_noise" },
            { action = "add_math" }, { action = "add_smooth" },
            { action = "add_map_range" }, { action = "add_terrain_output" }
        }
        elseif self.showViewMenu then menuX = 104; menuItems = {
            { action = "reset_view" }, { action = "fit_window" }
        }
        end

        local menuW, menuH = 160, #menuItems * 26 + 8
        if x >= menuX and x <= menuX + menuW then
            for i, item in ipairs(menuItems) do
                local iy = 32 + 4 + (i - 1) * 26
                if y >= iy and y <= iy + 24 then
                    self.showFileMenu = false
                    self.showAddMenu = false
                    self.showViewMenu = false
                    return item.action
                end
            end
        end

        self.showFileMenu = false
        self.showAddMenu = false
        self.showViewMenu = false
        return nil
    end

    for _, btn in ipairs(self.buttons) do
        if btn.action and x >= btn.x and x <= btn.x + btn.w and y >= btn.y + 4 and y <= btn.y + 4 + btn.h then
            if btn.action == "toggle_file_menu" then
                self.showFileMenu = not self.showFileMenu
                self.showAddMenu = false
                self.showViewMenu = false
            elseif btn.action == "toggle_add_menu" then
                self.showAddMenu = not self.showAddMenu
                self.showFileMenu = false
                self.showViewMenu = false
            elseif btn.action == "toggle_view_menu" then
                self.showViewMenu = not self.showViewMenu
                self.showFileMenu = false
                self.showAddMenu = false
            else
                self.showFileMenu = false
                self.showAddMenu = false
                self.showViewMenu = false
                return btn.action
            end
        end
    end
    return nil
end

function Toolbar:mousereleased(x, y, button)
end

function Toolbar:mousemoved(x, y, dx, dy)
end

return Toolbar

local NodeEditor = require("modules.node_editor")

local NodeGraphUI = {}
NodeGraphUI.__index = NodeGraphUI

function NodeGraphUI:new()
    local o = setmetatable({}, self)
    o.editor = NodeEditor:new()
    o.isDragging = false
    o.isPanning = false
    o.panStart = { x = 0, y = 0 }
    o.font = nil
    o.smallFont = nil
    o.isConnecting = false
    o.connectStart = nil
    o.connectingFromNodeId = nil
    o.connectingFromPortIdx = nil
    o.connectingFromType = nil
    o.connectionValid = true
    o.hoveredTargetPort = nil
    o.connectionErrorMsg = ""
    o.feedbackAnim = 0
    return o
end

function NodeGraphUI:init()
    self.editor:init()
    self.font = love.graphics.newFont(11)
    self.smallFont = love.graphics.newFont(9)
end

function NodeGraphUI:update(dt)
    self.editor:evaluate()
    if self.feedbackAnim > 0 then
        self.feedbackAnim = math.max(0, self.feedbackAnim - dt * 2)
    end
end

function NodeGraphUI:draw(rect)
    love.graphics.setColor(0.06, 0.06, 0.08, 1)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h)

    self:drawGrid(rect)
    self:drawConnections(rect)
    if self.isConnecting and self.connectStart then
        self:drawTempConnection(rect)
    end
    self:drawNodes(rect)
    self:drawPanelLabel(rect)
end

function NodeGraphUI:drawGrid(rect)
    local gs = self.editor.gridSize
    love.graphics.setColor(0.1, 0.1, 0.12, 0.5)
    love.graphics.setLineWidth(0.5)

    local panX = self.editor.pan.x % gs
    local panY = self.editor.pan.y % gs

    for x = rect.x + panX, rect.x + rect.w, gs do
        love.graphics.line(x, rect.y, x, rect.y + rect.h)
    end
    for y = rect.y + panY, rect.y + rect.h, gs do
        love.graphics.line(rect.x, y, rect.x + rect.w, y)
    end
    love.graphics.setLineWidth(1)
end

function NodeGraphUI:drawNodes(rect)
    for id, node in pairs(self.editor.nodes) do
        self:drawNode(node, rect)
    end
end

function NodeGraphUI:drawNode(node, rect)
    local headerH = 24
    local portSpacing = 20
    local maxPorts = math.max(#node.inputs, #node.outputs)
    local nodeH = headerH + maxPorts * portSpacing + 8

    if node.isGroup and node.collapsed then
        nodeH = headerH + math.max(#node.inputs, #node.outputs) * portSpacing + 8
    end

    local nx = node.x + self.editor.pan.x
    local ny = node.y + self.editor.pan.y

    if nx + node.width < rect.x or nx > rect.x + rect.w or
       ny + nodeH < rect.y or ny > rect.y + rect.h then
        return
    end

    local isSelected = self.editor:isNodeSelected(node.id)

    if node.isGroup then
        love.graphics.setColor(0.25, 0.25, 0.3, 0.5)
        love.graphics.rectangle("fill", nx - 4, ny - 4, node.width + 8, nodeH + 8, 6)
    end

    love.graphics.setColor(0.12, 0.12, 0.15, 0.95)
    love.graphics.rectangle("fill", nx, ny, node.width, nodeH, 4)

    local c = node.color or { 0.3, 0.3, 0.3 }
    love.graphics.setColor(c[1], c[2], c[3], 0.9)
    love.graphics.rectangle("fill", nx, ny, node.width, headerH, 4)
    love.graphics.rectangle("fill", nx, ny + headerH - 4, node.width, 4)

    if node.isGroup then
        love.graphics.setColor(1, 1, 1, 0.6)
        love.graphics.setFont(self.smallFont)
        local expandIcon = node.collapsed and "▼" or "▲"
        love.graphics.print(expandIcon, nx + node.width - 18, ny + 6)
    end

    if isSelected then
        love.graphics.setColor(1, 0.8, 0.2, 0.8)
        love.graphics.rectangle("line", nx - 1, ny - 1, node.width + 2, nodeH + 2, 5)
    else
        love.graphics.setColor(0.3, 0.3, 0.35, 0.6)
        love.graphics.rectangle("line", nx, ny, node.width, nodeH, 4)
    end

    love.graphics.setColor(0.95, 0.95, 1, 1)
    love.graphics.setFont(self.font)
    love.graphics.print(node.name, nx + 8, ny + 5)

    for i, port in ipairs(node.inputs) do
        local py = ny + headerH + (i - 1) * portSpacing + portSpacing / 2
        local portColor = self:getPortColor(port.type)
        love.graphics.setColor(portColor[1], portColor[2], portColor[3], 0.9)
        love.graphics.circle("fill", nx, py, self.editor.portRadius)
        love.graphics.setColor(0.15, 0.15, 0.18, 1)
        love.graphics.circle("fill", nx, py, self.editor.portRadius - 2)
        if port.connected then
            love.graphics.setColor(portColor[1], portColor[2], portColor[3], 1)
            love.graphics.circle("fill", nx, py, self.editor.portRadius - 3)
        end

        love.graphics.setColor(0.7, 0.7, 0.75, 1)
        love.graphics.setFont(self.smallFont)
        love.graphics.print(port.name, nx + 10, py - 5)
    end

    for i, port in ipairs(node.outputs) do
        local py = ny + headerH + (i - 1) * portSpacing + portSpacing / 2
        local portColor = self:getPortColor(port.type)
        love.graphics.setColor(portColor[1], portColor[2], portColor[3], 0.9)
        love.graphics.circle("fill", nx + node.width, py, self.editor.portRadius)
        love.graphics.setColor(0.15, 0.15, 0.18, 1)
        love.graphics.circle("fill", nx + node.width, py, self.editor.portRadius - 2)
        if port.connected then
            love.graphics.setColor(portColor[1], portColor[2], portColor[3], 1)
            love.graphics.circle("fill", nx + node.width, py, self.editor.portRadius - 3)
        end

        love.graphics.setColor(0.7, 0.7, 0.75, 1)
        love.graphics.setFont(self.smallFont)
        love.graphics.print(port.name, nx + node.width - 8 - self.smallFont:getWidth(port.name), py - 5)
    end
end

function NodeGraphUI:getPortColor(portType)
    local colors = {
        float = { 0.3, 0.7, 1.0 },
        int = { 0.9, 0.7, 0.3 },
        waveform = { 0.3, 1.0, 0.5 },
        spectrum = { 0.8, 0.3, 1.0 },
    }
    return colors[portType] or { 0.6, 0.6, 0.6 }
end

function NodeGraphUI:drawConnections(rect)
    for _, conn in pairs(self.editor.connections) do
        local fromNode = self.editor.nodes[conn.fromNodeId]
        local toNode = self.editor.nodes[conn.toNodeId]
        if fromNode and toNode then
            local fromPos = self.editor:getPortPosition(fromNode, true, conn.fromPortIdx)
            local toPos = self.editor:getPortPosition(toNode, false, conn.toPortIdx)

            fromPos.x = fromPos.x + self.editor.pan.x
            fromPos.y = fromPos.y + self.editor.pan.y
            toPos.x = toPos.x + self.editor.pan.x
            toPos.y = toPos.y + self.editor.pan.y

            self:drawBezierConnection(fromPos, toPos)
        end
    end
end

function NodeGraphUI:drawBezierConnection(from, to)
    local dx = math.abs(to.x - from.x) * 0.5
    dx = math.max(dx, 30)

    love.graphics.setColor(0.4, 0.6, 0.9, 0.8)
    love.graphics.setLineWidth(2)
    love.graphics.bezierCurve(
        from.x, from.y,
        from.x + dx, from.y,
        to.x - dx, to.y,
        to.x, to.y
    )

    love.graphics.setColor(0.5, 0.7, 1.0, 0.4)
    love.graphics.setLineWidth(4)
    love.graphics.bezierCurve(
        from.x, from.y,
        from.x + dx, from.y,
        to.x - dx, to.y,
        to.x, to.y
    )
    love.graphics.setLineWidth(1)
end

function NodeGraphUI:drawTempConnection(rect)
    if not self.isConnecting or not self.connectStart then return end

    local mx, my = love.mouse.getPosition()
    local targetPort = self:getPortAt(mx, my, rect)

    local valid = true
    local errorMsg = ""

    if targetPort and targetPort.isInput and
       targetPort.nodeId ~= self.connectingFromNodeId and
       self.connectingFromType ~= nil then
        local targetNode = self.editor.nodes[targetPort.nodeId]
        if targetNode then
            local targetType = targetNode.inputs[targetPort.portIdx] and targetNode.inputs[targetPort.portIdx].type
            if targetType then
                valid = NodeEditor.canConnectPorts(self.connectingFromType, targetType)
                if not valid then
                    errorMsg = "类型不匹配: " .. self.connectingFromType .. " → " .. targetType
                end
            end
        end
    end

    local animOffset = 0
    if not valid then
        animOffset = math.sin(love.timer.getTime() * 15) * 2
    end

    local fromX = self.connectStart.x
    local fromY = self.connectStart.y
    local toX = mx + animOffset
    local toY = my

    if valid then
        love.graphics.setColor(1, 0.8, 0.3, 0.7)
        love.graphics.setLineWidth(2)
        local dx = math.abs(toX - fromX) * 0.5
        dx = math.max(dx, 30)
        love.graphics.bezierCurve(fromX, fromY, fromX + dx, fromY, toX - dx, toY, toX, toY)
    else
        love.graphics.setColor(1.0, 0.15, 0.15, 0.9)
        love.graphics.setLineWidth(2.5)
        love.graphics.setLineStyle("rough")
        local dashLen = 8
        local gapLen = 6
        local dx = toX - fromX
        local dy = toY - fromY
        local len = math.sqrt(dx * dx + dy * dy)
        local nx = dx / len
        local ny = dy / len
        local t = 0
        while t < len do
            local segLen = math.min(dashLen, len - t)
            local sx = fromX + nx * t
            local sy = fromY + ny * t
            local ex = fromX + nx * (t + segLen)
            local ey = fromY + ny * (t + segLen)
            love.graphics.line(sx, sy, ex, ey)
            t = t + segLen + gapLen
        end
        love.graphics.setLineStyle("smooth")

        if errorMsg ~= "" then
            local textW = love.graphics.getFont():getWidth(errorMsg)
            local textX = mx - textW / 2
            local textY = my - 30
            love.graphics.setColor(0.1, 0.1, 0.1, 0.85)
            love.graphics.rectangle("fill", textX - 6, textY - 4, textW + 12, 18, 3)
            love.graphics.setColor(1.0, 0.3, 0.3, 1)
            love.graphics.setFont(self.smallFont)
            love.graphics.print(errorMsg, textX, textY - 1)
        end
    end

    love.graphics.setLineWidth(1)
end

function NodeGraphUI:drawPanelLabel(rect)
    love.graphics.setColor(0.5, 0.5, 0.55, 0.6)
    love.graphics.setFont(self.smallFont)
    love.graphics.print("NODE GRAPH EDITOR", rect.x + 4, rect.y + 3)
    love.graphics.print(string.format("Nodes: %d  Connections: %d",
        self:countNodes(), self:countConnections()), rect.x + 4, rect.y + 15)
end

function NodeGraphUI:countNodes()
    local c = 0
    for _ in pairs(self.editor.nodes) do c = c + 1 end
    return c
end

function NodeGraphUI:countConnections()
    local c = 0
    for _ in pairs(self.editor.connections) do c = c + 1 end
    return c
end

function NodeGraphUI:mousepressed(x, y, button)
    local mx = x - self.editor.pan.x
    local my = y - self.editor.pan.y

    if button == 1 then
        local portHit = self.editor:hitTestPort(mx, my)
        if portHit then
            if portHit.isOutput then
                self.isConnecting = true
                self.connectStart = { x = portHit.pos.x + self.editor.pan.x, y = portHit.pos.y + self.editor.pan.y }
                self.connectingFromNodeId = portHit.nodeId
                self.connectingFromPortIdx = portHit.portIdx
                local fromNode = self.editor.nodes[portHit.nodeId]
                if fromNode and fromNode.outputs[portHit.portIdx] then
                    self.connectingFromType = fromNode.outputs[portHit.portIdx].type
                end
            end
            return "port_click"
        end

        local nodeHit = self.editor:hitTestNode(mx, my)
        if nodeHit then
            local shiftPressed = love.keyboard.isDown("lshift") or love.keyboard.isDown("rshift")
            self.editor:selectNode(nodeHit, shiftPressed)
            self.isDragging = true
            local node = self.editor.nodes[nodeHit]
            if node then
                self.dragOffset = { x = mx - node.x, y = my - node.y }
                self.dragSelected = self.editor:getSelectedNodes()
            end
            return "node_select"
        else
            self.editor:selectNode(nil)
        end
    elseif button == 2 then
        self.isPanning = true
        self.panStart = { x = x - self.editor.pan.x, y = y - self.editor.pan.y }
        return "pan_start"
    elseif button == 3 then
        local nodeHit = self.editor:hitTestNode(mx, my)
        if nodeHit then
            self.editor:removeNode(nodeHit)
            return "node_delete"
        end
    end
    return nil
end

function NodeGraphUI:mousereleased(x, y, button)
    if button == 1 then
        if self.isConnecting then
            local mx = x - self.editor.pan.x
            local my = y - self.editor.pan.y
            local portHit = self.editor:hitTestPort(mx, my)
            if portHit and not portHit.isOutput then
                local conn, err = self.editor:addConnection(
                    self.connectingFromNodeId,
                    self.connectingFromPortIdx,
                    portHit.nodeId,
                    portHit.portIdx
                )
                self:showConnectionFeedback(conn ~= nil, err)
            end
            self.isConnecting = false
            self.connectStart = nil
            self.connectingFromNodeId = nil
            self.connectingFromPortIdx = nil
            self.connectingFromType = nil
        end
        self.isDragging = false
    elseif button == 2 then
        self.isPanning = false
    end
end

function NodeGraphUI:mousemoved(x, y, dx, dy)
    if self.isDragging and self.dragSelected then
        local mx = x - self.editor.pan.x
        local my = y - self.editor.pan.y
        if self.dragOffset and self.editor.selectedNode then
            local selNode = self.editor.nodes[self.editor.selectedNode]
            if selNode then
                local targetX = mx - self.dragOffset.x
                local targetY = my - self.dragOffset.y
                local dx_node = targetX - selNode.x
                local dy_node = targetY - selNode.y
                for _, nodeId in ipairs(self.dragSelected) do
                    local node = self.editor.nodes[nodeId]
                    if node then
                        node.x = node.x + dx_node
                        node.y = node.y + dy_node
                    end
                end
            end
        end
    elseif self.isPanning then
        self.editor.pan.x = x - self.panStart.x
        self.editor.pan.y = y - self.panStart.y
    end
end

function NodeGraphUI:wheelmoved(x, y)
    if y > 0 then
        self.editor.zoom = math.min(3, self.editor.zoom * 1.1)
    elseif y < 0 then
        self.editor.zoom = math.max(0.3, self.editor.zoom / 1.1)
    end
end

function NodeGraphUI:getPortAt(x, y, rect)
    local mx = x - self.editor.pan.x
    local my = y - self.editor.pan.y
    local hit = self.editor:hitTestPort(mx, my)
    if hit then
        return {
            nodeId = hit.nodeId,
            portIdx = hit.portIdx,
            isInput = not hit.isOutput,
            isOutput = hit.isOutput
        }
    end
    return nil
end

function NodeGraphUI:showConnectionFeedback(success, msg)
    self.feedbackAnim = 1.0
    self.connectionErrorMsg = msg or ""
    if not success and msg then
        print("[NodeGraph] 连接被拒绝: " .. msg)
    end
end

function NodeGraphUI:getEditor()
    return self.editor
end

return NodeGraphUI

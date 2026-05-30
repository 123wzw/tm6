local NodeEditor = {}
NodeEditor.__index = NodeEditor

local PORT_TYPE_COMPAT = {
    float = { float = true, int = true },
    int = { int = true, float = true },
    waveform = { waveform = true },
    spectrum = { spectrum = true },
}

function NodeEditor.canConnectPorts(fromType, toType)
    if fromType == toType then return true end
    local compat = PORT_TYPE_COMPAT[fromType]
    if compat and compat[toType] then return true end
    return false
end

local NODE_TYPES = {
    audio_input = {
        name = "音频输入",
        category = "input",
        color = { 0.3, 0.5, 0.8 },
        outputs = {
            { name = "波形", type = "waveform" },
            { name = "低频", type = "float" },
            { name = "中频", type = "float" },
            { name = "高频", type = "float" },
            { name = "频谱", type = "spectrum" },
            { name = "RMS", type = "float" },
            { name = "质心", type = "float" }
        },
        inputs = {}
    },
    fft_analyze = {
        name = "FFT分析",
        category = "processing",
        color = { 0.5, 0.3, 0.8 },
        inputs = {
            { name = "波形", type = "waveform" },
            { name = "窗口大小", type = "int" },
            { name = "跳跃大小", type = "int" }
        },
        outputs = {
            { name = "频谱", type = "spectrum" },
            { name = "幅度", type = "float" },
            { name = "相位", type = "float" }
        }
    },
    band_split = {
        name = "频段分离",
        category = "processing",
        color = { 0.8, 0.5, 0.3 },
        inputs = {
            { name = "频谱", type = "spectrum" },
            { name = "低频截止", type = "float" },
            { name = "中频截止", type = "float" }
        },
        outputs = {
            { name = "低频能量", type = "float" },
            { name = "中频能量", type = "float" },
            { name = "高频能量", type = "float" }
        }
    },
    noise_gen = {
        name = "噪声生成器",
        category = "generator",
        color = { 0.3, 0.8, 0.5 },
        inputs = {
            { name = "缩放", type = "float" },
            { name = "种子", type = "int" },
            { name = "八度", type = "int" }
        },
        outputs = {
            { name = "噪声值", type = "float" }
        }
    },
    terrain_output = {
        name = "地形输出",
        category = "output",
        color = { 0.8, 0.3, 0.3 },
        inputs = {
            { name = "高度", type = "float" },
            { name = "植被密度", type = "float" },
            { name = "敌人频率", type = "float" },
            { name = "颜色偏移", type = "float" }
        },
        outputs = {}
    },
    math_op = {
        name = "数学运算",
        category = "processing",
        color = { 0.6, 0.6, 0.3 },
        inputs = {
            { name = "A", type = "float" },
            { name = "B", type = "float" },
            { name = "运算", type = "int" }
        },
        outputs = {
            { name = "结果", type = "float" }
        }
    },
    smooth = {
        name = "平滑滤波",
        category = "processing",
        color = { 0.4, 0.7, 0.7 },
        inputs = {
            { name = "输入", type = "float" },
            { name = "系数", type = "float" }
        },
        outputs = {
            { name = "输出", type = "float" }
        }
    },
    map_range = {
        name = "范围映射",
        category = "processing",
        color = { 0.7, 0.4, 0.7 },
        inputs = {
            { name = "输入", type = "float" },
            { name = "输入最小", type = "float" },
            { name = "输入最大", type = "float" },
            { name = "输出最小", type = "float" },
            { name = "输出最大", type = "float" }
        },
        outputs = {
            { name = "输出", type = "float" }
        }
    },
    group = {
        name = "复合节点",
        category = "group",
        color = { 0.4, 0.4, 0.5 },
        inputs = {},
        outputs = {}
    }
}

function NodeEditor:new()
    local o = setmetatable({}, self)
    o.nodes = {}
    o.connections = {}
    o.nextNodeId = 1
    o.nextConnId = 1
    o.selectedNodes = {}
    o.selectedNode = nil
    o.draggingNode = nil
    o.dragOffset = { x = 0, y = 0 }
    o.connectingFrom = nil
    o.connectingFromPort = nil
    o.pan = { x = 0, y = 0 }
    o.zoom = 1.0
    o.gridSize = 20
    o.nodeWidth = 160
    o.portRadius = 6
    o.nodeTypes = NODE_TYPES
    o.showMenu = false
    o.menuPos = { x = 0, y = 0 }
    o.hoveredNode = nil
    o.hoveredPort = nil
    o.values = {}
    return o
end

function NodeEditor:init()
    self:addDefaultGraph()
end

function NodeEditor:addDefaultGraph()
    local audioNode = self:addNode("audio_input", 50, 100)
    local bandNode = self:addNode("band_split", 300, 80)
    local terrainNode = self:addNode("terrain_output", 600, 100)

    self:addConnection(audioNode.id, 5, bandNode.id, 1)
    self:addConnection(bandNode.id, 1, terrainNode.id, 1)
    self:addConnection(bandNode.id, 2, terrainNode.id, 2)
    self:addConnection(bandNode.id, 3, terrainNode.id, 3)
end

function NodeEditor:addNode(typeName, x, y)
    local nodeType = self.nodeTypes[typeName]
    if not nodeType then return nil end

    local node = {
        id = self.nextNodeId,
        type = typeName,
        name = nodeType.name,
        x = x or 0,
        y = y or 0,
        width = self.nodeWidth,
        inputs = {},
        outputs = {},
        values = {},
        color = nodeType.color
    }

    for i, port in ipairs(nodeType.inputs) do
        node.inputs[i] = {
            index = i,
            name = port.name,
            type = port.type,
            connected = false,
            value = port.type == "float" and 0 or (port.type == "int" and 0 or nil)
        }
    end

    for i, port in ipairs(nodeType.outputs) do
        node.outputs[i] = {
            index = i,
            name = port.name,
            type = port.type,
            connected = false,
            value = nil
        }
    end

    self.nodes[node.id] = node
    self.nextNodeId = self.nextNodeId + 1
    return node
end

function NodeEditor:addConnection(fromNodeId, fromPortIdx, toNodeId, toPortIdx)
    if fromNodeId == toNodeId then return nil, "无法连接到自身" end

    local fromNode = self.nodes[fromNodeId]
    local toNode = self.nodes[toNodeId]
    if not fromNode or not toNode then return nil, "节点不存在" end

    local fromPort = fromNode.outputs[fromPortIdx]
    local toPort = toNode.inputs[toPortIdx]
    if not fromPort or not toPort then return nil, "端口不存在" end

    if not NodeEditor.canConnectPorts(fromPort.type, toPort.type) then
        return nil, "类型不匹配: " .. fromPort.type .. " → " .. toPort.type
    end

    for _, conn in pairs(self.connections) do
        if conn.toNodeId == toNodeId and conn.toPortIdx == toPortIdx then
            self.connections[conn.id] = nil
        end
    end

    local conn = {
        id = self.nextConnId,
        fromNodeId = fromNodeId,
        fromPortIdx = fromPortIdx,
        toNodeId = toNodeId,
        toPortIdx = toPortIdx,
        valid = true
    }

    fromNode.outputs[fromPortIdx].connected = true
    toNode.inputs[toPortIdx].connected = true
    self.connections[conn.id] = conn
    self.nextConnId = self.nextConnId + 1
    return conn
end

function NodeEditor:removeNode(nodeId)
    local node = self.nodes[nodeId]
    if not node then return end

    local connsToRemove = {}
    for id, conn in pairs(self.connections) do
        if conn.fromNodeId == nodeId or conn.toNodeId == nodeId then
            table.insert(connsToRemove, id)
        end
    end
    for _, id in ipairs(connsToRemove) do
        self:removeConnection(id)
    end

    self.nodes[nodeId] = nil
    if self.selectedNode == nodeId then self.selectedNode = nil end
end

function NodeEditor:removeConnection(connId)
    local conn = self.connections[connId]
    if not conn then return end

    local fromNode = self.nodes[conn.fromNodeId]
    local toNode = self.nodes[conn.toNodeId]
    if fromNode and fromNode.outputs[conn.fromPortIdx] then
        fromNode.outputs[conn.fromPortIdx].connected = false
    end
    if toNode and toNode.inputs[conn.toPortIdx] then
        toNode.inputs[conn.toPortIdx].connected = false
    end
    self.connections[connId] = nil
end

function NodeEditor:evaluate()
    local evaluated = {}
    local results = {}

    local function evalNode(nodeId)
        if evaluated[nodeId] then return results[nodeId] end
        evaluated[nodeId] = true

        local node = self.nodes[nodeId]
        if not node then
            results[nodeId] = {}
            return results[nodeId]
        end

        local inputValues = {}
        for i, input in ipairs(node.inputs) do
            inputValues[i] = input.value or 0
        end

        for _, conn in pairs(self.connections) do
            if conn.toNodeId == nodeId then
                local fromResult = evalNode(conn.fromNodeId)
                if fromResult and fromResult[conn.fromPortIdx] then
                    inputValues[conn.toPortIdx] = fromResult[conn.fromPortIdx]
                end
            end
        end

        results[nodeId] = self:computeNode(node, inputValues)
        return results[nodeId]
    end

    for id, node in pairs(self.nodes) do
        if node.type == "terrain_output" then
            evalNode(id)
        end
    end

    return results
end

function NodeEditor:selectNode(nodeId, additive)
    if additive then
        if self.selectedNodes[nodeId] then
            self.selectedNodes[nodeId] = nil
            if self.selectedNode == nodeId then self.selectedNode = nil end
        else
            self.selectedNodes[nodeId] = true
            self.selectedNode = nodeId
        end
    else
        self.selectedNodes = {}
        if nodeId then
            self.selectedNodes[nodeId] = true
            self.selectedNode = nodeId
        end
    end
end

function NodeEditor:isNodeSelected(nodeId)
    return self.selectedNodes[nodeId] == true
end

function NodeEditor:getSelectedNodes()
    local list = {}
    for id, _ in pairs(self.selectedNodes) do
        table.insert(list, id)
    end
    return list
end

function NodeEditor:groupSelectedNodes()
    local selected = self:getSelectedNodes()
    if #selected < 2 then return nil end

    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    for _, nodeId in ipairs(selected) do
        local node = self.nodes[nodeId]
        if node then
            minX = math.min(minX, node.x)
            minY = math.min(minY, node.y)
            maxX = math.max(maxX, node.x + node.width)
        end
    end

    local externalConns = { inputs = {}, outputs = {} }
    for _, conn in pairs(self.connections) do
        local fromSelected = self.selectedNodes[conn.fromNodeId]
        local toSelected = self.selectedNodes[conn.toNodeId]

        if fromSelected and not toSelected then
            table.insert(externalConns.outputs, conn)
        elseif not fromSelected and toSelected then
            table.insert(externalConns.inputs, conn)
        end
    end

    local groupNode = {
        id = self.nextNodeId,
        type = "group",
        name = "复合节点",
        x = minX,
        y = minY,
        width = math.max(200, maxX - minX),
        inputs = {},
        outputs = {},
        values = {},
        color = { 0.4, 0.4, 0.5 },
        isGroup = true,
        collapsed = true,
        childNodes = {},
        childConnections = {},
        exposedInputs = {},
        exposedOutputs = {}
    }

    for _, conn in ipairs(externalConns.inputs) do
        local toNode = self.nodes[conn.toNodeId]
        if toNode then
            local port = toNode.inputs[conn.toPortIdx]
            if port then
                table.insert(groupNode.exposedInputs, {
                    name = port.name,
                    type = port.type,
                    toNodeId = conn.toNodeId,
                    toPortIdx = conn.toPortIdx,
                    origConnId = conn.id
                })
            end
        end
    end

    for _, conn in ipairs(externalConns.outputs) do
        local fromNode = self.nodes[conn.fromNodeId]
        if fromNode then
            local port = fromNode.outputs[conn.fromPortIdx]
            if port then
                table.insert(groupNode.exposedOutputs, {
                    name = port.name,
                    type = port.type,
                    fromNodeId = conn.fromNodeId,
                    fromPortIdx = conn.fromPortIdx,
                    origConnId = conn.id
                })
            end
        end
    end

    for i, exposed in ipairs(groupNode.exposedInputs) do
        groupNode.inputs[i] = {
            index = i,
            name = exposed.name,
            type = exposed.type,
            connected = true,
            value = nil
        }
    end

    for i, exposed in ipairs(groupNode.exposedOutputs) do
        groupNode.outputs[i] = {
            index = i,
            name = exposed.name,
            type = exposed.type,
            connected = true,
            value = nil
        }
    end

    for _, nodeId in ipairs(selected) do
        local node = self.nodes[nodeId]
        if node then
            node.localX = node.x - groupNode.x
            node.localY = node.y - groupNode.y
            node.parentGroup = groupNode.id
            groupNode.childNodes[nodeId] = node
            self.nodes[nodeId] = nil
        end
    end

    for id, conn in pairs(self.connections) do
        local fromSelected = self.selectedNodes[conn.fromNodeId]
        local toSelected = self.selectedNodes[conn.toNodeId]
        if fromSelected and toSelected then
            groupNode.childConnections[id] = conn
            self.connections[id] = nil
        end
    end

    self.nodes[groupNode.id] = groupNode
    self.nextNodeId = self.nextNodeId + 1

    self.selectedNodes = {}
    self.selectedNodes[groupNode.id] = true
    self.selectedNode = groupNode.id

    return groupNode
end

function NodeEditor:ungroupNode(groupNodeId)
    local group = self.nodes[groupNodeId]
    if not group or not group.isGroup then return end

    for id, node in pairs(group.childNodes) do
        node.x = group.x + (node.localX or 0)
        node.y = group.y + (node.localY or 0)
        node.parentGroup = nil
        self.nodes[id] = node
        self.selectedNodes[id] = true
    end

    for id, conn in pairs(group.childConnections) do
        self.connections[id] = conn
    end

    self.nodes[groupNodeId] = nil
    self.selectedNodes[groupNodeId] = nil
    self.selectedNode = nil
end

function NodeEditor:toggleGroupCollapse(groupNodeId)
    local group = self.nodes[groupNodeId]
    if group and group.isGroup then
        group.collapsed = not group.collapsed
    end
end

function NodeEditor:computeNode(node, inputs)
    local outputs = {}

    if node.isGroup and node.collapsed then
        for i, exposed in ipairs(node.exposedInputs) do
            local childNode = node.childNodes[exposed.toNodeId]
            if childNode then
                childNode.inputs[exposed.toPortIdx].value = inputs[i]
            end
        end

        local evaluated = {}
        local childResults = {}

        local function evalChild(childId)
            if evaluated[childId] then return childResults[childId] end
            evaluated[childId] = true
            local child = node.childNodes[childId]
            if not child then return {} end

            local childInputs = {}
            for i, port in ipairs(child.inputs) do
                childInputs[i] = port.value or 0
            end

            for _, conn in pairs(node.childConnections) do
                if conn.toNodeId == childId then
                    local fromResult = evalChild(conn.fromNodeId)
                    if fromResult and fromResult[conn.fromPortIdx] then
                        childInputs[conn.toPortIdx] = fromResult[conn.fromPortIdx]
                    end
                end
            end

            childResults[childId] = self:computeNode(child, childInputs)
            return childResults[childId]
        end

        for i, exposed in ipairs(node.exposedOutputs) do
            local result = evalChild(exposed.fromNodeId)
            outputs[i] = result and result[exposed.fromPortIdx] or 0
        end

        return outputs
    end

    if node.type == "audio_input" then
        outputs[1] = 0
        outputs[2] = 0
        outputs[3] = 0
        outputs[4] = 0
        outputs[5] = 0
        outputs[6] = 0
        outputs[7] = 0
    elseif node.type == "band_split" then
        local spectrum = inputs[1] or 0
        local lowCut = inputs[2] or 300
        local midCut = inputs[3] or 2000
        outputs[1] = spectrum * 0.5
        outputs[2] = spectrum * 0.3
        outputs[3] = spectrum * 0.2
    elseif node.type == "terrain_output" then
        node.values = {
            height = inputs[1] or 0,
            vegetation = inputs[2] or 0,
            enemyFreq = inputs[3] or 0,
            colorShift = inputs[4] or 0
        }
    elseif node.type == "noise_gen" then
        local scale = inputs[1] or 1
        local seed = inputs[2] or 42
        local octaves = inputs[3] or 4
        outputs[1] = love.math.noise(scale, seed, octaves)
    elseif node.type == "math_op" then
        local a = inputs[1] or 0
        local b = inputs[2] or 0
        local op = inputs[3] or 0
        if op == 0 then outputs[1] = a + b
        elseif op == 1 then outputs[1] = a - b
        elseif op == 2 then outputs[1] = a * b
        elseif op == 3 then outputs[1] = b ~= 0 and a / b or 0
        else outputs[1] = a + b end
    elseif node.type == "smooth" then
        local input = inputs[1] or 0
        local factor = inputs[2] or 0.85
        local prev = node._smoothPrev or 0
        node._smoothPrev = prev * factor + input * (1 - factor)
        outputs[1] = node._smoothPrev
    elseif node.type == "map_range" then
        local val = inputs[1] or 0
        local inMin = inputs[2] or 0
        local inMax = inputs[3] or 1
        local outMin = inputs[4] or 0
        local outMax = inputs[5] or 1
        local range = inMax - inMin
        if range == 0 then
            outputs[1] = outMin
        else
            local t = (val - inMin) / range
            outputs[1] = outMin + t * (outMax - outMin)
        end
    end

    return outputs
end

function NodeEditor:getOutputNodeValues()
    for _, node in pairs(self.nodes) do
        if node.type == "terrain_output" and node.values then
            return node.values
        end
    end
    return { height = 0, vegetation = 0, enemyFreq = 0, colorShift = 0 }
end

function NodeEditor:getPortPosition(node, isOutput, portIdx)
    local headerH = 24
    local portSpacing = 20
    local maxPorts = math.max(#node.inputs, #node.outputs)
    local nodeH = headerH + maxPorts * portSpacing + 8

    if isOutput then
        return {
            x = node.x + node.width,
            y = node.y + headerH + (portIdx - 1) * portSpacing + portSpacing / 2
        }
    else
        return {
            x = node.x,
            y = node.y + headerH + (portIdx - 1) * portSpacing + portSpacing / 2
        }
    end
end

function NodeEditor:hitTestNode(mx, my)
    for id, node in pairs(self.nodes) do
        local headerH = 24
        local maxPorts = math.max(#node.inputs, #node.outputs)
        local portSpacing = 20
        local nodeH = headerH + maxPorts * portSpacing + 8
        if mx >= node.x and mx <= node.x + node.width and
           my >= node.y and my <= node.y + nodeH then
            return id
        end
    end
    return nil
end

function NodeEditor:hitTestPort(mx, my)
    local threshold = self.portRadius + 4
    for id, node in pairs(self.nodes) do
        for i, port in ipairs(node.outputs) do
            local pos = self:getPortPosition(node, true, i)
            local dx, dy = mx - pos.x, my - pos.y
            if dx * dx + dy * dy < threshold * threshold then
                return { nodeId = id, portIdx = i, isOutput = true, pos = pos }
            end
        end
        for i, port in ipairs(node.inputs) do
            local pos = self:getPortPosition(node, false, i)
            local dx, dy = mx - pos.x, my - pos.y
            if dx * dx + dy * dy < threshold * threshold then
                return { nodeId = id, portIdx = i, isOutput = false, pos = pos }
            end
        end
    end
    return nil
end

function NodeEditor:serialize()
    local data = {
        nodes = {},
        connections = {},
        nextNodeId = self.nextNodeId,
        nextConnId = self.nextConnId,
        pan = { x = self.pan.x, y = self.pan.y },
        zoom = self.zoom
    }
    for id, node in pairs(self.nodes) do
        data.nodes[id] = {
            id = node.id,
            type = node.type,
            x = node.x,
            y = node.y,
            values = node.values or {}
        }
    end
    for id, conn in pairs(self.connections) do
        data.connections[id] = {
            id = conn.id,
            fromNodeId = conn.fromNodeId,
            fromPortIdx = conn.fromPortIdx,
            toNodeId = conn.toNodeId,
            toPortIdx = conn.toPortIdx
        }
    end
    return data
end

function NodeEditor:deserialize(data)
    self.nodes = {}
    self.connections = {}
    self.nextNodeId = data.nextNodeId or 1
    self.nextConnId = data.nextConnId or 1
    self.pan = data.pan or { x = 0, y = 0 }
    self.zoom = data.zoom or 1

    for id, nd in pairs(data.nodes or {}) do
        local nodeType = self.nodeTypes[nd.type]
        if nodeType then
            local node = {
                id = nd.id,
                type = nd.type,
                name = nodeType.name,
                x = nd.x,
                y = nd.y,
                width = self.nodeWidth,
                inputs = {},
                outputs = {},
                values = nd.values or {},
                color = nodeType.color
            }
            for i, port in ipairs(nodeType.inputs) do
                node.inputs[i] = {
                    index = i, name = port.name, type = port.type,
                    connected = false, value = port.type == "float" and 0 or (port.type == "int" and 0 or nil)
                }
            end
            for i, port in ipairs(nodeType.outputs) do
                node.outputs[i] = {
                    index = i, name = port.name, type = port.type,
                    connected = false, value = nil
                }
            end
            self.nodes[id] = node
        end
    end

    for id, conn in pairs(data.connections or {}) do
        local fromNode = self.nodes[conn.fromNodeId]
        local toNode = self.nodes[conn.toNodeId]
        if fromNode and toNode then
            fromNode.outputs[conn.fromPortIdx].connected = true
            toNode.inputs[conn.toPortIdx].connected = true
            self.connections[id] = conn
        end
    end
end

return NodeEditor

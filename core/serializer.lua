local Serializer = {}
Serializer.__index = Serializer

function Serializer:new()
    local o = setmetatable({}, self)
    o.indent = 0
    o.indentStr = "  "
    return o
end

function Serializer:serialize(data)
    self.indent = 0
    return "return " .. self:_serializeValue(data)
end

function Serializer:_serializeValue(val)
    if val == nil then
        return "nil"
    elseif type(val) == "boolean" then
        return val and "true" or "false"
    elseif type(val) == "number" then
        if val ~= val then return "0/0" end
        if val == math.huge then return "math.huge" end
        if val == -math.huge then return "-math.huge" end
        return tostring(val)
    elseif type(val) == "string" then
        return string.format("%q", val)
    elseif type(val) == "table" then
        return self:_serializeTable(val)
    else
        return string.format("%q", tostring(val))
    end
end

function Serializer:_serializeTable(tbl)
    if self.indent > 50 then return "{}" end

    local isEmpty = true
    for _ in pairs(tbl) do
        isEmpty = false
        break
    end
    if isEmpty then return "{}" end

    self.indent = self.indent + 1
    local indent = string.rep(self.indentStr, self.indent)
    local closingIndent = string.rep(self.indentStr, self.indent - 1)

    local parts = {}
    local hasArray = false
    local hasHash = false
    local maxArrayIdx = 0

    for k, v in pairs(tbl) do
        if type(k) == "number" and k >= 1 and k == math.floor(k) then
            maxArrayIdx = math.max(maxArrayIdx, k)
            hasArray = true
        else
            hasHash = true
        end
    end

    if hasArray and maxArrayIdx <= #tbl then
        for i = 1, #tbl do
            local v = tbl[i]
            table.insert(parts, indent .. self:_serializeValue(v))
        end
    end

    if hasHash then
        for k, v in pairs(tbl) do
            if type(k) ~= "number" or k < 1 or k ~= math.floor(k) or k > #tbl then
                local key
                if type(k) == "string" and k:match("^[a-zA-Z_][a-zA-Z0-9_]*$") then
                    key = k
                else
                    key = "[" .. self:_serializeValue(k) .. "]"
                end
                table.insert(parts, indent .. key .. " = " .. self:_serializeValue(v))
            end
        end
    end

    self.indent = self.indent - 1

    if #parts == 0 then return "{}" end
    if #parts == 1 and #parts[1] < 60 then
        return "{ " .. parts[1]:sub(#indent + 1) .. " }"
    end

    return "{\n" .. table.concat(parts, ",\n") .. ",\n" .. closingIndent .. "}"
end

function Serializer:deserialize(str)
    if not str or str == "" then return nil end

    local func, err = loadstring(str)
    if not func then
        return nil, "解析错误: " .. tostring(err)
    end

    local ok, data = pcall(func)
    if not ok then
        return nil, "执行错误: " .. tostring(data)
    end

    return data
end

function Serializer:serializeToFile(data, filepath)
    local serialized = self:serialize(data)
    if not serialized then return false end
    return love.filesystem.write(filepath, serialized)
end

function Serializer:deserializeFromFile(filepath)
    local content = love.filesystem.read(filepath)
    if not content then return nil, "无法读取文件: " .. filepath end
    return self:deserialize(content)
end

return Serializer

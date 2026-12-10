
local Class = require("deps.LuaDS.Class").Class

------------------
-- QUEUES
------------------

local Queue = Class:extend()

function Queue:init()
    self.head = 1
    self.tail = 1
end

function Queue:is_empty()
    return self.head == self.tail
end

function Queue:peek()
    return self[self.head]
end

function Queue:add(element)
    self[self.tail] = element
    self.tail = self.tail + 1
end

function Queue:pop()
    if not self:is_empty() then
        local ret = self[self.head]
        self[self.head] = nil
        self.head = self.head + 1

        if self.head > 1000 and self.head > self.tail - self.head then
            self:clean_up()
        end
        return ret
    else
        return nil
    end
end

function Queue:clean_up()
    local size = self.tail - self.head
    for i = 0, size - 1 do
        self[1 + i] = self[self.head + i]
        self[self.head + i] = nil
    end
    self.head = 1
    self.tail = 1 + size
end

------------------
-- ORDEREDTABLES
------------------

local OrderedTable = Class:extend()

function OrderedTable:init(...)
    rawset(self, "_keys", {})
    rawset(self, "_values", {})
    for i = 1, select("#", ...), 2 do
        local k, v = select(i, ...)
        self:_set(k, v)
    end
end

function OrderedTable:_set(key, value)
    local values = rawget(self, "_values")
    if values[key] == nil then
        local keys = rawget(self, "_keys")
        keys[#keys + 1] = key
    end
    values[key] = value
end

function OrderedTable:_get(key)
    return rawget(self, "_values")[key]
end

function OrderedTable:_len()
    return #rawget(self, "_keys")
end

function OrderedTable:_pairs()
    local keys, values = rawget(self, "_keys"), rawget(self, "_values")
    local i = 0
    return function()
        i = i + 1
        local k = keys[i]
        if k ~= nil then
            return k, values[k]
        end
    end
end

function OrderedTable:__index(key)
    local member = OrderedTable[key]
    if member ~= nil then
        return member
    end
    return rawget(self, "_values")[key]
end

function OrderedTable:__newindex(key, value)
    self:_set(key, value)
end

return {
    OrderedTable = OrderedTable,
    Queue = Queue,
}


local Error = require("deps.LuaDS.Error").Error
local Class = require("deps.LuaDS.Class").Class
local Data = require("deps.LuaDS.Data").Data

local Array = Class:extend()

------------------
-- ARRAYS
-- Allows defining of arbitrary array types. 
-- Idea: Array:extend(n, m) is a class corresponding to and array of n entries, where each entry is m bytes long.
-- Then, Array:extend(n, m):new() creates an array that is n * m bytes long, split in to m-byte entries.
------------------

function Array:__index(key)
    local class = getmetatable(self)
    if type(key) == "number" then
        if not key or (type(key) == "number" and (key >= class.LENGTH or key < 0 or key % 1 ~= 0)) then
            Error("Invalid index for Array: %s", tostring(key))
        end
        local T = self.ENTRY_TYPE
        return T:read(self._data, key * T.SIZE)
    end
    return class[key]
end

function Array:__newindex(key, val)
    local class = getmetatable(self)
    if type(key) == "number" then
        if not key or (type(key) == "number" and (key >= class.LENGTH or key < 0 or key % 1 ~= 0)) then
            Error("Invalid index for Array: %s", tostring(key))
        end
        local T = class.ENTRY_TYPE
        return T:write(rawget(self, "_data"), key * T.SIZE, val)
    end
    rawset(self, key, val)
end

function Array:init(data)
    if not data then
        data = Data:blank(self.SIZE)
    end

    if not data:is_instance_of(Data) then
        Error("Attempted to instantiate Array class without a data table.")
    end

    rawset(self, "_data", data)
end

function Array:plain()
    local plain = {}
    for i = 1, self.LENGTH do
        plain[i] = self.ENTRY_TYPE.plain(self[i - 1])
    end
    return plain
end

function Array:read(data, offset)
    return self:new(data:slice(offset, offset + self.SIZE))
end

function Array:write(data, offset, val)
    data:writebyterange(offset, val._data:readbyterange(0, self.SIZE))
end

function Array:extend(length, entry_type)
    local arr = Class.extend(self)
    arr.__index = Array.__index
    arr.LENGTH = length
    arr.ENTRY_TYPE = entry_type
    arr.SIZE = length * entry_type.SIZE
    arr.ALIGNMENT = entry_type.ALIGNMENT

    return arr
end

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
-- QUEUES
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
    Array = Array,
    OrderedTable = OrderedTable,
    Queue = Queue,
}
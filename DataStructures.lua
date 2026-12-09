

local Error = require("deps.LuaDS.Error").Error
local Class = require("deps.LuaDS.Class").Class
local Data = require("deps.LuaDS.Data").Data

------------------
-- ARRAYS
-- Allows defining of arbitrary array types. 
-- Idea: Array:extend(n, type) is a class corresponding to an array of n entries, where each entry is of the specified type.
-- Then, Array:extend(n, type):new() creates an array that is n * size(type) bytes long, split into size(type) chunks.
-- Because of how metatables work, this is more space-efficient than having a single array class that every kind of array instantiates. 
-- Intuitively, two 4-u32 matrices can both point to the same metatable rather than each storing their own info.
------------------

local Array = Class:extend()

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
        Error("Provided data for array instantiation is not of type Data.")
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

local function arr_opcheck(arr1, arr2)
    if not (arr1.LENGTH == arr2.LENGTH) then
        Error("Cannot perform operations with arrays of differing lengths.")
    end
    if not (arr1.ENTRY_TYPE == arr2.ENTRY_TYPE) then
        Error("Cannot perform operations with arrays of differing element types.")
    end
end

local array_cache = {}
function Array:extend(length, entry_type)
    local key = tostring(length) .. ":" .. tostring(entry_type)
    if not array_cache[key] then
        local arr = Class.extend(self)
        arr.__index = Array.__index

        arr.LENGTH = length
        arr.ENTRY_TYPE = entry_type
        arr.SIZE = length * entry_type.SIZE
        arr.ALIGNMENT = entry_type.ALIGNMENT

        array_cache[key] = arr
    end
    return array_cache[key]
end
local function array(length, entry_type) 
    return Array:extend(length, entry_type)
end

function Array.__add(arr1, arr2)
    arr_opcheck(arr1, arr2)

    local ret = getmetatable(arr1):new()
    for i = 0, arr1.LENGTH - 1 do
        ret[i] = arr1[i] + arr2[i]
    end
    return ret
end

function Array.__mul(arr1, arr2)
    arr_opcheck(arr1, arr2)

    local ret = arr1[0] * arr2[0]
    for i = 1, arr1.LENGTH - 1 do
        ret = ret + (arr1[i] * arr2[i])
    end
    return ret
end

------------------
-- MATRICES
------------------

local Matrix = Class:extend()

-- mat[i] returns the i^th row.
function Matrix:__index(key)
    local class = getmetatable(self)
    if type(key) == "number" then
        if not key or (type(key) == "number" and (key >= class.ROWS or key < 0 or key % 1 ~= 0)) then
            Error("Invalid index for Array: %s", tostring(key))
        end
        local T = class.ENTRY_TYPE
        return array(self.COLS, T):read(self._data, key * self.COLS * T.SIZE)
    end
    return class[key]
end

-- mat[i] = arr overwites the i^th row with the data in arr.
function Matrix:__newindex(key, val)
    local class = getmetatable(self)
    if type(key) == "number" then
        if not key or (type(key) == "number" and (key >= class.ROWS or key < 0 or key % 1 ~= 0)) then
            Error("Invalid index for Array: %s", tostring(key))
        end
        local T = class.ENTRY_TYPE
        return array(self.COLS, T):write(rawget(self, "_data"), key * self.COLS * T.SIZE, val)
    end
    rawset(self, key, val)
end

function Matrix:init(data)
    if not data then
        data = Data:blank(self.SIZE)
    end

    if not data:is_instance_of(Data) then
        Error("Provided data for array instantiation is not of type Data.")
    end

    rawset(self, "_data", data)
end

function Matrix:plain()
    local plain = {}
    for i = 1, self.ROWS do
        for j = 1, self.COLS do
            plain[i][j] = self.ENTRY_TYPE.plain(self[i - 1][j - 1])
        end
    end
    return plain
end

function Matrix:read(data, offset)
    return self:new(data:slice(offset, offset + self.SIZE))
end

function Matrix:write(data, offset, val)
    data:writebyterange(offset, val._data:readbyterange(0, self.SIZE))
end

local matrix_cache = {}
function Matrix:extend(rows, cols, entry_type)
    local key = tostring(rows) .. ":" .. tostring(cols) .. ":" .. tostring(entry_type)
    if not matrix_cache[key] then
        local mat = Class.extend(self)
        mat.__index = Matrix.__index

        mat.ROWS = rows
        mat.COLS = cols
        mat.ENTRY_TYPE = entry_type
        mat.SIZE = rows * cols * entry_type.SIZE
        mat.ALIGNMENT = entry_type.ALIGNMENT

        matrix_cache[key] = mat
    end
    return matrix_cache[key]
end
local function matrix(rows, cols, entry_type)
    return Matrix:extend(rows, cols, entry_type)
end

function Matrix.__add(mat1, mat2)
    if not (mat1.ROWS == mat2.ROWS and mat1.COLS == mat2.COLS) then
        Error("Cannot add matrices of incompatible dimensions: %dx%d vs %dx%d", mat1.ROWS, mat1.COLS, mat2.ROWS, mat2.COLS)
    end
    if not (mat1.ENTRY_TYPE == mat2.ENTRY_TYPE) then
        Error("Cannot add matrices of incompatible types.")
    end

    local ret = getmetatable(mat1):new()
    for i = 0, mat1.ROWS - 1 do
        for j = 0, mat1.COLS - 1 do
            ret[i][j] = mat1[i][j] + mat2[i][j]
        end
    end
    return ret
end

function Matrix.__mul(mat1, mat2)
    if not (mat1.COLS == mat2.ROWS) then
        Error("Cannot multiply matrices of incompatible dimensions: %dx%d vs %dx%d", mat1.ROWS, mat1.COLS, mat2.ROWS, mat2.COLS)
    end
    if not (mat1.ENTRY_TYPE == mat2.ENTRY_TYPE) then
        Error("Cannot multiply matrices of incompatible types.")
    end

    local ret = matrix(mat1.ROWS, mat2.COLS, mat1.ENTRY_TYPE):new()
    for i = 0, mat1.ROWS - 1 do
        for j = 0, mat2.COLS - 1 do
            local val = mat1[i][0] * mat2[0][j]
            for k = 1, mat1.COLS - 1 do
                val = val + mat1[i][k] * mat2[k][j]
            end
            ret[i][j] = val
        end
    end
    return ret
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
    Matrix = Matrix,
    OrderedTable = OrderedTable,
    Queue = Queue,
}
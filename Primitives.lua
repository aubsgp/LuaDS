local DataClass = require("LuaDS.DataClass")
local Error = require("LuaDS.Error")

local Primitives = {}

function Primitives.signed(val, size)
    size = size or 32

    local max_pos = 2 ^ (size - 1)
    if val >= max_pos then
        val = val - 2 * max_pos
    end

    return val
end

function Primitives.unsigned(val, size)
    size = size or 32

    if val < 0 then
        val = val + 2 ^ size
    end

    return val
end

------------------
-- INT
------------------

local Int = {}
Int.__index = Int

function Int:read(data, offset)
    local val = data:read(offset, self.SIZE)
    return (self.SIGNED and Primitives.signed(val, self.SIZE * 8)) or val
end
function Int:write(data, offset, val)
    data:write(offset, self.SIZE, val)  -- Data:write already handles negatives.
end
function Int.plain(val)
    return val
end

local int_cache = {}
function Primitives._int(size, signed)
    local key = size + ((signed and 0.5) or 0)
    if not int_cache[key] then
        int_cache[key] = setmetatable({SIZE = size, SIGNED = signed, ALIGNMENT = size}, Int)
    end
    return int_cache[key]
end

Primitives.u8 =  Primitives._int(1, false)
Primitives.u16 = Primitives._int(2, false)
Primitives.u32 = Primitives._int(4, false)

Primitives.s8  = Primitives._int(1, true)
Primitives.s16 = Primitives._int(2, true)
Primitives.s32 = Primitives._int(4, true)

------------------
-- FxN
------------------

local FxN = {}
FxN.__index = FxN

function FxN:read(data, offset)
    local val = data:read(offset, self.SIZE)
    val = (self.SIGNED and Primitives.signed(val, self.SIZE * 8)) or val
    return val / self.ONE
end
function FxN:write(data, offset, val)
    val = math.floor(val * self.ONE + 0.5)
    data:write(offset, self.SIZE, val) -- Data:write already handles negatives.
end
function FxN.plain(val)
    return val
end

local fxn_cache = {}
function Primitives._fxn(size, one, signed)
    local key = tostring(size) .. ":" .. tostring(one) .. ":" .. tostring(signed)
    if not fxn_cache[key] then
        fxn_cache[key] = setmetatable({SIZE = size, ONE = one, SIGNED = signed, ALIGNMENT = size}, FxN)
    end
    return fxn_cache[key]
end

Primitives.fx32 = Primitives._fxn(4, 2 ^ 12, true)

------------------
-- BITFIELD
------------------

local Bitfield = {}
Bitfield.__index = Bitfield

function Bitfield:read(data, offset)
    local start_byte = math.floor(self.begin_offset / 8)

    offset = offset + start_byte
    local val = data:read(offset, self.SIZE)

    local start_bit = self.begin_offset - (8 * start_byte)
    local end_bit = self.end_offset - (8 * start_byte)

    val = val % (2 ^ end_bit)
    return bit.rshift(val, start_bit)
end
function Bitfield:write(data, offset, val)
    local start_byte = math.floor(self.begin_offset / 8)

    offset = offset + start_byte
    local old = data:read(offset, self.SIZE)

    local start_bit = self.begin_offset - (8 * start_byte)
    local end_bit = self.end_offset - (8 * start_byte)
    local width = end_bit - start_bit

    local mask = ((2 ^ width) - 1) * (2 ^ start_bit)
    local cleared = old - bit.band(old, mask)

    val = val % (2 ^ width)
    val = bit.lshift(val, start_bit)
    data:write(offset, self.SIZE, bit.bor(cleared, val))
end
function Bitfield.plain(val)
    return val
end

local bitfield_cache = {}
function Primitives.bits(start_bit, end_bit)
    end_bit = end_bit or start_bit + 1
    local key = start_bit + (1 / end_bit)
    if not bitfield_cache[key] then
        bitfield_cache[key] = setmetatable({
            begin_offset = start_bit, 
            end_offset = end_bit,
            SIZE = math.ceil(end_bit / 8) - math.floor(start_bit / 8),
            ALIGNMENT = 1
        }, Bitfield)
    end
    return bitfield_cache[key]
end

------------------
-- BOOL
------------------

local Bool = {}
Bool.__index = Bool

function Bool:read(data, offset)
    local val = data:read(offset, self.SIZE)
    return (val ~= 0)
end
function Bool:write(data, offset, val)
    if val then
        data:write(offset, self.SIZE, 1)
    else
        data:write(offset, self.SIZE, 0)
    end
end
function Bool.plain(val) -- val comes from Bool:read, so it will already be true or false.
    return val
end

function Primitives._bool(size)
    return setmetatable({SIZE = size, ALIGNMENT = size}, Bool)
end
Primitives.BOOL = Primitives._bool(4) -- rather disgustingly, the nitro architecture defines BOOL as equivalent to an int.

------------------
-- UNION
------------------

function Primitives.union(fields)
    fields.SIZE = 0
    fields.ALIGNMENT = 1
    for i = 1, #fields, 2 do
        local v = fields[i]
        if v.ALIGNMENT then
            v = {0x00, v}
            fields[i] = v
        end
        fields.ALIGNMENT = math.max(fields.ALIGNMENT, v[2].ALIGNMENT)
        fields.SIZE = math.max(fields.SIZE, v[1] + v[2].SIZE)
    end
    fields.SIZE = fields.ALIGNMENT * math.ceil(fields.SIZE / fields.ALIGNMENT)
    fields._UNION = true
    return fields
end

------------------
-- ARRAYS
-- Allows defining of arbitrary array types. 
-- Idea: Array:extend(n, type) is a class corresponding to an array of n entries, where each entry is of the specified type.
-- Then, Array:extend(n, type):new() creates an array that is n * size(type) bytes long, split into size(type) chunks.
-- Because of how metatables work, this is more space-efficient than having a single array class that every kind of array instantiates. 
-- Intuitively, two 4-u32 matrices can both point to the same metatable rather than each storing their own info.
------------------

local Array = DataClass:extend()

function Array:__index(key)
    local class = getmetatable(self)
    if type(key) == "number" then
        if not key or (type(key) == "number" and (key >= class.LENGTH or key < 0 or key % 1 ~= 0)) then
            Error("Invalid index for Array: %s", tostring(key))
        end
        local T = self.ENTRY_TYPE
        local off = key * T.SIZE
        local ret = T:read(self._data, off)
        if self._node and type(ret) == "table" then
            ret._node = self._node:offset(off)
        end
        return ret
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

function Array:plain()
    local plain = {}
    for i = 1, self.LENGTH do
        plain[i] = self.ENTRY_TYPE.plain(self[i - 1])
    end
    return plain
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
function Primitives.array(length, entry_type) 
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
        local off = key * self.COLS * T.SIZE
        local ret = Primitives.array(self.COLS, T):read(self._data, off)
        if self._node and type(ret) == "table" then
            ret._node = self._node:offset(off)
        end
        return ret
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
        return Primitives.array(self.COLS, T):write(rawget(self, "_data"), key * self.COLS * T.SIZE, val)
    end
    rawset(self, key, val)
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
function Primitives.matrix(rows, cols, entry_type)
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

    local ret = Primitives.matrix(mat1.ROWS, mat2.COLS, mat1.ENTRY_TYPE):new()
    for i = 0, mat1.ROWS - 1 do
        for j = 0, mat2.COLS - 1 do
            local val = mat1[i][0] * mat2[0][j]
            for k = 1, mat1.COLS - 1 do
                val = val + (mat1[i][k] * mat2[k][j])
            end
            ret[i][j] = val
        end
    end
    return ret
end

return Primitives
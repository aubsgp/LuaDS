local DataStructures = require("deps.LuaDS.DataStructures")
local Array = DataStructures.Array
local Matrix = DataStructures.Matrix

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
-- ARRAY / MATRIX
-- included for readability more than because anything novel has to happen here.
------------------

function Primitives.array(length, entry_type)
    return Array:extend(length, entry_type)
end

function Primitives.matrix(rows, cols, entry_type)
    return Matrix:extend(rows, cols, entry_type)
end

return Primitives
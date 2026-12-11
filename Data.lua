-- OOP wrapper for slurped in data processing. Allows definition of some basic functions and removes the need to handle 1-indexing math.

local Error = require("LuaDS.Error").Error
local Class = require("LuaDS.Class").Class
local MemNode = require("LuaDS.MemNode").MemNode

------------------
-- BYTES: Typically used for a snapshot of game data, but offers broad tools in general for byte-oriented data manipulation.
------------------

local Bytes = Data:extend()

function Bytes:init(bytes, start_addr, end_addr)
    if not bytes then
        Error("Bytes:new() requires bytes.")
    end
    start_addr = start_addr or 0
    end_addr = end_addr or #bytes
    if start_addr > end_addr or end_addr > #bytes then
        Error("Error in Bytes:new(): start=%d, end=%d, #bytes=%d", start_addr, end_addr, #bytes)
    end

    self.raw = bytes
    self.start_addr = start_addr
    self.end_addr = end_addr

    return self
end

function Bytes:blank(size)
    if not size then
        Error("Bytes:blank() requires a size.")
    end

    local t = {}
    for i = 1, size do
        t[i] = 0
    end
    return Bytes:new(t, 0, size)
end

function Bytes:slice(start_addr, end_addr)
    return self:new(self.raw, self.start_addr + start_addr, self.start_addr + end_addr)
end

function Bytes:read(addr, length)
    local ret = 0
    for i = length, 1, -1 do
        ret = ret * 0x100
        ret = ret + self.raw[self.start_addr + addr + i]
    end
    return ret
end
function Bytes:readbyterange(addr, length) -- Length is number of bytes. Returns a 1-indexed table of the bytes in the range. Included more for completeness than any actual utility.    if (addr + length > self.end_addr - self.start_addr) then
    local ret = {}
    for i = 1, length do
        ret[i] = self.raw[self.start_addr + addr + i]
    end
    return ret
end

function Bytes:write(addr, length, val)
    for i = 1, length do
        self.raw[self.start_addr + addr + i] = val % 0x100
        val = math.floor(val / 0x100)
    end
end
function Bytes:writebyterange(addr, byte_table)
    for i, val in ipairs(byte_table) do
        self.raw[self.start_addr + addr + i] = val
    end
end

function Bytes:copy()
    local t = {}
    for i = 0, self:len() - 1 do
        t[i + 1] = self:read(i, 1)
    end
    return Bytes:new(t)
end

------------------
-- WINDOW: Same functionality as Bytes, but interfaces directly with game memory.
------------------

local Window = Data:extend()

function Window:init(memnode, start_addr, end_addr)
    if not end_addr then
        if start_addr then
            end_addr = start_addr
            start_addr = 0
        else
            Error("Window:new() requires window bounds.")
        end
    end
    if start_addr < 0 or end_addr > 0x400000 then
        Error("Error in Window:new(): start=%d, end=%d", start_addr, end_addr)
    end

    if type(memnode) == "number" then
        memnode = MemNode:root(memnode)
    end

    self._node = memnode
    self.start_addr = start_addr
    self.end_addr = end_addr

    return self
end

function Window:slice(start_addr, end_addr)
    return self:new(self._node, self.start_addr + start_addr, self.start_addr + end_addr)
end

function Window:read(addr, length)
    return self._node:read(self.start_addr + addr, length)
end
function Window:readbyterange(addr, length) -- Length is number of bytes. Returns a 1-indexed table of the bytes in the range. Included more for completeness than any actual utility.    if (addr + length > self.end_addr - self.start_addr) then
    return self._node:readbyterange(self.start_addr + addr, length)
end

function Window:write(addr, length, val)
    self._node:write(self.start_addr + addr, length, val)
end
function Window:writebyterange(addr, bytes)
    self._node:writebyterange(self.start_addr + addr, bytes)
end

------------------
-- DATA: An abstraction of both Window and Bytes which allows accessors to remain agnostic about what they're accessing.
------------------

local Data = Class:extend()

function Data:len()
    return self.raw.end_addr - self.raw.start_addr
end

function Data:access_check(addr, length)
    if (addr < 0 or addr + length > self:len()) then
        Error("Out-of-context error in Data handling: addr=%d, length=%d, window size=%d", addr, length, self.end_addr - self.start_addr)
    end
end

function Data:init(raw)
    self.raw = raw
    return self
end

function Data:bytes(bytes, start_addr, end_addr)
    return self:new(Bytes:new(bytes, start_addr, end_addr))
end

function Data:window(memnode, start_addr, end_addr)
    return self:new(Window:new(memnode, start_addr, end_addr))
end

function Data:slice(start_addr, end_addr)
    if start_addr > end_addr or end_addr > self.end_addr - self.start_addr then
        Error("Error in Data:slice: start=%d, end=%d, window size=%d", start_addr, end_addr, self.end_addr - self.start_addr)
    end

    return self:new(self.raw:slice(start_addr, end_addr))
end

function Data:read(addr, length)
    self:access_check(addr, length)
    return self:read()
end
function Data:readbyterange(addr, length) -- Length is number of bytes. Returns a 1-indexed table of the bytes in the range. Included more for completeness than any actual utility.    if (addr + length > self.end_addr - self.start_addr) then
    if not addr and not length then
        addr = 0
        length = self.end_addr - self.start_addr
    end
    self:access_check(addr, length)

    return self.raw:readbyterange(addr, length)
end

function Data:write(addr, length, val)
    self:access_check(addr, length)
    return self.raw:write(addr, length, val)
end
function Data:writebyterange(addr, bytes)
    self:access_check(addr, #bytes)
    self.raw:writebyterange(addr, bytes)
end

function Data:write_to_memory(addr, write_start, write_end)
    write_start = write_start or 0
    write_end = write_end or self.end_addr - self.start_addr
    local length = write_end - write_start
    local length_dwords = math.floor(length/4)
    for i = 1, length_dwords do
        local offset = (i-1)*4
        memory.writedword(addr + offset, self:read(write_start + offset, 4))
    end
    for i = length_dwords*4, length - 1 do
        memory.writebyte(addr + i, self:read(write_start + i, 1))
    end
    return true
end

return {
    Data = Data,
    Bytes = Bytes,
    Window = Window,
}
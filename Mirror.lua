-- Parent class used to create classes that reflect game structs.
-- Basic anatomy: you extend this class to create a class for all mirrors of a given struct, e.g. a Pokemon class, or a Billboard class.
-- The extension has a static "dictionary" of addresses and sizes corresponding to each variable of the given class. These variables might also be Mirror classes.
-- When you instantiate the class, you pass in the raw data of the ingame struct from RAM. That is used to generate a Data instance corresponding to the given game instance we're mirroring.
-- The static dict serves as the blueprint for how we access and modify the mirror's variables. 
-- Ideally, we should be able to auto-generate the dict from a copy/paste of the class's definition, maybe via a python script? I'll think about it.

local Error = require("deps.LuaDS.Error").Error
local D = require("deps.LuaDS.Data")
local Bytes = D.Bytes
local Window = D.Window
local DataClass = require("deps.LuaDS.DataClass").DataClass
local MemNode = require("deps.LuaDS.MemNode").MemNode
local OrderedTable = require("deps.LuaDS.DataStructures").OrderedTable

-- Maybe TODO: create a "LightweightMirror" class which doesn't hold a Data snapshot, and instead directly interfaces with game memory? Mainly data snapshots are needed for encrypted or unchanging classes.
local Mirror = DataClass:extend()

function Mirror:__index(key)
    local class = getmetatable(self)
    local var_data = class._address_dict:_get(key)
    if var_data then
        local data = rawget(self, "_data")
        local ret = var_data[2]:read(data, var_data[1])
        if self._node and type(ret) == "table" then
            ret._node = self._node:offset(var_data[1])
        end
        return ret
    end
    return class[key]
end

function Mirror:__newindex(key, val)
    local class = getmetatable(self)
    local var_data = class._address_dict:_get(key)
    if var_data then
        local data = rawget(self, "_data")
        var_data[2]:write(data, var_data[1], val)
    else
        rawset(self, key, val)
    end
end

function Mirror:write_to_memory(addr, field)
    if type(addr) == "string" then
        field = addr
        addr = nil
    end

    if not addr then
        if not self._node then
            Error("Attempt to write to memory without an address.")
        end

        addr = self._node:get_address()
        if not addr then
            return false
        end
    end
    
    if not field then
        self._data:write_to_memory(addr)
        return true
    end

    local var_data = self._address_dict:_get(field)
    if not var_data then
        return false
    end

    local data = self._data:slice(var_data[1], var_data[1] + var_data[2].SIZE)
    data:write_to_memory(addr + var_data[1])
    return true
end

function Mirror:update_from_memory(addr, field)
    if type(addr) == "string" then
        field = addr
        addr = nil
    end
    if not addr then 
        if not self._node then
            Error("Cannot update without an address.")
        end

        addr = self._node:get_address()
        if not addr then
            return false
        end
    end

    local offset = 0
    local size = self.SIZE
    if field then
        local var_data = self._address_dict:_get(field)
        if not var_data then
            return false
        end

        offset = var_data[1]
        size = var_data[2].SIZE
    end

    local new_raw = memory.readbyterange(addr + offset, size)
    if not new_raw then
        return false
    end
    
    self._data:writebyterange(offset, new_raw)
    return true
end

function Mirror:plain()
    local plain = OrderedTable:new()
    for k, v in self._address_dict:_pairs() do
        plain[k] = v[2].plain(self[k])
    end
    return plain
end

function Mirror:offset_of(var) -- for readability.
    local var_data = self._address_dict:_get(var)
    if not var_data then
        return false
    end
    return self._address_dict:_get(var)[1]
end

function Mirror:node_of(var)
    if not self._node then
        return false
    end
    local off = self:offset_of(var)
    if not off then
        return false
    end
    return self._node:offset(off)
end

function Mirror:extend(ordered_dict)
    local NewClass = DataClass.extend(self)
    NewClass.__index = Mirror.__index

    if not ordered_dict or not ordered_dict:is_instance_of(OrderedTable) then
        Error("Attempted to create mirror class without associated ordered address dictionary.")
    end

    NewClass.SIZE = 0
    NewClass.ALIGNMENT = 1
    NewClass._address_dict = ordered_dict
    for k, v in ordered_dict:_pairs() do
        NewClass.ALIGNMENT = math.max(NewClass.ALIGNMENT, v[2].ALIGNMENT)
        NewClass.SIZE = math.max(NewClass.SIZE, v[1] + v[2].SIZE)
    end
    NewClass.SIZE = NewClass.ALIGNMENT * math.ceil(NewClass.SIZE / NewClass.ALIGNMENT)

    local reserved = {
        _data = true,
        _node = true,
        _address_dict = true,
        SIZE = true,
    }
    for k, _ in ordered_dict:_pairs() do
        assert(not reserved[k] and NewClass[k] == nil, "reserved field name: " .. k)
    end

    return NewClass
end

function Mirror:struct(fields)
    local offset = 0x00
    local dict = OrderedTable:new()
    local i = 1
    while i <= #fields do
        local v = fields[i]
        offset = v.ALIGNMENT * math.ceil(offset / v.ALIGNMENT)
        if v._UNION then
            for j = 1, #v, 2 do
                dict[v[j + 1]] = {offset + v[j][1], v[j][2]}
            end
            i = i + 1
        else
            dict[fields[i + 1]] = {offset, v}
            i = i + 2
        end
        offset = offset + v.SIZE
    end
    return self:extend(dict)
end

return {
    Mirror = Mirror,
}
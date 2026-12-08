-- Parent class used to create classes that reflect game structs.
-- Basic anatomy: you extend this class to create a class for all mirrors of a given struct, e.g. a Pokemon class, or a Billboard class.
-- The extension has a static "dictionary" of addresses and sizes corresponding to each variable of the given class. These variables might also be Mirror classes.
-- When you instantiate the class, you pass in the raw data of the ingame struct from RAM. That is used to generate a Data instance corresponding to the given game instance we're mirroring.
-- The static dict serves as the blueprint for how we access and modify the mirror's variables. 
-- Ideally, we should be able to auto-generate the dict from a copy/paste of the class's definition, maybe via a python script? I'll think about it.

local Error = require("deps.LuaDS.Error").Error
local Class = require("deps.LuaDS.Class").Class
local Data = require("deps.LuaDS.Data").Data
local OrderedTable = require("deps.LuaDS.DataStructures").OrderedTable

local Mirror = Class:extend()

function Mirror:write_to_memory(addr)
    if not addr then
        if not self._node then
            Error("Attempt to write to memory without an address.")
        end

        addr = self._node:get_address()
        if not addr then
            return false
        end
    end

    self._data:write_to_memory(addr)
    return true
end

function Mirror:read(data, offset)
    return self:new(data:slice(offset, offset + self.SIZE))
end

function Mirror:write(data, offset, val)
    data:writebyterange(offset, val._data:readbyterange(0, self.SIZE))
end

function Mirror:plain()
    local plain = OrderedTable:new()
    for k, v in self._address_dict:_pairs() do
        plain[k] = v[2].plain(self[k])
    end
    return plain
end

function Mirror:__index(key)
    local class = getmetatable(self)
    local var_data = class._address_dict:_get(key)
    if var_data then
        local data = rawget(self, "_data")
        return var_data[2]:read(data, var_data[1])
    else
        return class[key]
    end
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

function Mirror:init(data)
    if not data or not data.is_instance_of or not data:is_instance_of(Data) then
        Error("Attempted to instantiate mirror class without a data table.")
    end
    self._data = data
end

function Mirror:offset_of(var) -- for readability.
    return self._address_dict:_get(var)[1]
end

function Mirror:update(addr)
    if not addr then 
        if not self._node then
            Error("Cannot update without an address.")
        end

        addr = self._node:get_address()
        if not addr then
            return false
        end
    end

    -- Copy the data rather than copying the reference to preserve links to sub-data of class fields, if we happen to be using any.
    local new_raw = memory.readbyterange(addr, self.SIZE)
    if new_raw then
        self._data:writebyterange(0, new_raw)
    end
end

function Mirror:from_node(mem_node)
    local addr = mem_node:get_address()
    if not addr then
        return false
    end

    local instance = self:new(Data:new(memory.readbyterange(addr, self.SIZE)))
    if not instance then
        return false
    end

    instance._node = mem_node
    return instance
end

function Mirror:from_addr(addr)
    local instance = self:new(Data:new(memory.readbyterange(addr, self.SIZE)))
    return instance
end

function Mirror:extend(ordered_dict)
    local NewClass = Class.extend(self)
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
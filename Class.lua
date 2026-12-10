local Class = {}
Class.__index = Class

function Class:extend()
    local NewClass = {}
    NewClass._super = self

    -- First, copy over all metamethods directly. 
    -- These will not get recursively searched for, so they need to be in the class itself, for all instances to have access.
    for k, v in pairs(self) do
        if type(k) == "string" and k:find("^__") and type(v) == "function" then 
            NewClass[k] = v
        end
    end

    -- "When an instance of NewClass is missing something, check NewClass for it."
    NewClass.__index = NewClass
    
    -- "When NewClass itself is missing something, check the class we just extended for it."
    -- This is the line that lets NewClass inherit functions down the chain of metatables.
    return setmetatable(NewClass, {__index = self})
end

function Class:new(...)
    local instance = setmetatable({}, self)
    if instance.init and instance:init(...) == false then
        return nil
    end
    return instance
end

function Class:is_subclass_of(ancestor)
    local class = self

    while class do
        if class == ancestor then
            return true
        end
        class = rawget(class, "_super")
    end

    return false
end

function Class:is_instance_of(ancestor)
    local class = getmetatable(self)
    return class ~= nil and Class.is_subclass_of(class, ancestor)
end

function Class.deep_copy(orig, memo)
    if type(orig) ~= "table" then 
        return orig
    end

    memo = memo or {}
    if memo[orig] then 
        return memo[orig] 
    end

    local copy = {}
    memo[orig] = copy
    for k, v in pairs(orig) do
        copy[Class.deep_copy(k, memo)] = Class.deep_copy(v, memo)
    end
    
    return setmetatable(copy, getmetatable(orig))
end

function Class.deep_compare(a, b, memo)
    if a == b then 
        return true 
    end
    if type(a) ~= type(b) or type(a) ~= "table" or getmetatable(a) ~= getmetatable(b) then 
        return false 
    end

    memo = memo or {}
    if memo[a] == b then 
        return true 
    end
    memo[a] = b

    for k, v in pairs(a) do
        if not Class.deep_compare(v, b[k], memo) then 
            return false 
        end
    end
    for k, v in pairs(b) do
        if a[k] == nil then 
            return false 
        end
    end

    return true
end

return {
    Class = Class,
}
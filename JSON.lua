local OrderedTable = require("LuaDS.DataStructures").OrderedTable

local function stringify(raw)
    return '\"' .. tostring(raw):gsub('[%c"\\]', function(c)
        return string.format("\\u%04x", c:byte())
    end) .. '\"'
end

local JSON = {}

-- JSON-formatted string containing all accessible fields of the ordered or integer-indexed table. Minified by default.
function JSON.to_JSON(plain, indent)
    local indented = (indent and string.rep("    ", indent)) or ""
    local more_indented = (indent and (indented .. "    ")) or ""
    local colon = (indent and ": ") or ":"
    local newline = (indent and "\n") or ""
    indent = (indent and indent + 1) or indent

    local t = type(plain)
    if t == "number" and not (plain ~= plain or plain == math.huge or plain == -math.huge) then -- Don't print nan, inf, or -inf.
        return ((plain % 1 == 0) and string.format("%.0f", plain) or tostring(plain))

    elseif t == "boolean" then
        return tostring(plain)

    elseif t == "string" then
        return stringify(plain)

    elseif t == "table" then
        local lines = {}
        if plain.is_instance_of and plain:is_instance_of(OrderedTable) then
            for k, v in plain:_pairs() do
                lines[#lines + 1] = stringify(k) .. colon .. to_JSON(v, indent)
            end
            return "{" .. newline .. more_indented .. table.concat(lines, "," .. newline .. more_indented) .. newline .. indented .. "}"

        else
            for _, v in ipairs(plain) do
                lines[#lines + 1] = to_JSON(v, indent)
            end
            return "[" .. newline .. more_indented .. table.concat(lines, "," .. newline .. more_indented) .. newline .. indented .. "]"
        end

    else
        return "null"
    end
end

function JSON.to_table(json)
    
end

return JSON
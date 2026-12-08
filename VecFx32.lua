-- Coordinates as Fx32 (fixed point 32-bit) values. 1 bit for the sign, then 19 bits for the integer portion, then 12 decimal bits. Graphics coordinates use these in the game's engine.
-- Note that each tile is 16 (=2^4) pixels.
local Data = require("deps.LuaDS.Data").Data
local Mirror = require("deps.LuaDS.Mirror").Mirror
local Fx32 = require("deps.LuaDS.Primitives").Fx32

local VecFx32 = Mirror:struct({
    Fx32, "x",
    Fx32, "y",
    Fx32, "z",
})

function VecFx32:blank()
    return self:new(Data:blank(self.SIZE))
end

function VecFx32:to_pixels()
    return {
        self.x,
        self.y,
        self.z
    }
end
function VecFx32:from_pixels(pixels)
    local ret = self:blank()

    ret.x = pixels[1]
    ret.y = pixels[2]
    ret.z = pixels[3]

    return ret
end

function VecFx32:to_tiles()
    return {
        self.x / 16,
        self.y / 16,
        self.z / 16
    }
end
function VecFx32:from_tiles(tiles)
    return self:from_pixels({
        tiles[1] * 16,
        tiles[2] * 16,
        tiles[3] * 16
    })
end

VecFx32.plain = VecFx32.to_pixels

function VecFx32:from_dir(dir)
    if dir == 0 then -- North
        return self:from_tiles({0, 0, -1})
    elseif dir == 1 then -- South
        return self:from_tiles({0, 0, 1})
    elseif dir == 2 then -- West
        return self:from_tiles({-1, 0, 0})
    elseif dir == 3 then -- East
        return self:from_tiles({1, 0, 0})
    else
        return self:from_tiles({0, 0, 0})
    end
end

function VecFx32.__add(pos1, pos2)
    return VecFx32:from_pixels({pos1.x + pos2.x, pos1.y + pos2.y, pos1.z + pos2.z})
end

function VecFx32.__sub(pos1, pos2)
    return VecFx32:from_pixels({pos1.x - pos2.x, pos1.y - pos2.y, pos1.z - pos2.z})
end

function VecFx32.__mul(scalar, vec)
    if type(vec) == "number" then
        local temp = vec
        vec = scalar
        scalar = temp
    end
    return VecFx32:from_pixels({
        scalar * vec.x,
        scalar * vec.y,
        scalar * vec.z,
    })
end

function VecFx32.__div(scalar, vec)
    if type(vec) == "number" then
        local temp = vec
        vec = scalar
        scalar = temp
    end
    return vec * (1 / scalar)
end

return {
    VecFx32 = VecFx32,
}
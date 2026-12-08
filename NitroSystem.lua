-- https://github.com/ntrtwl/NitroSystem/blob/main/include/nnsys/g3d/kernel.h

local Mirror = require("deps.LuaDS.Mirror").Mirror
local T = require("deps.LuaDS.Primitives")
local u8, u16, u32, s8, s16, s32, bool, array, bit, union = T.u8, T.u16, T.u32, T.s8, T.s16, T.s32, T.bool, T._array, T._bits, T._union
local ptr = u32
local int = s32

local NNSG3dRenderObj = Mirror:struct({
    u32, "flag",
    ptr, "resMdl",
    ptr, "anmMat",
    ptr, "funcBlendMat",
    ptr, "anmJnt",
    ptr, "funcBlendJnt",
    ptr, "anmVis",
    ptr, "funcBlendVis",
    ptr, "cbFunc",
    u8, "cbCmd",
    u8, "cbTiming",
    u16, "dummy_",
    ptr, "cbInitFunc",
    ptr, "ptrUser",
    ptr, "ptrUserSbc",
    ptr, "recJntAnm",
    ptr, "recMatAnm",
    array(2, u32), "hintMatAnmExists",
    array(2, u32), "hintJntAnmExists",
    array(2, u32), "hintVisAnmExists",
})

return {
    NNSG3dRenderObj = NNSG3dRenderObj
}
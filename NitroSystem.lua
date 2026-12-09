

local Mirror = require("deps.LuaDS.Mirror").Mirror
local VecFx32 = require("deps.LuaDS.VecFx32").VecFx32
local T = require("deps.LuaDS.Primitives")
local u8, u16, u32, s8, s16, s32, fx32, BOOL, array, matrix, bits, union = T.u8, T.u16, T.u32, T.s8, T.s16, T.s32, T.fx32, T.BOOL, T.array, T.matrix, T.bits, T.union
local ptr = u32
local int = s32

-- https://github.com/ntrtwl/NitroSystem/blob/main/include/nnsys/g3d/kernel.h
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

--https://github.com/ntrtwl/NitroSystem/blob/main/include/nnsys/g3d/glbstate.h
local NNSG3dGlb = Mirror:struct({
    u32, "cmd0",
    u32, "mtxmode_proj",
    matrix(4, 4, fx32), "projMtx",
    u32, "mtxmode_posvec",
    matrix(4, 3, fx32), "cameraMtx", -- man, fuck row vector multiplication, all my homies prefer column vectors frfr
    u32, "cmd1",
    array(4, u32), "lightVec",
    u32, "cmd2",
    u32, "prmMatColor0",
    u32, "prmMatColor1",
    u32, "prmPolygonAttr",
    u32, "prmViewPort",
    u32, "cmd3",
    array(4, u32), "lightColor",
    u32, "cmd4",
    matrix(3, 3, fx32), "prmBaseRot",
    VecFx32, "prmBaseTrans",
    VecFx32, "prmBaseScale",
    u32, "prmTexImageParam",
    u32, "flag",
    matrix(4, 3, fx32), "invCameraMtx",
    matrix(4, 3, fx32), "srtCameraMtx",
    matrix(4, 3, fx32), "invSrtCameraMtx",
    matrix(4, 3, fx32), "invBaseMtx",
    matrix(4, 4, fx32), "invProjMtx",
    matrix(4, 4, fx32), "invCameraProjMtx",
    VecFx32, "camPos",
    VecFx32, "camUp",
    VecFx32, "camTarget",
})

function NNSG3dGlb:compute_clip_mat()
    -- We first have to "pad" the camera matrix, as it maps P^3 -> R^3, and we really prefer it to map to P^3 so we can compose with the proj matrix.
    local cam_mat = matrix(4, 4, fx32):new()
    for i = 0, 3 do
        for j = 0, 2 do
            cam_mat[i][j] = self.cameraMtx[i][j]
        end
    end
    cam_mat[3][3] = 1
    -- Now we can condense both steps into one to save a few cycles.
    self.clip_mat = cam_mat * self.projMtx
end

function NNSG3dGlb:global_to_screen(coords) -- assume coords are given as a VecFx32.
    local coords_arr = array(4, fx32):new()
    coords_arr[0] = coords.x
    coords_arr[1] = coords.y
    coords_arr[2] = coords.z
    coords_arr[3] = 1

    local coords_mat = matrix(1, 4, fx32):new()
    coords_mat[0] = coords_arr

    local clip_vec_mat = coords_mat * self.clip_mat
    local clip_vec = clip_vec_mat[0]

    if clip_vec[3] <= 0 then
        return false
    end

    local x = clip_vec[0] / clip_vec[3]
    local y = clip_vec[1] / clip_vec[3]
    return {x, y}
end

return {
    NNSG3dRenderObj = NNSG3dRenderObj,
    NNSG3dGlb = NNSG3dGlb,
}


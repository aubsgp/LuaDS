local Class = require("deps.LuaDS.Class")

local ROM = Class:extend()

function ROM:init(rom_addr)
    self.rom = io.open(rom_addr, "rb")
end

function ROM:readbyte(addr)
    if addr then
        self.rom:seek("set", addr)
    end
    return string.byte(self.rom:read(1))
end

function ROM:readbyterange(addr, length)
    if addr then
        self.rom:seek("set", addr)
    end
    local bytestring = self.rom:read(length)
    return {string.byte(bytestring, 1, #bytestring)}
end

function ROM:readword(addr)
    if addr then
        self.rom:seek("set", addr)
    end
    local bytestring = self.rom:read(2)
    return string.byte(bytestring, 1) + string.byte(bytestring, 2)*0x100
end

function ROM:readwordrange(addr, length)
    if addr then
        self.rom:seek("set", addr)
    end
    local bytestring = self.rom:read(2 * length)
    local words = {}
    for i = 1, length do
        local index = (i - 1) * 2
        words[i] = string.byte(bytestring, index + 1) + string.byte(bytestring, index + 2) * 0x100
    end
    return words
end

function ROM:readdword(addr)
    if addr then
        self.rom:seek("set", addr)
    end
    local bytestring = self.rom:read(4)
    return string.byte(bytestring, 1) + string.byte(bytestring, 2)*0x100 + string.byte(bytestring, 3)*0x10000 + string.byte(bytestring, 4)*0x1000000
end

function ROM:readdwordrange(addr, length)
    if addr then
        self.rom:seek("set", addr)
    end
    local bytestring = self.rom:read(4 * length)
    local dwords = {}
    for i = 1, length do
        local index = (i - 1) * 4
        dwords[i] = string.byte(bytestring, index + 1) + string.byte(bytestring, index + 2)*0x100 + string.byte(bytestring, index + 3)*0x10000 + string.byte(bytestring, index + 4)*0x1000000
    end
    return dwords
end

ROM.FNTAddr = ROM.readdword(0x40)
ROM.FATAddr = ROM.readdword(0x48)

function ROM:seek_entry(addr, name)
    local metadata
    local count = 0

    repeat
        metadata = ROM.readbyte(addr)
        addr = addr + 1
        local length = secretary.band(metadata, 0x7f)
        local is_folder = secretary.band(metadata, 0x80) ~= 0

        local entry_name = self.rom:read(length)
        if entry_name == name then
            return count
        end

        addr = addr + length + (is_folder and 2 or 0)
        count = count + (is_folder and 0 or 1)
    until metadata == 0
end

function ROM:get_file_addr(path)
    local segments = string.gmatch(path, "[^/]+")
    local dirAddr
    local count
    local ID = 0
    for segment in segments do
        dirAddr = ROM.FNTAddr + (ID * 0x08)
        local foldersOffset = ROM.readword(dirAddr)
        count = ROM.seek_entry(ROM.FNTAddr + foldersOffset, segment)
        ID = secretary.band(ROM.readword(), 0x0fff)
    end
    local FAT_ID = ROM.readword(dirAddr + 0x04) + count
    return ROM.readdword(ROM.FATAddr + (FAT_ID * 0x08))
end

function ROM:get_narc_entry(narc_addr, entry)
    local entryStartOffset = ROM.readdword(narc_addr + 0x1c + (entry * 0x08))
    local entryEndOffset = ROM.readdword(narc_addr + 0x1c + (entry * 0x08) + 4)
    local BTAFLength = ROM.readdword(narc_addr + 0x14)
    local BTNFLength = ROM.readdword(narc_addr + BTAFLength + 0x14)
    local filesAddr = narc_addr + 0x10 + BTAFLength + BTNFLength + 0x08
    return setmetatable(ROM.readbyterange(filesAddr + entryStartOffset, (entryEndOffset - entryStartOffset)), Data)
end

return {
    ROM = ROM
}
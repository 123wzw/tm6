local ffi = require("ffi")
local jit = jit or {}

local _cdef_defined = false
local function safe_cdef(code)
    if _cdef_defined then return end
    local ok, err = pcall(ffi.cdef, code)
    if not ok then
        if not tostring(err):find("typedef") and not tostring(err):find("redefine") then
            error(err)
        end
    end
    _cdef_defined = true
end

safe_cdef[[
typedef int sf_count_t;

typedef struct {
    sf_count_t frames;
    int samplerate;
    int channels;
    int format;
    int sections;
    int seekable;
} SF_INFO;

typedef struct SNDFILE_tag SNDFILE;

SNDFILE* sf_open(const char* path, int mode, SF_INFO* sfinfo);
int sf_close(SNDFILE* sndfile);
sf_count_t sf_read_float(SNDFILE* sndfile, float* ptr, sf_count_t items);
sf_count_t sf_read_short(SNDFILE* sndfile, short* ptr, sf_count_t items);
sf_count_t sf_write_float(SNDFILE* sndfile, const float* ptr, sf_count_t items);
sf_count_t sf_seek(SNDFILE* sndfile, sf_count_t frames, int whence);
const char* sf_strerror(SNDFILE* sndfile);
int sf_command(SNDFILE* sndfile, int command, void* data, int datasize);
]]

local Sndfile = {}
Sndfile.__index = Sndfile

local function getPlatformLibDir()
    local os_name = jit.os or (love and love.system.getOS and love.system.getOS()) or "Windows"
    if os_name == "Windows" or os_name == "OS" then
        return "lib/win/"
    elseif os_name == "Linux" then
        return "lib/linux/"
    elseif os_name == "OS X" then
        return "lib/osx/"
    end
    return "lib/win/"
end

local function tryLoadLibrary(names)
    local platformDir = getPlatformLibDir()
    local searchPaths = {}

    for _, name in ipairs(names) do
        table.insert(searchPaths, platformDir .. name)
    end

    if love and love.filesystem then
        local saveDir = love.filesystem.getSaveDirectory()
        for _, name in ipairs(names) do
            table.insert(searchPaths, saveDir .. "/" .. platformDir .. name)
        end
        for _, name in ipairs(names) do
            table.insert(searchPaths, saveDir .. "/" .. name)
        end
    end

    local exeDir = ""
    if love and love.filesystem then
        local mainPath = love.filesystem.getSourceBaseDirectory and love.filesystem.getSourceBaseDirectory() or ""
        if mainPath ~= "" then
            for _, name in ipairs(names) do
                table.insert(searchPaths, mainPath .. "/" .. platformDir .. name)
            end
            for _, name in ipairs(names) do
                table.insert(searchPaths, mainPath .. "/" .. name)
            end
        end
    end

    for _, name in ipairs(names) do
        table.insert(searchPaths, name)
    end

    for _, path in ipairs(searchPaths) do
        local ok, lib = pcall(ffi.load, path)
        if ok then return lib end
    end

    return nil
end

local lib = tryLoadLibrary({
    "libsndfile-1.dll",
    "libsndfile.so.1",
    "libsndfile.1.dylib",
    "sndfile.dll",
    "sndfile.so",
    "sndfile.dylib",
})

Sndfile.lib = lib
Sndfile.available = lib ~= nil

local SFM_READ = 0x10
local SF_SEEK_SET = 0
local SF_SEEK_CUR = 1
local SF_SEEK_END = 2

function Sndfile.open(filepath, mode)
    if not lib then return nil, "libsndfile not found (place libsndfile-1.dll in lib/win/)" end

    local sfinfo = ffi.new("SF_INFO")
    sfinfo.frames = 0
    sfinfo.samplerate = 0
    sfinfo.channels = 0
    sfinfo.format = 0
    sfinfo.sections = 0
    sfinfo.seekable = 0

    local sndfile = lib.sf_open(filepath, mode or SFM_READ, sfinfo)
    if sndfile == nil then
        local err = lib.sf_strerror(nil)
        return nil, ffi.string(err)
    end

    local info = {
        frames = tonumber(sfinfo.frames),
        samplerate = tonumber(sfinfo.samplerate),
        channels = tonumber(sfinfo.channels),
        format = tonumber(sfinfo.format),
        sections = tonumber(sfinfo.sections),
        seekable = tonumber(sfinfo.seekable) ~= 0
    }

    return setmetatable({
        handle = sndfile,
        info = info
    }, Sndfile), info
end

function Sndfile:readFloat(numItems)
    if not self.handle then return nil, "file not open" end
    local buf = ffi.new("float[?]", numItems)
    local read = lib.sf_read_float(self.handle, buf, numItems)
    local result = {}
    for i = 0, read - 1 do
        result[i + 1] = tonumber(buf[i])
    end
    return result, read
end

function Sndfile:readAllFloat()
    if not self.handle then return nil, "file not open" end
    local total = self.info.frames * self.info.channels
    return self:readFloat(total)
end

function Sndfile:seek(frames, whence)
    if not self.handle then return -1 end
    return tonumber(lib.sf_seek(self.handle, frames, whence or SF_SEEK_SET))
end

function Sndfile:close()
    if self.handle then
        lib.sf_close(self.handle)
        self.handle = nil
    end
end

function Sndfile:__gc()
    self:close()
end

function Sndfile.isAvailable()
    return Sndfile.available
end

return Sndfile

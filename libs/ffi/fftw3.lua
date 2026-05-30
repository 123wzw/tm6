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
typedef double fftw_complex[2];

typedef void* fftw_plan;

void* fftw_malloc(size_t n);
void fftw_free(void* p);

fftw_plan fftw_plan_dft_r2c_1d(int n, double* in_data, fftw_complex* out_data, unsigned flags);
fftw_plan fftw_plan_dft_c2r_1d(int n, fftw_complex* in_data, double* out_data, unsigned flags);
fftw_plan fftw_plan_dft_r2c_2d(int nx, int ny, double* in_data, fftw_complex* out_data, unsigned flags);
fftw_plan fftw_plan_dft_c2r_2d(int nx, int ny, fftw_complex* in_data, double* out_data, unsigned flags);

void fftw_execute(fftw_plan plan);
void fftw_execute_dft_r2c(fftw_plan plan, double* in_data, fftw_complex* out_data);
void fftw_execute_dft_c2r(fftw_plan plan, fftw_complex* in_data, double* out_data);

void fftw_destroy_plan(fftw_plan plan);
void fftw_cleanup(void);
void fftw_set_timelimit(double seconds);
void fftw_forget_wisdom(void);
void fftw_cleanup_threads(void);
]]

local FFTW = {}
FFTW.__index = FFTW

local FFTW_ESTIMATE = 64
local FFTW_MEASURE = 0
local FFTW_PATIENT = 32
local FFTW_EXHAUSTIVE = 8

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
    "libfftw3-3.dll",
    "libfftw3.so.3",
    "libfftw3.3.dylib",
    "fftw3.dll",
    "fftw3.so",
    "fftw3.dylib",
})

FFTW.lib = lib
FFTW.available = lib ~= nil

local planCache = {}

function FFTW.planR2C1D(n, flags)
    if not lib then return nil, "FFTW3 not found (place libfftw3-3.dll in lib/win/)" end
    local cacheKey = "r2c_1d_" .. n .. "_" .. (flags or FFTW_ESTIMATE)
    if planCache[cacheKey] then return planCache[cacheKey] end

    local inputBuf = lib.fftw_malloc(n * ffi.sizeof("double"))
    local outputBuf = lib.fftw_malloc((math.floor(n / 2) + 1) * ffi.sizeof("fftw_complex"))

    if inputBuf == nil or outputBuf == nil then
        if inputBuf ~= nil then lib.fftw_free(inputBuf) end
        if outputBuf ~= nil then lib.fftw_free(outputBuf) end
        return nil, "FFTW malloc failed"
    end

    local input = ffi.cast("double*", inputBuf)
    local output = ffi.cast("fftw_complex*", outputBuf)

    local plan = lib.fftw_plan_dft_r2c_1d(n, input, output, flags or FFTW_ESTIMATE)

    if plan == nil then
        lib.fftw_free(inputBuf)
        lib.fftw_free(outputBuf)
        return nil, "failed to create FFTW plan"
    end

    local planObj = {
        plan = plan,
        input = input,
        output = output,
        inputBuf = inputBuf,
        outputBuf = outputBuf,
        n = n,
        outputSize = math.floor(n / 2) + 1
    }

    planCache[cacheKey] = planObj
    return planObj
end

function FFTW.executeR2C(planObj, inputData)
    if not planObj or not planObj.plan then return nil end

    for i = 0, planObj.n - 1 do
        planObj.input[i] = inputData[i + 1] or 0
    end

    lib.fftw_execute(planObj)

    local result = {}
    for i = 0, planObj.outputSize - 1 do
        local re = tonumber(planObj.output[i][0])
        local im = tonumber(planObj.output[i][1])
        result[i + 1] = {
            magnitude = math.sqrt(re * re + im * im) / planObj.n,
            phase = math.atan2(im, re),
            real = re,
            imag = im
        }
    end
    return result
end

function FFTW.executeR2CMagnitudes(planObj, inputData)
    if not planObj or not planObj.plan then return nil end

    for i = 0, planObj.n - 1 do
        planObj.input[i] = inputData[i + 1] or 0
    end

    lib.fftw_execute(planObj)

    local result = {}
    local norm = 1.0 / planObj.n
    for i = 0, planObj.outputSize - 1 do
        local re = tonumber(planObj.output[i][0])
        local im = tonumber(planObj.output[i][1])
        result[i + 1] = math.sqrt(re * re + im * im) * norm
    end
    return result
end

function FFTW.destroyPlan(planObj)
    if planObj and planObj.plan then
        lib.fftw_destroy_plan(planObj.plan)
        lib.fftw_free(planObj.inputBuf)
        lib.fftw_free(planObj.outputBuf)
        planObj.plan = nil
    end
end

function FFTW.cleanup()
    for key, planObj in pairs(planCache) do
        FFTW.destroyPlan(planObj)
        planCache[key] = nil
    end
    if lib then
        pcall(lib.fftw_cleanup)
    end
end

function FFTW.isAvailable()
    return FFTW.available
end

function FFTW.hannWindow(n)
    local window = {}
    for i = 1, n do
        window[i] = 0.5 * (1 - math.cos(2 * math.pi * (i - 1) / (n - 1)))
    end
    return window
end

function FFTW.hammingWindow(n)
    local window = {}
    for i = 1, n do
        window[i] = 0.54 - 0.46 * math.cos(2 * math.pi * (i - 1) / (n - 1))
    end
    return window
end

function FFTW.blackmanWindow(n)
    local window = {}
    for i = 1, n do
        window[i] = 0.42 - 0.5 * math.cos(2 * math.pi * (i - 1) / (n - 1))
                         + 0.08 * math.cos(4 * math.pi * (i - 1) / (n - 1))
    end
    return window
end

return FFTW

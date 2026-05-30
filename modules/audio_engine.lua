local Sndfile = require("libs.ffi.sndfile")
local FFTW = require("libs.ffi.fftw3")

local AudioEngine = {}
AudioEngine.__index = AudioEngine

local FFT_SIZE = 2048
local HOP_SIZE = 512
local SAMPLE_RATE = 44100

local BAND_LOW_MAX = 300
local BAND_MID_MAX = 2000
local BAND_HIGH_MAX = SAMPLE_RATE / 2

function AudioEngine:new()
    local o = setmetatable({}, self)
    o.loaded = false
    o.filepath = nil
    o.sampleRate = SAMPLE_RATE
    o.channels = 1
    o.duration = 0
    o.totalFrames = 0
    o.rawSamples = nil
    o.monoSamples = nil
    o.waveformData = nil
    o.spectrogram = nil
    o.fftPlan = nil
    o.fftSize = FFT_SIZE
    o.hopSize = HOP_SIZE
    o.windowFunc = nil
    o.loveSource = nil
    o.isPlaying = false
    o.playbackPosition = 0
    o.spectrumCache = {}
    o.smoothingFactor = 0.85
    o.smoothedParams = {
        terrainHeight = 0,
        vegetationDensity = 0,
        enemyFrequency = 0,
        bassEnergy = 0,
        midEnergy = 0,
        highEnergy = 0,
        spectralCentroid = 0,
        rms = 0
    }
    return o
end

function AudioEngine:init()
    self.windowFunc = FFTW.hannWindow(self.fftSize)
    if FFTW.isAvailable() then
        self.fftPlan = FFTW.planR2C1D(self.fftSize, 64)
    end
end

function AudioEngine:loadFile(filepath)
    self.filepath = filepath

    if Sndfile.isAvailable() then
        return self:loadViaSndfile(filepath)
    else
        return self:loadViaLove(filepath)
    end
end

function AudioEngine:loadViaSndfile(filepath)
    local sf, info = Sndfile.open(filepath, 0x10)
    if not sf then
        return false, "Cannot open audio file: " .. (info or "unknown error")
    end

    self.sampleRate = info.samplerate
    self.channels = info.channels
    self.totalFrames = info.frames
    self.duration = info.frames / info.samplerate

    local samples, count = sf:readAllFloat()
    sf:close()

    if not samples or count == 0 then
        return false, "No audio data read"
    end

    self.rawSamples = samples
    self:extractMono(samples, count, info.channels)
    self:generateWaveformPreview()
    self:computeSpectrogram()
    self:detectOnsets()
    self:createLoveSource()
    self.loaded = true
    return true
end

function AudioEngine:loadViaLove(filepath)
    local ok, source = pcall(love.audio.newSource, filepath, "stream")
    if not ok or not source then
        return false, "Cannot load audio via LÖVE: " .. tostring(source)
    end

    self.loveSource = source
    self.duration = source:getDuration("seconds")
    self.sampleRate = SAMPLE_RATE
    self.channels = 2
    self.totalFrames = math.floor(self.duration * self.sampleRate)
    self:generateSyntheticWaveform()
    self:computeSpectrogramFromLove()
    self.loaded = true
    return true
end

function AudioEngine:extractMono(samples, count, channels)
    self.monoSamples = {}
    local numFrames = count / channels
    for i = 1, numFrames do
        local sum = 0
        for c = 0, channels - 1 do
            sum = sum + samples[(i - 1) * channels + c + 1]
        end
        self.monoSamples[i] = sum / channels
    end
end

function AudioEngine:generateWaveformPreview()
    if not self.monoSamples then return end
    local targetPoints = math.min(2000, #self.monoSamples)
    local samplesPerPoint = math.floor(#self.monoSamples / targetPoints)

    self.waveformData = { peaks = {}, rms = {}, duration = self.duration }
    for i = 1, targetPoints do
        local startIdx = (i - 1) * samplesPerPoint + 1
        local endIdx = math.min(startIdx + samplesPerPoint - 1, #self.monoSamples)

        local peak = 0
        local rmsSum = 0
        local count = 0
        for j = startIdx, endIdx do
            local v = math.abs(self.monoSamples[j] or 0)
            if v > peak then peak = v end
            rmsSum = rmsSum + v * v
            count = count + 1
        end

        table.insert(self.waveformData.peaks, peak)
        table.insert(self.waveformData.rms, count > 0 and math.sqrt(rmsSum / count) or 0)
    end
end

function AudioEngine:generateSyntheticWaveform()
    self.waveformData = { peaks = {}, rms = {}, duration = self.duration }
    local points = 2000
    for i = 1, points do
        local t = i / points
        table.insert(self.waveformData.peaks, 0.5 * math.sin(t * math.pi))
        table.insert(self.waveformData.rms, 0.25 * math.sin(t * math.pi))
    end
end

function AudioEngine:computeSpectrogram()
    if not self.monoSamples or not self.fftPlan then
        self.spectrogram = {}
        return
    end

    self.spectrogram = {}
    local numFrames = #self.monoSamples
    local numWindows = math.floor((numFrames - self.fftSize) / self.hopSize) + 1

    for w = 1, numWindows do
        local startSample = (w - 1) * self.hopSize
        local windowData = {}
        for i = 1, self.fftSize do
            local idx = startSample + i
            local sample = (idx <= numFrames) and self.monoSamples[idx] or 0
            windowData[i] = sample * (self.windowFunc[i] or 1)
        end

        local spectrum = FFTW.executeR2CMagnitudes(self.fftPlan, windowData)
        if spectrum then
            table.insert(self.spectrogram, spectrum)
        end
    end
end

function AudioEngine:computeSpectrogramFromLove()
    self.spectrogram = {}
    if not self.fftPlan then return end

    local numWindows = math.floor(self.duration / (self.hopSize / self.sampleRate))
    for w = 1, math.min(numWindows, 500) do
        local spectrum = {}
        for i = 1, self.fftSize / 2 + 1 do
            local freq = (i - 1) * self.sampleRate / self.fftSize
            local base = 0.1 * math.exp(-freq / 4000)
            table.insert(spectrum, base * (0.5 + 0.5 * math.sin(w * 0.1 + i * 0.01)))
        end
        table.insert(self.spectrogram, spectrum)
    end
end

function AudioEngine:detectOnsets()
    if not self.spectrogram or #self.spectrogram < 3 then
        self.onsets = { times = {}, strengths = {} }
        return
    end

    local energyDiff = {}
    local spectralFlux = {}
    local hopTime = self.hopSize / self.sampleRate

    for i = 2, #self.spectrogram do
        local prev = self.spectrogram[i - 1]
        local curr = self.spectrogram[i]
        local energyDelta = 0
        local flux = 0

        for j = 1, math.min(#prev, #curr) do
            local diff = curr[j] - prev[j]
            flux = flux + math.max(0, diff)
            energyDelta = energyDelta + diff * diff
        end

        table.insert(energyDiff, energyDelta)
        table.insert(spectralFlux, flux)
    end

    local normEnergyDiff = self:normalizeOnsetCurve(energyDiff)
    local normFlux = self:normalizeOnsetCurve(spectralFlux)

    local combined = {}
    for i = 1, math.min(#normEnergyDiff, #normFlux) do
        table.insert(combined, normEnergyDiff[i] * 0.4 + normFlux[i] * 0.6)
    end

    local smoothed = self:smoothOnsetCurve(combined, 3)
    local threshold = self:computeThreshold(smoothed, 7, 0.8)

    self.onsets = { times = {}, strengths = {}, curve = smoothed, threshold = threshold }

    for i = 2, #smoothed - 1 do
        if smoothed[i] > threshold[i] and
           smoothed[i] > smoothed[i - 1] and
           smoothed[i] > smoothed[i + 1] then
            table.insert(self.onsets.times, (i + 1) * hopTime)
            table.insert(self.onsets.strengths, smoothed[i])
        end
    end
end

function AudioEngine:normalizeOnsetCurve(curve)
    local maxVal = 0
    for _, v in ipairs(curve) do
        if v > maxVal then maxVal = v end
    end
    local result = {}
    if maxVal > 0 then
        for _, v in ipairs(curve) do
            table.insert(result, v / maxVal)
        end
    end
    return result
end

function AudioEngine:smoothOnsetCurve(curve, kernelSize)
    local result = {}
    local half = math.floor(kernelSize / 2)
    for i = 1, #curve do
        local sum = 0
        local count = 0
        for j = -half, half do
            local idx = i + j
            if idx >= 1 and idx <= #curve then
                sum = sum + curve[idx]
                count = count + 1
            end
        end
        table.insert(result, sum / count)
    end
    return result
end

function AudioEngine:computeThreshold(curve, windowSize, thresholdMult)
    local result = {}
    local half = math.floor(windowSize / 2)
    for i = 1, #curve do
        local sum = 0
        local count = 0
        for j = -half, half do
            local idx = i + j
            if idx >= 1 and idx <= #curve then
                sum = sum + curve[idx]
                count = count + 1
            end
        end
        local mean = sum / count
        table.insert(result, mean * thresholdMult)
    end
    return result
end

function AudioEngine:getOnsetStrengthAtTime(time)
    if not self.onsets or not self.onsets.curve then
        return 0
    end

    local hopTime = self.hopSize / self.sampleRate
    local windowIdx = math.floor(time / hopTime) + 1
    windowIdx = math.max(1, math.min(windowIdx, #self.onsets.curve))

    return self.onsets.curve[windowIdx] or 0
end

function AudioEngine:getRecentOnset(time, windowSec)
    if not self.onsets or not self.onsets.times or #self.onsets.times == 0 then
        return 0, 0
    end

    windowSec = windowSec or 0.5
    local strength = 0
    local nearestTime = math.huge

    for i, t in ipairs(self.onsets.times) do
        local diff = math.abs(t - time)
        if diff < windowSec then
            if diff < nearestTime then
                nearestTime = diff
                strength = self.onsets.strengths[i]
            end
        end
    end

    return strength, nearestTime
end

function AudioEngine:createLoveSource()
    if self.loveSource then
        self.loveSource:stop()
    end

    if self.filepath then
        local ok, source = pcall(love.audio.newSource, self.filepath, "stream")
        if ok then
            self.loveSource = source
        end
    end
end

function AudioEngine:getSpectrumAtTime(time)
    if not self.spectrogram or #self.spectrogram == 0 then
        return { low = 0, mid = 0, high = 0, centroid = 0, rms = 0, full = {} }
    end

    local windowIndex = math.floor(time * self.sampleRate / self.hopSize) + 1
    windowIndex = math.max(1, math.min(windowIndex, #self.spectrogram))

    local spectrum = self.spectrogram[windowIndex]
    if not spectrum then
        return { low = 0, mid = 0, high = 0, centroid = 0, rms = 0, full = {} }
    end

    local lowEnergy, midEnergy, highEnergy = 0, 0, 0
    local lowCount, midCount, highCount = 0, 0, 0
    local centroidNum, centroidDen = 0, 0
    local rmsSum = 0

    for i, mag in ipairs(spectrum) do
        local freq = (i - 1) * self.sampleRate / self.fftSize
        local magSq = mag * mag
        rmsSum = rmsSum + magSq
        centroidNum = centroidNum + freq * mag
        centroidDen = centroidDen + mag

        if freq < BAND_LOW_MAX then
            lowEnergy = lowEnergy + magSq
            lowCount = lowCount + 1
        elseif freq < BAND_MID_MAX then
            midEnergy = midEnergy + magSq
            midCount = midCount + 1
        elseif freq < BAND_HIGH_MAX then
            highEnergy = highEnergy + magSq
            highCount = highCount + 1
        end
    end

    local sf = self.smoothingFactor
    self.smoothedParams.lowEnergy = sf * self.smoothedParams.lowEnergy + (1 - sf) * math.sqrt(lowEnergy / math.max(1, lowCount))
    self.smoothedParams.midEnergy = sf * self.smoothedParams.midEnergy + (1 - sf) * math.sqrt(midEnergy / math.max(1, midCount))
    self.smoothedParams.highEnergy = sf * self.smoothedParams.highEnergy + (1 - sf) * math.sqrt(highEnergy / math.max(1, highCount))
    self.smoothedParams.spectralCentroid = sf * self.smoothedParams.spectralCentroid + (1 - sf) * (centroidDen > 0 and centroidNum / centroidDen or 0)
    self.smoothedParams.rms = sf * self.smoothedParams.rms + (1 - sf) * math.sqrt(rmsSum / #spectrum)

    return {
        low = self.smoothedParams.lowEnergy,
        mid = self.smoothedParams.midEnergy,
        high = self.smoothedParams.highEnergy,
        centroid = self.smoothedParams.spectralCentroid,
        rms = self.smoothedParams.rms,
        full = spectrum,
        windowIndex = windowIndex
    }
end

function AudioEngine:mapSpectrumToParams(spectrumData)
    if not spectrumData then
        return { terrainHeight = 0, vegetationDensity = 0, enemyFrequency = 0 }
    end

    local lowNorm = math.min(1, spectrumData.low * 5)
    local midNorm = math.min(1, spectrumData.mid * 8)
    local highNorm = math.min(1, spectrumData.high * 15)

    return {
        terrainHeight = lowNorm,
        vegetationDensity = midNorm,
        enemyFrequency = highNorm,
        bassEnergy = lowNorm,
        midEnergy = midNorm,
        highEnergy = highNorm,
        spectralCentroid = spectrumData.centroid,
        rms = spectrumData.rms,
        colorShift = spectrumData.centroid / (self.sampleRate / 2),
        timeWarp = spectrumData.rms * 2
    }
end

function AudioEngine:play()
    if self.loveSource then
        self.loveSource:play()
        self.isPlaying = true
    end
end

function AudioEngine:pause()
    if self.loveSource then
        self.loveSource:pause()
        self.isPlaying = false
    end
end

function AudioEngine:stop()
    if self.loveSource then
        self.loveSource:stop()
    end
    self.isPlaying = false
    self.playbackPosition = 0
end

function AudioEngine:seek(time)
    if self.loveSource then
        self.loveSource:seek(time, "seconds")
    end
    self.playbackPosition = time
end

function AudioEngine:getDuration()
    return self.duration
end

function AudioEngine:getPlaybackTime()
    if self.loveSource and self.isPlaying then
        local ok, pos = pcall(function()
            return self.loveSource:tell("seconds")
        end)
        if ok and type(pos) == "number" and pos >= 0 then
            self.playbackPosition = pos
            self._nativeSyncTimer = 0
            self._nativeLastKnownTime = pos
            return pos
        else
            self._nativeSyncTimer = (self._nativeSyncTimer or 0) + (love and love.timer and love.timer.getDelta() or 0)
            return math.max(0, (self._nativeLastKnownTime or self.playbackPosition or 0) + self._nativeSyncTimer)
        end
    end
    return self.playbackPosition or 0
end

function AudioEngine:update(dt)
    if self.isPlaying then
        local actualTime = self:getPlaybackTime()
        self.playbackPosition = actualTime
    end
end

function AudioEngine:getWaveformData()
    return self.waveformData
end

function AudioEngine:getSpectrogram()
    return self.spectrogram
end

function AudioEngine:isLoaded()
    return self.loaded
end

function AudioEngine:getFrequencyBins(numBins)
    if not self.spectrogram or #self.spectrogram == 0 then
        local empty = {}
        for i = 1, numBins or 32 do table.insert(empty, 0) end
        return empty
    end

    local numBins = numBins or 32
    local spectrum = self.spectrogram[#self.spectrogram] or {}
    local bins = {}
    local spectrumLen = #spectrum
    local binSize = math.floor(spectrumLen / numBins)

    for b = 1, numBins do
        local sum = 0
        local count = 0
        for i = (b - 1) * binSize + 1, math.min(b * binSize, spectrumLen) do
            sum = sum + (spectrum[i] or 0)
            count = count + 1
        end
        table.insert(bins, count > 0 and sum / count or 0)
    end

    return bins
end

function AudioEngine:destroy()
    self:stop()
    if self.fftPlan then
        FFTW.destroyPlan(self.fftPlan)
        self.fftPlan = nil
    end
    FFTW.cleanup()
end

return AudioEngine

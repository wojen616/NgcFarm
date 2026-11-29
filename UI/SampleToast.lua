local addon, ns = ...
-- 2.15: sample notice. While recording a custom farm, a short notice at the top of the screen
-- when the farm's sample reaches a higher grade (Poor -> Bronze -> Silver -> Gold; the grades,
-- icons and thresholds of Recorder.GRADES: kills AND recorded minutes both needed).
-- Recorder.CheckGrade decides when (a real step up of the recording, after a kill or by recorded
-- time); this file only shows it. One frame, created on first use and reused; it never takes the
-- mouse, is anchored to the screen (not to any window) and moves nothing else. Its animation runs
-- only while it is visible: fade in FADE_IN s, hold HOLD s, fade out FADE_OUT s, then hidden.
-- A second step up while it is visible updates the same frame (no stacking). No sound.
-- Option: NgcFarmDB.sampleToast (on unless false).
local T = {FADE_IN = .2, HOLD = 3, FADE_OUT = .8, WIDTH = 300, HEIGHT = 88, TOP = -32}
ns.SampleToast = T

local MEDIA = 'Interface\\AddOns\\' .. (addon or 'NgcFarm') .. '\\Media\\'
local GOLD = {.85, .63, .42}
local WHITE = 'Interface\\Buttons\\WHITE8X8'

local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end

function T.Enabled() return type(NgcFarmDB) ~= 'table' or NgcFarmDB.sampleToast ~= false end

-- Texts of the notice for a grade reached with kills and recorded seconds. The thresholds and
-- the current values are on separate lines; both conditions are met when this is shown.
function T.Texts(grade, kills, seconds)
    local minutes = math.floor((seconds or 0) / 60)
    return {
        header = 'SAMPLE',
        title = grade.name,
        icon = MEDIA .. 'grade_' .. grade.key .. '.tga',
        now = string.format('Now:  %d kills  •  %d min recorded', kills or 0, minutes),
        need = string.format('%s needs %d+ kills and %d+ min', grade.name, grade.kills, grade.minutes),
    }
end

-- Alpha at t seconds after the notice appeared; nil when it is over.
function T.AlphaAt(t)
    if t < T.FADE_IN then return t / T.FADE_IN end
    t = t - T.FADE_IN
    if t <= T.HOLD then return 1 end
    t = t - T.HOLD
    if t < T.FADE_OUT then return 1 - t / T.FADE_OUT end
    return nil
end

function T:Frame()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'NgcFarmSampleToast', UIParent, 'BackdropTemplate')
    f:SetSize(T.WIDTH, T.HEIGHT)
    f:SetPoint('TOP', UIParent, 'TOP', 0, T.TOP)
    try(f, 'SetFrameStrata', 'HIGH'); try(f, 'SetClampedToScreen', true)
    try(f, 'EnableMouse', false)                                    -- clicks go through
    try(f, 'SetBackdrop', {bgFile = WHITE, edgeFile = WHITE, edgeSize = 1})
    try(f, 'SetBackdropColor', .055, .055, .06, .94)
    try(f, 'SetBackdropBorderColor', .22, .22, .24, 1)
    if type(f.CreateTexture) == 'function' then
        local bar = f:CreateTexture(nil, 'ARTWORK'); bar:SetPoint('TOPLEFT', 1, -1); bar:SetSize(T.WIDTH - 2, 2)
        try(bar, 'SetColorTexture', GOLD[1], GOLD[2], GOLD[3], 1)
        f.icon = f:CreateTexture(nil, 'ARTWORK'); f.icon:SetSize(22, 22); f.icon:SetPoint('TOPLEFT', 14, -28)
    end
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local function text(size, x, y, r, g, b)
        local fs = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        fs:SetPoint('TOPLEFT', x, y); fs:SetWidth(T.WIDTH - x - 14); fs:SetJustifyH('LEFT')
        try(fs, 'SetFont', font, size); try(fs, 'SetTextColor', r, g, b); try(fs, 'SetWordWrap', false)
        return fs
    end
    f.header = text(10, 14, -10, .58, .58, .6)
    f.title = text(16, 42, -31, .95, .95, .95)
    f.now = text(11, 14, -56, .92, .92, .92)
    f.need = text(10, 14, -71, .58, .58, .6)
    f:SetScript('OnHide', function(self) self:SetScript('OnUpdate', nil) end)
    f:Hide()
    self.frame = f
    return f
end

local function step(f, dt)
    f.t = (f.t or 0) + (dt or 0)
    local a = T.AlphaAt(f.t)
    if not a then T:Hide() return end
    try(f, 'SetAlpha', a)
end

-- Show the notice for a grade reached (kills, recorded seconds). Visible already: the same
-- frame shows the new grade and stays for the full time again.
function T:Show(grade, kills, seconds)
    if not T.Enabled() or type(grade) ~= 'table' or not grade.key then return false end
    local f = self:Frame()
    local t = T.Texts(grade, kills, seconds)
    f.header:SetText(t.header); f.title:SetText(t.title); f.now:SetText(t.now); f.need:SetText(t.need)
    if f.icon then try(f.icon, 'SetTexture', t.icon) end
    f.grade = grade
    if f:IsShown() then
        f.t = math.min(f.t or 0, T.FADE_IN)     -- keep fading in, or back to fully visible
    else
        f.t = 0
        try(f, 'SetAlpha', 0)
        f:Show()
    end
    f:SetScript('OnUpdate', step)
    return true
end

-- Hide at once (and stop the animation).
function T:Hide()
    local f = self.frame
    if not f then return end
    f:SetScript('OnUpdate', nil)
    f.t = nil
    f:Hide()
end

function T:IsShown() return self.frame ~= nil and self.frame:IsShown() and true or false end

-- Options switch: off hides the current notice at once and the next ones; grades are followed
-- as before, and turning it on again shows nothing from the past.
function T:SetEnabled(on)
    if type(NgcFarmDB) == 'table' then NgcFarmDB.sampleToast = on and true or false end
    if not on then self:Hide() end
end

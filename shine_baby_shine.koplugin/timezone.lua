local Timezone = {}

local month_days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local weekday_offsets = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }

local function isLeapYear(year)
    return year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
end

local function daysInMonth(year, month)
    if month == 2 and isLeapYear(year) then return 29 end
    return month_days[month]
end

-- 0 = Sunday, 1 = Monday, ... 6 = Saturday.
local function weekday(year, month, day)
    if month < 3 then year = year - 1 end
    return (year + math.floor(year / 4) - math.floor(year / 100)
        + math.floor(year / 400) + weekday_offsets[month] + day) % 7
end

local function lastSunday(year, month)
    local last_day = daysInMonth(year, month)
    return last_day - weekday(year, month, last_day)
end

local function dateNumber(date)
    return date.year * 10000 + date.month * 100 + date.day
end

function Timezone.isLeapYear(year)
    return isLeapYear(year)
end

function Timezone.daysInMonth(year, month)
    return daysInMonth(year, month)
end

function Timezone.lastSunday(year, month)
    return lastSunday(year, month)
end

function Timezone.offsetForDate(timezone, date)
    timezone = timezone or {}
    if timezone.mode ~= "eu" then
        return tonumber(timezone.offset_minutes) or 0
    end

    local start = date.year * 10000 + 300 + lastSunday(date.year, 3)
    local finish = date.year * 10000 + 1000 + lastSunday(date.year, 10)
    local today = dateNumber(date)
    if today >= start and today < finish then
        return tonumber(timezone.daylight_offset_minutes)
            or (tonumber(timezone.standard_offset_minutes) or 0) + 60
    end
    return tonumber(timezone.standard_offset_minutes) or 0
end

return Timezone

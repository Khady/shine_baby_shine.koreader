local Format = {}

local function rounded(value)
    if value >= 0 then return math.floor(value + 0.5) end
    return math.ceil(value - 0.5)
end

function Format.time(minutes)
    if minutes == nil then return "--:--" end
    local total = rounded(minutes) % 1440
    if total < 0 then total = total + 1440 end
    return string.format("%02d:%02d", math.floor(total / 60), total % 60)
end

function Format.duration(minutes)
    if minutes == nil then return "--" end
    local total = math.max(0, rounded(minutes))
    local hours, mins = math.floor(total / 60), total % 60
    if hours == 0 then return string.format("%dm", mins) end
    return string.format("%dh %02dm", hours, mins)
end

function Format.offset(minutes)
    local total = rounded(minutes)
    local sign = total < 0 and "-" or "+"
    total = math.abs(total)
    local hours, mins = math.floor(total / 60), total % 60
    if hours == 0 then return string.format("%s %dm", sign, mins) end
    if mins == 0 then return string.format("%s %dh", sign, hours) end
    return string.format("%s %dh %02dm", sign, hours, mins)
end

function Format.date(date)
    return string.format("%04d-%02d-%02d", date.year, date.month, date.day)
end

return Format

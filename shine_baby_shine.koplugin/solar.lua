-- Pure NOAA/Meeus-style solar calculations. Longitude is positive east and
-- utc_offset_minutes is the amount added to UTC to obtain local civil time.
local Solar = {}

local rad = math.pi / 180
local deg = 180 / math.pi

local function sinDeg(value) return math.sin(value * rad) end
local function cosDeg(value) return math.cos(value * rad) end
local function tanDeg(value) return math.tan(value * rad) end
local function asinDeg(value) return math.asin(value) * deg end
local function acosDeg(value) return math.acos(value) * deg end

local function normalizeDegrees(value)
    value = value % 360
    if value < 0 then value = value + 360 end
    return value
end

local function normalizeMinutes(value)
    value = value % 1440
    if value < 0 then value = value + 1440 end
    return value
end

local function julianDay(date)
    local year, month = date.year, date.month
    if month <= 2 then
        year = year - 1
        month = month + 12
    end
    local a = math.floor(year / 100)
    local b = 2 - a + math.floor(a / 4)
    return math.floor(365.25 * (year + 4716))
        + math.floor(30.6001 * (month + 1))
        + date.day + b - 1524.5
end

local function parameters(jd)
    local t = (jd - 2451545.0) / 36525
    local l0 = normalizeDegrees(280.46646 + t * (36000.76983 + 0.0003032 * t))
    local anomaly = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    local eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    local equation_center = sinDeg(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t))
        + sinDeg(2 * anomaly) * (0.019993 - 0.000101 * t)
        + sinDeg(3 * anomaly) * 0.000289
    local true_longitude = l0 + equation_center
    local omega = 125.04 - 1934.136 * t
    local apparent_longitude = true_longitude - 0.00569 - 0.00478 * sinDeg(omega)
    local mean_obliquity = 23 + (26 + (21.448 - t * (46.815
        + t * (0.00059 - t * 0.001813))) / 60) / 60
    local obliquity = mean_obliquity + 0.00256 * cosDeg(omega)
    local declination = asinDeg(sinDeg(obliquity) * sinDeg(apparent_longitude))

    local y = tanDeg(obliquity / 2)
    y = y * y
    local eq = y * sinDeg(2 * l0)
        - 2 * eccentricity * sinDeg(anomaly)
        + 4 * eccentricity * y * sinDeg(anomaly) * cosDeg(2 * l0)
        - 0.5 * y * y * sinDeg(4 * l0)
        - 1.25 * eccentricity * eccentricity * sinDeg(2 * anomaly)
    local equation_of_time = 4 * deg * eq

    return equation_of_time, declination
end

local function hourAngle(latitude, declination)
    local denominator = cosDeg(latitude) * cosDeg(declination)
    if math.abs(denominator) < 1e-12 then return nil, "polar" end
    local argument = cosDeg(90.833) / denominator - tanDeg(latitude) * tanDeg(declination)
    if argument > 1 then return nil, "polar_night" end
    if argument < -1 then return nil, "polar_day" end
    return acosDeg(argument), nil
end

local function eventUtc(jd, latitude, longitude, sunrise)
    local equation_of_time, declination = parameters(jd + 0.5)
    local angle, polar_state = hourAngle(latitude, declination)
    if not angle then return nil, polar_state end
    local signed_angle = sunrise and angle or -angle
    local minutes = 720 - 4 * (longitude + signed_angle) - equation_of_time

    -- One refinement using the estimated UTC event time.
    equation_of_time, declination = parameters(jd + minutes / 1440)
    angle, polar_state = hourAngle(latitude, declination)
    if not angle then return nil, polar_state end
    signed_angle = sunrise and angle or -angle
    return 720 - 4 * (longitude + signed_angle) - equation_of_time, nil
end

function Solar.julianDay(date)
    return julianDay(date)
end

function Solar.calculate(date, latitude, longitude, utc_offset_minutes)
    assert(type(date) == "table", "date is required")
    latitude = assert(tonumber(latitude), "latitude is required")
    longitude = assert(tonumber(longitude), "longitude is required")
    utc_offset_minutes = assert(tonumber(utc_offset_minutes), "UTC offset is required")

    local jd = julianDay(date)
    local noon_utc_guess = 720 - 4 * longitude
    local equation_of_time = parameters(jd + noon_utc_guess / 1440)
    local solar_noon_utc = 720 - 4 * longitude - equation_of_time
    equation_of_time = parameters(jd + solar_noon_utc / 1440)
    solar_noon_utc = 720 - 4 * longitude - equation_of_time

    local sunrise_utc, sunrise_polar = eventUtc(jd, latitude, longitude, true)
    local sunset_utc, sunset_polar = eventUtc(jd, latitude, longitude, false)
    local polar_state = sunrise_polar or sunset_polar

    -- Evaluate equation of time at local civil noon for a stable daily offset.
    local noon_local_as_utc = 720 - utc_offset_minutes
    local noon_equation = parameters(jd + noon_local_as_utc / 1440)
    local offset = noon_equation + 4 * longitude - utc_offset_minutes

    local day_length
    if sunrise_utc and sunset_utc then
        day_length = sunset_utc - sunrise_utc
        if day_length < 0 then day_length = day_length + 1440 end
    end

    return {
        sunrise_minutes = sunrise_utc and normalizeMinutes(sunrise_utc + utc_offset_minutes) or nil,
        solar_noon_minutes = normalizeMinutes(solar_noon_utc + utc_offset_minutes),
        sunset_minutes = sunset_utc and normalizeMinutes(sunset_utc + utc_offset_minutes) or nil,
        solar_offset_minutes = offset,
        equation_of_time_minutes = noon_equation,
        day_length_minutes = day_length,
        polar_state = polar_state,
    }
end

return Solar

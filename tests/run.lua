package.path = "./shine_baby_shine.koplugin/?.lua;" .. package.path

local Format = require("format")
local Bmp = require("bmp")
local Settings = require("settings")
local Solar = require("solar")
local Timezone = require("timezone")

local passed = 0

local function test(name, callback)
    local ok, err = pcall(callback)
    if not ok then
        io.stderr:write("not ok - " .. name .. ": " .. tostring(err) .. "\n")
        os.exit(1)
    end
    passed = passed + 1
    io.write("ok - " .. name .. "\n")
end

local function equal(actual, expected)
    assert(actual == expected,
        string.format("expected %s, got %s", tostring(expected), tostring(actual)))
end

local function near(actual, expected, tolerance)
    assert(math.abs(actual - expected) <= tolerance,
        string.format("expected %.2f ± %.2f, got %.2f", expected, tolerance, actual))
end

local function little16(value)
    return string.char(value % 256, math.floor(value / 256) % 256)
end

local function little32(value)
    return string.char(
        value % 256,
        math.floor(value / 256) % 256,
        math.floor(value / 65536) % 256,
        math.floor(value / 16777216) % 256)
end

test("BMP header inspection", function()
    local header = "BM" .. little32(779318) .. string.rep("\0", 4)
        .. little32(1078) .. little32(40) .. little32(758) .. little32(1024)
        .. little16(1) .. little16(8) .. little32(0) .. string.rep("\0", 20)
    local info = assert(Bmp.inspectBytes(header))
    equal(info.width, 758)
    equal(info.height, 1024)
    equal(info.bits_per_pixel, 8)
    equal(info.compression, 0)
    local invalid = Bmp.inspectBytes("not a bitmap")
    equal(invalid, nil)
end)

test("calendar helpers and EU DST boundaries", function()
    equal(Timezone.isLeapYear(2000), true)
    equal(Timezone.isLeapYear(2100), false)
    equal(Timezone.lastSunday(2026, 3), 29)
    equal(Timezone.lastSunday(2026, 10), 25)
    local zone = {
        mode = "eu",
        standard_offset_minutes = 60,
        daylight_offset_minutes = 120,
    }
    equal(Timezone.offsetForDate(zone, { year = 2026, month = 3, day = 28 }), 60)
    equal(Timezone.offsetForDate(zone, { year = 2026, month = 3, day = 29 }), 120)
    equal(Timezone.offsetForDate(zone, { year = 2026, month = 10, day = 24 }), 120)
    equal(Timezone.offsetForDate(zone, { year = 2026, month = 10, day = 25 }), 60)
end)

test("formatting rounds and wraps", function()
    equal(Format.time(1439.6), "00:00")
    equal(Format.time(-1), "23:59")
    equal(Format.duration(754), "12h 34m")
    equal(Format.offset(-108), "- 1h 48m")
    equal(Format.offset(0), "+ 0m")
    equal(Format.date({ year = 2026, month = 8, day = 7 }), "2026-08-07")
end)

test("Singapore solstice values", function()
    local result = Solar.calculate(
        { year = 2026, month = 6, day = 21 }, 1.3521, 103.8198, 480)
    near(result.sunrise_minutes, 6 * 60 + 59, 8)
    near(result.sunset_minutes, 19 * 60 + 11, 8)
    near(result.solar_noon_minutes, 13 * 60 + 5, 8)
    near(result.solar_offset_minutes, -66, 8)
end)

test("Paris summer and winter values", function()
    local summer = Solar.calculate(
        { year = 2026, month = 6, day = 21 }, 48.8566, 2.3522, 120)
    near(summer.sunrise_minutes, 5 * 60 + 46, 8)
    near(summer.sunset_minutes, 21 * 60 + 58, 8)
    near(summer.solar_noon_minutes, 13 * 60 + 52, 8)
    near(summer.solar_offset_minutes, -112, 8)

    local winter = Solar.calculate(
        { year = 2026, month = 12, day = 21 }, 48.8566, 2.3522, 60)
    near(winter.sunrise_minutes, 8 * 60 + 43, 8)
    near(winter.sunset_minutes, 16 * 60 + 56, 8)
end)

test("polar day and night", function()
    local summer = Solar.calculate(
        { year = 2026, month = 6, day = 21 }, 69.6492, 18.9553, 120)
    equal(summer.polar_state, "polar_day")
    equal(summer.sunrise_minutes, nil)
    equal(summer.sunset_minutes, nil)

    local winter = Solar.calculate(
        { year = 2026, month = 12, day = 21 }, 69.6492, 18.9553, 60)
    equal(winter.polar_state, "polar_night")
end)

test("daily results are deterministic", function()
    local date = { year = 2026, month = 8, day = 17 }
    local first = Solar.calculate(date, -33.8688, 151.2093, 600)
    local second = Solar.calculate(date, -33.8688, 151.2093, 600)
    equal(first.sunrise_minutes, second.sunrise_minutes)
    equal(first.sunset_minutes, second.sunset_minutes)
    equal(first.solar_offset_minutes, second.solar_offset_minutes)
end)

test("settings defaults, migration, and validation", function()
    local defaults = Settings.load(nil)
    equal(defaults.enabled, false)
    equal(#defaults.cities, 2)
    assert(Settings.validate(defaults))

    local migrated = Settings.load({ enabled = true, layout = {} })
    equal(migrated.enabled, true)
    equal(migrated.layout.show_solar_noon, true)
    equal(migrated.layout.show_day_length, true)

    migrated.cities[1].latitude = 91
    local ok = Settings.validate(migrated)
    equal(ok, nil)

    local missing_offset = Settings.defaults()
    missing_offset.cities[1].timezone.offset_minutes = nil
    equal(Settings.validate(missing_offset), nil)
end)

io.write(string.format("1..%d\n", passed))

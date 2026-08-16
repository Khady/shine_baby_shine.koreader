local Settings = {}

Settings.SCHEMA_VERSION = 1
Settings.MAX_CITIES = 7

local function copy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local result = {}
    seen[value] = result
    for key, item in pairs(value) do result[copy(key, seen)] = copy(item, seen) end
    return result
end

local defaults = {
    schema_version = Settings.SCHEMA_VERSION,
    enabled = false,
    cities = {
        {
            id = "singapore",
            name = "Singapore",
            latitude = 1.3521,
            longitude = 103.8198,
            timezone = { mode = "fixed", offset_minutes = 480 },
        },
        {
            id = "paris",
            name = "Paris",
            latitude = 48.8566,
            longitude = 2.3522,
            timezone = {
                mode = "eu",
                standard_offset_minutes = 60,
                daylight_offset_minutes = 120,
            },
        },
    },
    targets = {
        lock_portrait = true,
        default_cover = false,
        legacy_bookcover = false,
    },
    layout = {
        show_solar_noon = true,
        show_day_length = true,
    },
}

function Settings.defaults()
    return copy(defaults)
end

function Settings.load(raw)
    local result = copy(defaults)
    if type(raw) ~= "table" then return result end
    for key, value in pairs(raw) do result[key] = copy(value) end
    if type(result.cities) ~= "table" then result.cities = {} end
    if type(result.targets) ~= "table" then result.targets = copy(defaults.targets) end
    if type(result.layout) ~= "table" then result.layout = copy(defaults.layout) end
    for key, value in pairs(defaults.targets) do
        if result.targets[key] == nil then result.targets[key] = value end
    end
    for key, value in pairs(defaults.layout) do
        if result.layout[key] == nil then result.layout[key] = value end
    end
    result.schema_version = Settings.SCHEMA_VERSION
    return result
end

function Settings.newCity(index)
    return {
        id = string.format("city-%d-%d", os.time(), index or 1),
        name = "New city",
        latitude = 0,
        longitude = 0,
        timezone = { mode = "fixed", offset_minutes = 0 },
    }
end

function Settings.validateCity(city)
    if type(city) ~= "table" then return nil, "City is not a table" end
    local name = type(city.name) == "string" and city.name:match("^%s*(.-)%s*$") or ""
    if name == "" then return nil, "City name is empty" end
    local latitude, longitude = tonumber(city.latitude), tonumber(city.longitude)
    if not latitude or latitude < -90 or latitude > 90 then return nil, name .. ": invalid latitude" end
    if not longitude or longitude < -180 or longitude > 180 then return nil, name .. ": invalid longitude" end
    local timezone = city.timezone
    if type(timezone) ~= "table" then return nil, name .. ": timezone is missing" end
    local offsets
    if timezone.mode == "eu" then
        offsets = {
            { "standard", timezone.standard_offset_minutes },
            { "daylight", timezone.daylight_offset_minutes },
        }
    elseif timezone.mode == "fixed" then
        offsets = { { "fixed", timezone.offset_minutes } }
    else
        return nil, name .. ": timezone mode must be fixed or eu"
    end
    for _, entry in ipairs(offsets) do
        local value = tonumber(entry[2])
        if not value or value < -840 or value > 840 then
            return nil, name .. ": invalid " .. entry[1] .. " UTC offset"
        end
    end
    return true
end

function Settings.validate(settings)
    if type(settings.cities) ~= "table" or #settings.cities == 0 then return nil, "No cities configured" end
    if #settings.cities > Settings.MAX_CITIES then
        return nil, string.format("At most %d cities fit on the screen", Settings.MAX_CITIES)
    end
    for _, city in ipairs(settings.cities) do
        local ok, err = Settings.validateCity(city)
        if not ok then return nil, err end
    end
    return true
end

return Settings

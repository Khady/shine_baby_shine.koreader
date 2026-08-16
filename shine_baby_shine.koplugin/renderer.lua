local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local RenderText = require("ui/rendertext")
local util = require("util")

local Renderer = {}

local function face(name, size, leading)
    local font = Font:getFace(name, size)
    local metrics = RenderText:sizeUtf8Text(0, math.huge, font, "Ãjgqp|", true)
    local result = {
        face = font,
        ascent = metrics.y_top,
        descent = metrics.y_bottom,
    }
    result.height = result.ascent + result.descent
    result.line_height = math.ceil(result.height * (leading or 1.2))
    return result
end

local function width(font, text, bold)
    return RenderText:sizeUtf8Text(0, math.huge, font.face, text, true, bold).x
end

local function draw(bb, font, x, y, text, color, bold)
    RenderText:renderUtf8Text(bb, x, y + font.ascent, font.face, text, true, bold, color)
end

local function center(bb, font, y, text, color, bold, canvas_width)
    draw(bb, font, math.floor((canvas_width - width(font, text, bold)) / 2), y, text, color, bold)
end

local function truncate(font, text, max_width, bold)
    if width(font, text, bold) <= max_width then return text end
    local chars = util.splitToChars(text)
    while #chars > 0 do
        table.remove(chars)
        local candidate = table.concat(chars) .. "…"
        if width(font, candidate, bold) <= max_width then return candidate end
    end
    return "…"
end

function Renderer.build(model, screen_width, screen_height)
    assert(type(model) == "table", "render model is required")
    local cities = model.cities or {}
    if #cities == 0 then error("No cities configured") end

    local w, h = screen_width, screen_height
    if w > h then w, h = h, w end
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)

    local margin = math.floor(w * 0.055)
    local content_width = w - 2 * margin
    local header_height = math.floor(h * 0.14)
    local footer_height = math.floor(h * 0.045)
    local available = h - header_height - footer_height - margin
    local block_height = math.floor(available / #cities)
    if block_height < 104 then
        bb:free()
        error("Too many cities to render legibly")
    end

    local scale = math.min(1, block_height / 155)
    local fonts = {
        brand = face("tfont", math.floor(27 * scale + 0.5), 1.1),
        date = face("infont", math.floor(15 * scale + 0.5), 1.1),
        city = face("tfont", math.floor(24 * scale + 0.5), 1.1),
        event = face("infont", math.floor(19 * scale + 0.5), 1.15),
        detail = face("infont", math.floor(14 * scale + 0.5), 1.15),
        footer = face("infont", math.floor(11 * scale + 0.5), 1.1),
    }

    center(bb, fonts.brand, margin, "SHINE, BABY, SHINE", Blitbuffer.COLOR_BLACK, false, w)
    center(bb, fonts.date, margin + fonts.brand.line_height + 6,
        model.date_text, Blitbuffer.Color8(0x55), false, w)
    local rule_y = header_height - 10
    bb:paintRect(margin, rule_y, content_width, 2, Blitbuffer.COLOR_BLACK)

    local y = header_height
    for index, city in ipairs(cities) do
        local city_name = truncate(fonts.city, city.name, content_width, false)
        draw(bb, fonts.city, margin, y + 8, city_name, Blitbuffer.COLOR_BLACK, false)

        local rise_set
        if city.polar_state == "polar_day" then
            rise_set = "SUN ABOVE HORIZON ALL DAY"
        elseif city.polar_state == "polar_night" then
            rise_set = "SUN BELOW HORIZON ALL DAY"
        else
            rise_set = string.format("SUNRISE %s     SUNSET %s", city.sunrise, city.sunset)
        end
        draw(bb, fonts.event, margin, y + 8 + fonts.city.line_height,
            rise_set, Blitbuffer.COLOR_BLACK, false)

        local offset_text = "SOLAR TIME = CIVIL TIME " .. city.solar_offset
        draw(bb, fonts.detail, margin, y + 8 + fonts.city.line_height + fonts.event.line_height,
            offset_text, Blitbuffer.Color8(0x44), false)

        local extras = {}
        if model.show_solar_noon then table.insert(extras, "SOLAR NOON " .. city.solar_noon) end
        if model.show_day_length and city.day_length then table.insert(extras, "DAY " .. city.day_length) end
        if #extras > 0 then
            draw(bb, fonts.detail, margin,
                y + 8 + fonts.city.line_height + fonts.event.line_height + fonts.detail.line_height,
                table.concat(extras, "     "), Blitbuffer.Color8(0x66), false)
        end

        y = y + block_height
        if index < #cities then
            bb:paintRect(margin, y - 7, content_width, 1, Blitbuffer.Color8(0xBB))
        end
    end

    local footer = "DAILY VALUES · DEVICE CALENDAR DATE"
    center(bb, fonts.footer, h - footer_height,
        footer, Blitbuffer.Color8(0x77), false, w)
    return bb
end

return Renderer

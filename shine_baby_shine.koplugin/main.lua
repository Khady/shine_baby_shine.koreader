local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Format = require("format")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Notification = require("ui/widget/notification")
local Outputs = require("outputs")
local Renderer = require("renderer")
local Settings = require("settings")
local Solar = require("solar")
local Timezone = require("timezone")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local _ = require("gettext")
local T = require("ffi/util").template

local Screen = Device.screen
local SETTINGS_KEY = "shine_baby_shine"

-- Plugin instances are recreated when moving between KOReader's file manager
-- and reader. This guard deliberately makes startup generation process-wide.
local startup_attempted = false

local ShineBabyShine = WidgetContainer:extend{
    name = "shine_baby_shine",
    is_doc_only = false,
}

local function deviceDate()
    local now = os.date("*t")
    return { year = now.year, month = now.month, day = now.day }
end

local function enabledTargetCount(targets)
    local count = 0
    for _, enabled in pairs(targets or {}) do
        if enabled then count = count + 1 end
    end
    return count
end

function ShineBabyShine:init()
    self.settings = Settings.load(G_reader_settings:readSetting(SETTINGS_KEY))
    self.ui.menu:registerToMainMenu(self)

    -- This is the only automatic generation hook. nextTick avoids adding work
    -- to plugin discovery and does not register any timer or resume callback.
    if not startup_attempted then
        startup_attempted = true
        UIManager:nextTick(function()
            if self.settings.enabled then self:writeNow(false) end
        end)
    end
end

function ShineBabyShine:saveSettings()
    G_reader_settings:saveSetting(SETTINGS_KEY, self.settings)
end

function ShineBabyShine:updateMenu(touchmenu_instance)
    self:saveSettings()
    if touchmenu_instance then touchmenu_instance:updateItems() end
end

function ShineBabyShine:buildModel()
    local ok, err = Settings.validate(self.settings)
    if not ok then error(err) end

    local date = deviceDate()
    local model = {
        date_text = Format.date(date),
        cities = {},
        show_solar_noon = self.settings.layout.show_solar_noon,
        show_day_length = self.settings.layout.show_day_length,
    }
    for _, city in ipairs(self.settings.cities) do
        local utc_offset = Timezone.offsetForDate(city.timezone, date)
        local values = Solar.calculate(date, city.latitude, city.longitude, utc_offset)
        table.insert(model.cities, {
            name = city.name,
            sunrise = Format.time(values.sunrise_minutes),
            sunset = Format.time(values.sunset_minutes),
            solar_noon = Format.time(values.solar_noon_minutes),
            solar_offset = Format.offset(values.solar_offset_minutes),
            day_length = values.day_length_minutes and Format.duration(values.day_length_minutes) or nil,
            polar_state = values.polar_state,
            utc_offset = utc_offset,
            raw = values,
        })
    end
    return model
end

function ShineBabyShine:generate()
    local width, height = Screen:getScreenWidth(), Screen:getScreenHeight()
    if width > height then width, height = height, width end
    return Renderer.build(self:buildModel(), width, height), width, height
end

function ShineBabyShine:_writeNow(interactive)
    if not Outputs.isSupported() then
        if interactive then
            UIManager:show(InfoMessage:new{
                text = _("This device is not a PocketBook. Preview is still available."),
            })
        end
        return
    end
    if enabledTargetCount(self.settings.targets) == 0 then
        if interactive then
            UIManager:show(InfoMessage:new{
                text = _("No output is enabled. Select at least one output slot."),
            })
        end
        return
    end

    local bb, width, height = self:generate()
    local output_ok, written, errors = pcall(
        Outputs.writeAll, bb, self.settings.targets, width, height)
    bb:free()
    if not output_ok then error(written) end
    self.last_write = os.time()

    if interactive then
        local sections = {}
        if #written > 0 then
            table.insert(sections, T(_("Sleep screen written to:\n%1"), table.concat(written, "\n")))
        end
        if #errors > 0 then
            table.insert(sections, T(_("Errors:\n%1"), table.concat(errors, "\n")))
        end
        UIManager:show(InfoMessage:new{ text = table.concat(sections, "\n\n") })
    end
end

function ShineBabyShine:writeNow(interactive)
    local ok, err = pcall(self._writeNow, self, interactive)
    if not ok then
        logger.warn("shine_baby_shine: generation failed", err)
        if interactive then
            UIManager:show(InfoMessage:new{
                text = T(_("Sleep screen generation failed:\n%1"), tostring(err)),
            })
        end
    end
end

function ShineBabyShine:preview()
    local bb
    local ok, err = pcall(function()
        bb = self:generate()
        local ImageViewer = require("ui/widget/imageviewer")
        UIManager:show(ImageViewer:new{
            image = bb,
            image_disposable = true,
            fullscreen = true,
            with_title_bar = false,
        }, "full")
        bb = nil -- The viewer owns and frees the buffer now.
    end)
    if not ok then
        if bb then bb:free() end
        logger.warn("shine_baby_shine: preview failed", err)
        UIManager:show(InfoMessage:new{
            text = T(_("Preview failed:\n%1"), tostring(err)),
        })
    end
end

function ShineBabyShine:editName(city, touchmenu_instance)
    local dialog
    dialog = InputDialog:new{
        title = _("City name"),
        input = city.name,
        buttons = {{
            {
                text = _("Cancel"),
                id = "close",
                callback = function() UIManager:close(dialog) end,
            },
            {
                text = _("Save"),
                callback = function()
                    local name = dialog:getInputText():match("^%s*(.-)%s*$")
                    if name ~= "" then city.name = name end
                    UIManager:close(dialog)
                    self:updateMenu(touchmenu_instance)
                end,
            },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function ShineBabyShine:editCoordinates(city, touchmenu_instance)
    local DoubleSpinWidget = require("ui/widget/doublespinwidget")
    UIManager:show(DoubleSpinWidget:new{
        title_text = _("Coordinates"),
        info_text = _("Use decimal degrees. North and east are positive; south and west are negative."),
        left_text = _("Latitude"),
        left_value = city.latitude,
        left_min = -90,
        left_max = 90,
        left_step = 0.1,
        left_hold_step = 5,
        left_precision = "%0.4f",
        right_text = _("Longitude"),
        right_value = city.longitude,
        right_min = -180,
        right_max = 180,
        right_step = 0.1,
        right_hold_step = 5,
        right_precision = "%0.4f",
        unit = "°",
        callback = function(latitude, longitude)
            city.latitude, city.longitude = latitude, longitude
            self:updateMenu(touchmenu_instance)
        end,
    })
end

function ShineBabyShine:editOffset(city, field, title, touchmenu_instance)
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        title_text = title,
        info_text = _("Minutes east of UTC. Use a negative value west of UTC."),
        value = tonumber(city.timezone[field]) or 0,
        value_min = -840,
        value_max = 840,
        value_step = 15,
        value_hold_step = 60,
        unit = _("min"),
        ok_text = _("Set"),
        callback = function(spin)
            city.timezone[field] = spin.value
            self:updateMenu(touchmenu_instance)
        end,
    })
end

function ShineBabyShine:timezoneMenu(city)
    return {
        {
            text = _("Fixed UTC offset"),
            checked_func = function() return city.timezone.mode == "fixed" end,
            callback = function(touchmenu_instance)
                if city.timezone.mode ~= "fixed" then
                    city.timezone = {
                        mode = "fixed",
                        offset_minutes = city.timezone.standard_offset_minutes or 0,
                    }
                    self:updateMenu(touchmenu_instance)
                end
            end,
        },
        {
            text = _("European daylight saving time"),
            help_text = _("Uses the last Sunday in March through the day before the last Sunday in October."),
            checked_func = function() return city.timezone.mode == "eu" end,
            callback = function(touchmenu_instance)
                if city.timezone.mode ~= "eu" then
                    local offset = city.timezone.offset_minutes or 0
                    city.timezone = {
                        mode = "eu",
                        standard_offset_minutes = offset,
                        daylight_offset_minutes = offset + 60,
                    }
                    self:updateMenu(touchmenu_instance)
                end
            end,
        },
        {
            text_func = function()
                if city.timezone.mode == "eu" then
                    return T(_("Standard offset: %1 min"), city.timezone.standard_offset_minutes)
                end
                return T(_("UTC offset: %1 min"), city.timezone.offset_minutes)
            end,
            callback = function(touchmenu_instance)
                local field = city.timezone.mode == "eu" and "standard_offset_minutes" or "offset_minutes"
                self:editOffset(city, field, _("UTC offset"), touchmenu_instance)
            end,
            keep_menu_open = true,
        },
        {
            text_func = function()
                return T(_("Daylight offset: %1 min"), city.timezone.daylight_offset_minutes or 0)
            end,
            enabled_func = function() return city.timezone.mode == "eu" end,
            callback = function(touchmenu_instance)
                self:editOffset(city, "daylight_offset_minutes", _("Daylight-saving UTC offset"), touchmenu_instance)
            end,
            keep_menu_open = true,
        },
    }
end

function ShineBabyShine:cityMenu(city, index)
    local items = {
        {
            text_func = function() return T(_("Name: %1"), city.name) end,
            callback = function(touchmenu_instance) self:editName(city, touchmenu_instance) end,
            keep_menu_open = true,
        },
        {
            text_func = function()
                return string.format("%s: %.4f°, %.4f°", _("Coordinates"), city.latitude, city.longitude)
            end,
            callback = function(touchmenu_instance) self:editCoordinates(city, touchmenu_instance) end,
            keep_menu_open = true,
        },
        {
            text = _("Time zone"),
            sub_item_table_func = function() return self:timezoneMenu(city) end,
        },
        {
            text = _("Move up"),
            enabled_func = function() return index > 1 end,
            callback = function(touchmenu_instance)
                self.settings.cities[index], self.settings.cities[index - 1] =
                    self.settings.cities[index - 1], self.settings.cities[index]
                self:updateMenu(touchmenu_instance)
            end,
        },
        {
            text = _("Move down"),
            enabled_func = function() return index < #self.settings.cities end,
            callback = function(touchmenu_instance)
                self.settings.cities[index], self.settings.cities[index + 1] =
                    self.settings.cities[index + 1], self.settings.cities[index]
                self:updateMenu(touchmenu_instance)
            end,
        },
        {
            text = _("Delete city"),
            enabled_func = function() return #self.settings.cities > 1 end,
            callback = function(touchmenu_instance)
                UIManager:show(ConfirmBox:new{
                    text = T(_("Delete %1?"), city.name),
                    ok_text = _("Delete"),
                    ok_callback = function()
                        table.remove(self.settings.cities, index)
                        self:updateMenu(touchmenu_instance)
                    end,
                })
            end,
        },
    }
    return items
end

function ShineBabyShine:citiesMenu()
    local items = {}
    for index, city in ipairs(self.settings.cities) do
        local city_index = index
        table.insert(items, {
            text_func = function() return city.name end,
            sub_item_table_func = function() return self:cityMenu(city, city_index) end,
        })
    end
    table.insert(items, {
        text = _("Add city"),
        enabled_func = function() return #self.settings.cities < Settings.MAX_CITIES end,
        callback = function(touchmenu_instance)
            local city = Settings.newCity(#self.settings.cities + 1)
            table.insert(self.settings.cities, city)
            self:updateMenu(touchmenu_instance)
            self:editName(city, touchmenu_instance)
        end,
    })
    return items
end

function ShineBabyShine:targetItem(key, text, help)
    return {
        text = text,
        help_text = help,
        checked_func = function() return self.settings.targets[key] end,
        callback = function(touchmenu_instance)
            self.settings.targets[key] = not self.settings.targets[key]
            self:updateMenu(touchmenu_instance)
        end,
    }
end

function ShineBabyShine:diagnostics()
    local parts = {
        T(_("Device: %1"), Outputs.isSupported() and _("PocketBook") or _("not PocketBook")),
        T(_("Enabled cities: %1"), #self.settings.cities),
        T(_("Device date: %1"), Format.date(deviceDate())),
    }
    local valid, validation_error = Settings.validate(self.settings)
    table.insert(parts, valid and _("Configuration: valid")
        or T(_("Configuration error: %1"), validation_error))
    if valid then
        local model = self:buildModel()
        for _, city in ipairs(model.cities) do
            table.insert(parts, string.format("%s: %s / %s; solar %s; noon %s",
                city.name, city.sunrise, city.sunset, city.solar_offset, city.solar_noon))
        end
    end

    local slots = Outputs.resolveSlots()
    for key, slot in pairs(slots) do
        local state = self.settings.targets[key] and _("enabled") or _("disabled")
        local size = Outputs.fileSize(slot.path)
        table.insert(parts, string.format("%s (%s%s)", slot.path, state,
            size and string.format(", %d bytes", size) or ", missing"))
    end
    if self.settings.targets.default_cover
            and G_reader_settings:isTrue("cover_image_enabled") then
        table.insert(parts, _("Warning: KOReader's Cover image plugin is also enabled and may overwrite the default-cover slot."))
    end
    UIManager:show(InfoMessage:new{ text = table.concat(parts, "\n") })
end

function ShineBabyShine:addToMainMenu(menu_items)
    menu_items.shine_baby_shine = {
        text = _("Shine, Baby, Shine"),
        sorting_hint = "more_tools",
        sub_item_table = {
            {
                text = _("Generate automatically at KOReader startup"),
                help_text = _("This is the only automatic trigger. The image is not regenerated on suspend or resume."),
                checked_func = function() return self.settings.enabled end,
                callback = function(touchmenu_instance)
                    self.settings.enabled = not self.settings.enabled
                    self:updateMenu(touchmenu_instance)
                    Notification:notify(_("Saved. The automatic setting takes effect at the next KOReader startup."))
                end,
            },
            {
                text = _("Preview today's image"),
                callback = function() self:preview() end,
            },
            {
                text = _("Generate today's image now"),
                callback = function() self:writeNow(true) end,
                separator = true,
            },
            {
                text = _("Cities"),
                sub_item_table_func = function() return self:citiesMenu() end,
            },
            {
                text = _("Output slots"),
                sub_item_table = {
                    self:targetItem("lock_portrait", _("PocketBook lock screen"),
                        "/mnt/ext1/system/resources/Line/taskmgr_lock_background.bmp"),
                    self:targetItem("default_cover", _("PocketBook default cover / power-off logo"),
                        Device:getDefaultCoverPath()),
                    self:targetItem("legacy_bookcover", _("Legacy bookcover.bmp"),
                        "/mnt/ext1/system/logo/bookcover.bmp"),
                },
            },
            {
                text = _("Layout"),
                sub_item_table = {
                    {
                        text = _("Show solar noon"),
                        checked_func = function() return self.settings.layout.show_solar_noon end,
                        callback = function(touchmenu_instance)
                            self.settings.layout.show_solar_noon = not self.settings.layout.show_solar_noon
                            self:updateMenu(touchmenu_instance)
                        end,
                    },
                    {
                        text = _("Show day length"),
                        checked_func = function() return self.settings.layout.show_day_length end,
                        callback = function(touchmenu_instance)
                            self.settings.layout.show_day_length = not self.settings.layout.show_day_length
                            self:updateMenu(touchmenu_instance)
                        end,
                    },
                },
            },
            {
                text = _("Restore original images"),
                help_text = _("Restores the one-time backups made before this plugin first overwrote each enabled output."),
                callback = function()
                    UIManager:show(ConfirmBox:new{
                        text = _("Restore backups for the currently enabled output slots?"),
                        ok_text = _("Restore"),
                        ok_callback = function()
                            local restored, errors = Outputs.restore(self.settings.targets)
                            local result = {}
                            if #restored > 0 then
                                table.insert(result, T(_("Restored:\n%1"), table.concat(restored, "\n")))
                            end
                            if #errors > 0 then
                                table.insert(result, T(_("Errors:\n%1"), table.concat(errors, "\n")))
                            end
                            UIManager:show(InfoMessage:new{ text = table.concat(result, "\n\n") })
                        end,
                    })
                end,
                separator = true,
            },
            {
                text = _("Diagnostics"),
                callback = function() self:diagnostics() end,
            },
            {
                text = _("About"),
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = _("Creates a deterministic daily PocketBook sleep-screen image with sunrise, sunset, solar noon, day length, and the offset between solar and civil time. All cities use the PocketBook's current calendar date. No network connection is used."),
                    })
                end,
            },
        },
    }
end

return ShineBabyShine

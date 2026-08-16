package.path = "./shine_baby_shine.koplugin/?.lua;" .. package.path

local function simpleClass()
    local class = {}
    function class:new(values)
        values = values or {}
        setmetatable(values, { __index = self })
        return values
    end
    return class
end

package.preload["gettext"] = function()
    return function(value) return value end
end
package.preload["ffi/util"] = function()
    return {
        template = function(value) return value end,
    }
end
package.preload["device"] = function()
    return {
        screen = {
            getScreenWidth = function() return 758 end,
            getScreenHeight = function() return 1024 end,
        },
        getDefaultCoverPath = function()
            return "/mnt/ext1/system/logo/offlogo/cover.bmp"
        end,
    }
end
package.preload["logger"] = function()
    return { warn = function() end }
end
package.preload["outputs"] = function()
    return {
        isSupported = function() return false end,
        resolveSlots = function() return {} end,
        fileSize = function() return nil end,
    }
end
package.preload["renderer"] = function()
    return { build = function() error("renderer should not run in smoke test") end }
end
package.preload["ui/uimanager"] = function()
    return {
        nextTick = function(_, callback) callback() end,
        show = function() end,
        close = function() end,
    }
end
package.preload["ui/widget/container/widgetcontainer"] = function()
    local base = {}
    function base:extend(definition)
        setmetatable(definition, { __index = self })
        return definition
    end
    return base
end

for _, module in ipairs({
    "ui/widget/confirmbox",
    "ui/widget/infomessage",
    "ui/widget/inputdialog",
}) do
    package.preload[module] = simpleClass
end
package.preload["ui/widget/notification"] = function()
    return { notify = function() end }
end

G_reader_settings = {
    readSetting = function() return nil end,
    saveSetting = function() end,
    isTrue = function() return false end,
}

local Plugin = require("main")
assert(Plugin.name == "shine_baby_shine")
local instance = setmetatable({
    ui = {
        menu = {
            registerToMainMenu = function(_, plugin)
                assert(plugin ~= nil)
            end,
        },
    },
}, { __index = Plugin })
instance:init()
assert(instance.settings.enabled == false)

local menu = {}
instance:addToMainMenu(menu)
assert(menu.shine_baby_shine)
assert(menu.shine_baby_shine.sorting_hint == "more_tools")
assert(#menu.shine_baby_shine.sub_item_table >= 8)

io.write("ok - KOReader entry point loads and registers its menu\n1..1\n")

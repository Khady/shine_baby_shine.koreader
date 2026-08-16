local Bmp = require("bmp")
local DataStorage = require("datastorage")
local Device = require("device")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local Outputs = {}

local function backupDir()
    return DataStorage:getSettingsDir() .. "/shine_baby_shine/backups"
end

local function slots()
    return {
        lock_portrait = {
            path = "/mnt/ext1/system/resources/Line/taskmgr_lock_background.bmp",
            dirs = { "/mnt/ext1/system/resources", "/mnt/ext1/system/resources/Line" },
        },
        default_cover = {
            path = Device:getDefaultCoverPath(),
            dirs = { "/mnt/ext1/system/logo", "/mnt/ext1/system/logo/offlogo" },
            refresh_startup_logo = true,
        },
        legacy_bookcover = {
            path = "/mnt/ext1/system/logo/bookcover.bmp",
            dirs = { "/mnt/ext1/system/logo" },
        },
    }
end

local function ensureDir(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local ok, err = lfs.mkdir(path)
    if not ok and lfs.attributes(path, "mode") ~= "directory" then return nil, err end
    return true
end

local function ensureDirs(paths)
    for _, path in ipairs(paths) do
        local ok, err = ensureDir(path)
        if not ok then return nil, err end
    end
    return true
end

local function isNonEmptyFile(path)
    local attributes = lfs.attributes(path)
    return attributes and attributes.mode == "file" and attributes.size > 0
end

local function makeBackup(key, target)
    if not isNonEmptyFile(target) then return true end
    local root = DataStorage:getSettingsDir() .. "/shine_baby_shine"
    local ok, err = ensureDirs({ root, backupDir() })
    if not ok then return nil, err end
    local backup = backupDir() .. "/" .. key .. ".bmp"
    if isNonEmptyFile(backup) then return true end
    if not ffiutil.copyFile(target, backup) then return nil, "Could not back up existing image" end
    return true
end

function Outputs.isSupported()
    return Device:isPocketBook()
end

function Outputs.resolveSlots()
    return slots()
end

function Outputs.writeAll(bb, enabled, width, height)
    local written, errors, refresh_paths = {}, {}, {}
    for key, slot in pairs(slots()) do
        if enabled[key] then
            local ok, err = ensureDirs(slot.dirs)
            if ok then ok, err = makeBackup(key, slot.path) end
            local temporary = slot.path .. ".shine.tmp.bmp"
            if ok then
                ok, err = bb:writeToFile(temporary, "bmp", nil, true)
                if ok then ok, err = Bmp.validateFile(temporary, width, height) end
            end
            if ok then
                ok, err = os.rename(temporary, slot.path)
            end
            if ok then
                table.insert(written, slot.path)
                if slot.refresh_startup_logo then
                    table.insert(refresh_paths, slot.path)
                end
            else
                os.remove(temporary)
                local message = slot.path .. ": " .. tostring(err or "unknown error")
                table.insert(errors, message)
                logger.warn("shine_baby_shine: output failed", message)
            end
        end
    end
    if #written > 0 then
        os.execute("sync")
        for _, path in ipairs(refresh_paths) do
            os.execute("iv2sh WriteStartupLogo " .. util.shell_escape({ path }) .. " &")
        end
    end
    return written, errors
end

function Outputs.restore(enabled)
    local restored, errors = {}, {}
    for key, slot in pairs(slots()) do
        if enabled[key] then
            local backup = backupDir() .. "/" .. key .. ".bmp"
            if isNonEmptyFile(backup) then
                local ok, err = ensureDirs(slot.dirs)
                if ok then ok, err = ffiutil.copyFile(backup, slot.path) end
                if ok then
                    table.insert(restored, slot.path)
                    if slot.refresh_startup_logo then
                        os.execute("sync")
                        os.execute("iv2sh WriteStartupLogo " .. util.shell_escape({ slot.path }) .. " &")
                    end
                else
                    table.insert(errors, slot.path .. ": " .. tostring(err or "restore failed"))
                end
            else
                table.insert(errors, slot.path .. ": no backup")
            end
        end
    end
    if #restored > 0 then os.execute("sync") end
    return restored, errors
end

function Outputs.fileSize(path)
    local attributes = lfs.attributes(path)
    return attributes and attributes.size or nil
end

return Outputs

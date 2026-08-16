local Bmp = {}

local function u16(bytes, offset)
    local a, b = bytes:byte(offset, offset + 1)
    if not b then return nil end
    return a + b * 256
end

local function u32(bytes, offset)
    local a, b, c, d = bytes:byte(offset, offset + 3)
    if not d then return nil end
    return a + b * 256 + c * 65536 + d * 16777216
end

function Bmp.inspectBytes(bytes)
    if type(bytes) ~= "string" or #bytes < 54 then return nil, "BMP is too small" end
    if bytes:sub(1, 2) ~= "BM" then return nil, "Missing BM signature" end
    local info = {
        file_size = u32(bytes, 3),
        pixel_offset = u32(bytes, 11),
        dib_size = u32(bytes, 15),
        width = u32(bytes, 19),
        height = u32(bytes, 23),
        planes = u16(bytes, 27),
        bits_per_pixel = u16(bytes, 29),
        compression = u32(bytes, 31),
    }
    if info.planes ~= 1 then return nil, "Invalid BMP plane count" end
    return info
end

function Bmp.validateFile(path, expected_width, expected_height)
    local file, err = io.open(path, "rb")
    if not file then return nil, err end
    local bytes = file:read(128)
    local actual_size = file:seek("end")
    file:close()
    local info, inspect_err = Bmp.inspectBytes(bytes)
    if not info then return nil, inspect_err end
    if actual_size < 1024 then return nil, "BMP file is unexpectedly small" end
    if info.file_size ~= 0 and info.file_size ~= actual_size then return nil, "BMP size field does not match file" end
    if info.width ~= expected_width or info.height ~= expected_height then
        return nil, string.format("Expected %dx%d BMP, got %dx%d",
            expected_width, expected_height, info.width or -1, info.height or -1)
    end
    if info.bits_per_pixel ~= 8 then return nil, "Expected an 8-bit grayscale BMP" end
    if info.compression ~= 0 then return nil, "Expected an uncompressed BMP" end
    return info
end

return Bmp

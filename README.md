# Shine, Baby, Shine

A [KOReader](https://koreader.rocks/) plugin for PocketBook e-readers. It creates
a deterministic daily sleep-screen image showing sunrise, sunset, solar noon,
day length, and the daily offset between civil time and apparent solar time for
each configured city.

![Example sleep screen](examples/sample.svg)

The initial target is a PocketBook Touch Lux 3 (PB626) running KOReader 2026.03.
The renderer uses the device's native portrait panel dimensions rather than
hard-coding that model's 758 × 1024 resolution.

## Behaviour

- The sole automatic trigger is KOReader startup. There are no suspend, resume,
  document-open, or repeating timer hooks.
- Every city uses the PocketBook's current calendar date, so running generation
  twice on the same date produces the same displayed data.
- The image contains no current time and requires no network connection.
- The daily solar-time offset uses the equation of time evaluated at local
  civil noon:

  `offset minutes = equation of time + 4 × longitude east − UTC offset minutes`

- Sunrise and sunset use the standard 90.833° solar zenith. Coordinates are
  decimal degrees, with north/east positive and south/west negative.
- Time zones may use a fixed UTC offset or the European DST rule. On transition
  dates, the offset in effect for that calendar date is used for the entire
  image; this is the plugin's deliberate daily/noon convention.

The plugin starts disabled and includes Singapore and Paris as editable
examples. Enable startup generation only after checking the preview and output
selection.

## Install

1. Download or build the release archive.
2. Extract `shine_baby_shine.koplugin` into KOReader's `plugins` directory. On a
   typical PocketBook installation the result is:

   `/mnt/ext1/applications/koreader/plugins/shine_baby_shine.koplugin`

3. Restart KOReader.
4. Open **Tools → More tools → Shine, Baby, Shine**.
5. Configure cities, preview the image, select output slots, and use **Generate
   today's image now** for the first test.
6. Enable **Generate automatically at KOReader startup** if the result is good.

For the lock screen, enable the PocketBook firmware's automatic screen lock.
For the default-cover/power-off slot, select the book-cover logo in the
PocketBook personalization settings if your firmware requires it.

## Output slots and safety

The plugin supports these PocketBook paths:

| Menu option | Path | Default |
| --- | --- | --- |
| PocketBook lock screen | `/mnt/ext1/system/resources/Line/taskmgr_lock_background.bmp` | on |
| Default cover / power-off logo | value returned by KOReader's `Device:getDefaultCoverPath()` | off |
| Legacy book cover | `/mnt/ext1/system/logo/bookcover.bmp` | off |

Before overwriting a non-empty target for the first time, the plugin saves one
backup below KOReader's settings directory in
`shine_baby_shine/backups/`. Writes go to a temporary BMP, are validated for
dimensions and format, and are renamed over the target only after validation.
Use **Restore original images** to copy backups back to the currently enabled
slots.

Do not enable KOReader's built-in **Cover image** plugin for the same default
cover path: whichever plugin writes last will win. Diagnostics warns about this
combination.

PocketBook firmware may cache lock images. This plugin intentionally does not
try to invalidate that cache; a device shutdown/restart will eventually reload
the generated file.

## City and timezone notes

- Maximum cities: 7. Fewer cities render with larger type.
- UTC offsets are entered in minutes, such as `330` for UTC+05:30 and `-300`
  for UTC−05:00.
- European DST means the last Sunday in March through the day before the last
  Sunday in October, with separately configurable standard and daylight
  offsets. Other DST systems should currently be represented by changing a
  fixed offset when needed.
- Locations above the Arctic or below the Antarctic circles display polar day
  or polar night when sunrise/sunset do not occur.

## Development

The calculation, timezone, formatting, settings, and BMP-header modules are pure
Lua and tested with Lua 5.1:

```sh
make test
```

Create an installable archive with:

```sh
make package
```

The archive is written under `dist/` and contains the plugin directory at its
root. KOReader runtime modules are not vendored.

## Scope

This release intentionally does not include automatic city lookup, online
weather, IANA timezone data, per-city current dates, localization of generated
image labels, or additional firmware-specific image paths. The displayed values
are calculated locally from date, coordinates, longitude, and configured UTC
offsets.

## License

[MIT](LICENSE)

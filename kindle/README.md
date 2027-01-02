# Kindle Paperwhite 3 heat-pump panel

Fullscreen landscape control UI for the jailbroken Paperwhite 3.

The stock Kindle browser cannot hide its chrome. This install uses KOReader,
which takes over the screen, plus `heatpump.koplugin`.

## Launch

1. Safely eject the Kindle.
2. Turn Wi-Fi on.
3. Open KUAL and tap **Heat Pump**.

If scriptlets are installed, **Heat Pump** also appears in the library.

The plugin rotates to landscape, keeps the screen awake, and opens the panel.
There is no close button. Long-press **HEAT PUMP** to leave the panel.

After `dim_timeout_seconds` of inactivity the frontlight dims to `dim_level`.
A tap restores the previous brightness. Set `dim_timeout_seconds = 0` in
`settings/heatpump.lua` to disable auto-dim.

While the panel is open it refreshes every `poll_seconds` (default 10).
When the unit is off, the selected fan speed stays visible and the fan
buttons are grayed. ECO is grayed in fan mode, where that preset does not apply.

## Files on the Kindle

- `/mnt/us/koreader/` KOReader `kindlepw2` build for firmware 5.16.2
- `/mnt/us/koreader/plugins/heatpump.koplugin/`
- `/mnt/us/koreader/settings/heatpump.lua`
- `/mnt/us/koreader/settings/heatpump.token` Home Assistant token, not stored in git
- `/mnt/us/extensions/heatpump/` KUAL launcher
- `/mnt/us/documents/HeatPump.sh`
- `/mnt/us/documents/KOReader.sh`

## Browser fallback

The original portrait page remains at
`http://192.168.2.51:8123/local/pw3-heatpump.html`.

A landscape browser page is at
`http://192.168.2.51:8123/local/pw3-heatpump-landscape.html`.
That page still shows the Kindle browser chrome, and it cannot dim the
frontlight.

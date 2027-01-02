return {
    ha_url = "http://192.168.2.51:8123",
    entity_id = "climate.heatpump_fujitsu_heat_pump",
    poll_seconds = 10,
    auto_open = false,
    min_temp = 18,
    max_temp = 30,
    -- Auto-dim the Paperwhite frontlight after inactivity.
    -- dim_timeout_seconds = 0 disables auto-dim.
    -- dim_level is KOReader intensity: 0 is off, 1 is dimmest on, 25 is max on PW3.
    dim_timeout_seconds = 60,
    dim_level = 2,
    running_entity = "binary_sensor.house_heatpump_unit_running",
    outdoor_entity = "sensor.outside_temperature",
}

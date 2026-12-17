-- PRAGMATA Auto Actions
-- Copy this file to reframework/autorun/.
-- Single-player only. Auto-Hack is disabled by default and can be enabled in
-- the REFramework UI.

local GAME_NAME = "pragmata"
local PUZZLE_DRIVER = "app.PlayerPuzzleControlDriver"
local AUTO_HACK_WORK_TYPE = "app.PlayerPuzzleControlDriver.AutoHackWorkUnit"
local AUTO_HACK_RETRY_FRAMES = 120

local settings = {
    auto_hack = false,
}

local drivers = {}
local hook_attempted = {}
local method_cache = {}
local warned = {}
local frame = 0
local last_hack_target = nil
local hack_attempted_target = nil
local hack_target_rearm_pending = nil
local next_hack_attempt_frame = 0
local hack_status = "Waiting for gameplay"

local function warn_once(key, message)
    if warned[key] then
        return
    end
    warned[key] = true
    pcall(function()
        log.warn("[PRAGMATA Auto Actions] " .. message)
    end)
end

local function is_live(object)
    if object == nil then
        return false
    end
    local ok, type_definition = pcall(function()
        return object:get_type_definition()
    end)
    return ok and type_definition ~= nil
end

local function find_method(type_definition, names)
    if type_definition == nil then
        return nil
    end
    for _, name in ipairs(names) do
        local ok, method = pcall(function()
            return type_definition:get_method(name)
        end)
        if ok and method ~= nil then
            return method
        end
    end
    return nil
end

local function cached_method(cache_key, type_name, names)
    local cached = method_cache[cache_key]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local ok, type_definition = pcall(function()
        return sdk.find_type_definition(type_name)
    end)
    if ok and type_definition ~= nil then
        cached = find_method(type_definition, names)
    end

    method_cache[cache_key] = cached or false
    if cached == nil then
        warn_once(cache_key, "Could not find " .. type_name .. "." .. names[1])
    end
    return cached
end

local function call_method(method, object, label)
    if method == nil or object == nil then
        return false, nil
    end
    local ok, result = pcall(function()
        return method:call(object)
    end)
    if not ok then
        warn_once("call:" .. label, label .. " call failed: " .. tostring(result))
        return false, nil
    end
    return true, result
end

local function read_field(object, field_name, label)
    if object == nil then
        return false, nil
    end
    local ok, value = pcall(function()
        return object:get_field(field_name)
    end)
    if not ok then
        warn_once("field:" .. label, label .. " field read failed: " .. tostring(value))
        return false, nil
    end
    return true, value
end

local function capture_driver(type_name)
    if hook_attempted[type_name] then
        return
    end
    hook_attempted[type_name] = true

    local ok, type_definition = pcall(function()
        return sdk.find_type_definition(type_name)
    end)
    if not ok or type_definition == nil then
        warn_once("type:" .. type_name, "Game type is unavailable: " .. type_name)
        return
    end

    local update_method = find_method(type_definition, {
        "onUpdate",
        "onUpdate()",
        "update",
        "update()",
    })
    if update_method == nil then
        warn_once("hook-method:" .. type_name, "No update method found for " .. type_name)
        return
    end

    local hooked, err = pcall(function()
        sdk.hook(
            update_method,
            function(args)
                local converted, instance = pcall(function()
                    return sdk.to_managed_object(args[2])
                end)
                if converted and instance ~= nil then
                    drivers[type_name] = instance
                end
            end,
            function(retval)
                return retval
            end
        )
    end)
    if not hooked then
        warn_once("hook:" .. type_name, "Could not hook " .. type_name .. ": " .. tostring(err))
    end
end

local function get_driver(type_name)
    local driver = drivers[type_name]
    if is_live(driver) then
        return driver
    end
    drivers[type_name] = nil
    return nil
end

local function draw_ui()
    local changed, value = imgui.checkbox("Auto-Hack locked target", settings.auto_hack)
    if changed then
        settings.auto_hack = value
        last_hack_target = nil
        hack_attempted_target = nil
        hack_target_rearm_pending = nil
        next_hack_attempt_frame = 0
    end
    imgui.text("Auto-Hack: " .. hack_status)
end

local function get_hack_manager()
    local ok, manager = pcall(function()
        return sdk.get_managed_singleton("app.HackingManager")
    end)
    if not ok or manager == nil then
        return nil
    end
    return manager
end

local function get_hack_target(manager)
    if manager == nil then
        return nil
    end

    local last_target_method = cached_method(
        "hacking:last-target",
        "app.HackingManager",
        { "get_LastHackingTarget()" }
    )
    local last_ok, target = call_method(
        last_target_method,
        manager,
        "app.HackingManager.get_LastHackingTarget()"
    )
    if last_ok and target ~= nil then
        return target
    end

    local default_target_method = cached_method(
        "hacking:default-target",
        "app.HackingManager",
        { "get_DefaultHackingTarget()" }
    )
    local default_ok, default_target = call_method(
        default_target_method,
        manager,
        "app.HackingManager.get_DefaultHackingTarget()"
    )
    if default_ok then
        return default_target
    end
    return nil
end

local function update_auto_hack()
    if not settings.auto_hack then
        last_hack_target = nil
        hack_attempted_target = nil
        hack_target_rearm_pending = nil
        next_hack_attempt_frame = 0
        hack_status = "Off"
        return
    end

    capture_driver(PUZZLE_DRIVER)
    local driver = get_driver(PUZZLE_DRIVER)
    if driver == nil then
        last_hack_target = nil
        hack_attempted_target = nil
        hack_target_rearm_pending = nil
        hack_status = "Waiting for gameplay"
        return
    end

    local work_ok, work_unit = read_field(driver, "_AutoHackWork", "AutoHackWork")
    if not work_ok or work_unit == nil then
        hack_status = "Auto-Hack work unit unavailable"
        return
    end

    local manager = get_hack_manager()
    local target = get_hack_target(manager)
    if not is_live(target) then
        last_hack_target = nil
        hack_attempted_target = nil
        hack_target_rearm_pending = nil
        next_hack_attempt_frame = 0
        hack_status = "Waiting for a locked hack target"
        return
    end
    if target ~= last_hack_target then
        last_hack_target = target
        hack_attempted_target = nil
        hack_target_rearm_pending = nil
        next_hack_attempt_frame = 0
    end

    local is_jamming_method = cached_method(
        "hacking:jamming",
        "app.HackingManager",
        { "get_IsJamming()" }
    )
    local jamming_ok, is_jamming = call_method(
        is_jamming_method,
        manager,
        "app.HackingManager.get_IsJamming()"
    )
    if jamming_ok and is_jamming == true then
        hack_status = "Hacking is jammed"
        return
    end

    local is_running_method = cached_method(
        "hacking:is-running",
        AUTO_HACK_WORK_TYPE,
        { "get_IsAutoHacking()" }
    )
    local is_running_ok, is_running = call_method(
        is_running_method,
        work_unit,
        "AutoHackWork.get_IsAutoHacking()"
    )
    if is_running_ok and is_running == true then
        hack_attempted_target = target
        hack_status = "Auto-Hack in progress"
        return
    end

    local can_hack_method = cached_method(
        "puzzle:can-auto-hack",
        "app.PuzzleBase",
        { "get_CanAutoHacking()" }
    )
    if can_hack_method ~= nil then
        local can_hack_ok, can_hack = call_method(
            can_hack_method,
            target,
            "PuzzleBase.get_CanAutoHacking()"
        )
        if not can_hack_ok then
            hack_status = "Auto-Hack unavailable for this target"
            return
        end
        if can_hack ~= true then
            if can_hack == false then
                hack_target_rearm_pending = target
                hack_status = "Target Auto-Hack eligibility is false; waiting for it to return"
            else
                hack_status = "Auto-Hack unavailable for this target"
            end
            return
        end
        if hack_target_rearm_pending == target then
            hack_attempted_target = nil
            hack_target_rearm_pending = nil
            next_hack_attempt_frame = 0
        end
    end

    local can_auto_hack_ok, can_auto_hack = read_field(
        work_unit,
        "_CanAutoHack",
        "AutoHackWork._CanAutoHack"
    )
    if not can_auto_hack_ok or can_auto_hack ~= true then
        hack_status = "Auto-Hack unavailable for this target"
        return
    end

    if hack_attempted_target == target then
        hack_status = "Already attempted on this target"
        return
    end
    if frame < next_hack_attempt_frame then
        hack_status = "Waiting to retry"
        return
    end

    local get_gauge = cached_method(
        "puzzle:get-gauge",
        PUZZLE_DRIVER,
        { "get_HackingGauge()" }
    )
    local gauge_ok, gauge = call_method(
        get_gauge,
        driver,
        PUZZLE_DRIVER .. ".get_HackingGauge()"
    )
    if gauge_ok and gauge ~= nil then
        local is_empty_method = cached_method(
            "gauge:is-empty",
            "app.GaugeUnit",
            { "get_Empty()" }
        )
        local empty_ok, empty = call_method(is_empty_method, gauge, "GaugeUnit.get_Empty()")
        if empty_ok and empty == true then
            hack_status = "Hacking gauge is empty"
            return
        end
    end

    local start_auto_hack = cached_method(
        "hacking:start",
        AUTO_HACK_WORK_TYPE,
        { "startAutoHack()", "startAutoHack" }
    )
    if start_auto_hack == nil then
        warn_once("hack:start", "Auto-Hack start method is unavailable")
        hack_status = "Start method unavailable; see REFramework log"
        return
    end

    local called = call_method(start_auto_hack, work_unit, "AutoHackWork.startAutoHack()")
    next_hack_attempt_frame = frame + AUTO_HACK_RETRY_FRAMES
    if called then
        hack_status = "Activation requested"
    else
        hack_status = "Activation failed; see REFramework log"
    end
end

if reframework:get_game_name() ~= GAME_NAME then
    warn_once("game", "This script is intended for PRAGMATA; current game is not supported.")
    return
end

re.on_application_entry("UpdateBehavior", function()
    frame = frame + 1
    update_auto_hack()
end)

re.on_draw_ui(draw_ui)

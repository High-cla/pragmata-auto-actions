-- PRAGMATA Auto Actions
-- Copy this file to reframework/autorun/.
-- Single-player only. Both automations are disabled by default and can be
-- enabled independently in the REFramework UI.

local GAME_NAME = "pragmata"
local FINISH_BLOW_DRIVER = "app.PlayerFinishBlowDriver"
local PUZZLE_DRIVER = "app.PlayerPuzzleControlDriver"
local AUTO_HACK_WORK_TYPE = "app.PlayerPuzzleControlDriver.AutoHackWorkUnit"
local AUTO_HACK_RETRY_FRAMES = 120
local FINISH_BLOW_FALLBACK_DELAY_FRAMES = 5
local FINISH_BLOW_COMMAND = "FinishBlowHash"

local settings = {
    auto_finish_blow = false,
    auto_hack = false,
}

local drivers = {}
local hook_attempted = {}
local method_cache = {}
local warned = {}
local frame = 0
local finish_blow_hook_attempted = false
local finish_blow_hooks_installed = false
local finish_blow_command_hash = nil
local finish_blow_input_phase = nil
local finish_blow_phase_stacks = {
    trigger = {},
    down = {},
    release = {},
}
local finish_blow_was_ready = false
local finish_blow_start_frame = 0
local finish_blow_fallback_attempted = false
local last_hack_target = nil
local hack_attempted_target = nil
local next_hack_attempt_frame = 0
local finish_blow_status = "Off"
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

local function value_to_integer(value)
    if type(value) == "number" then
        return value
    end
    local ok, number = pcall(function()
        return sdk.to_int64(value)
    end)
    if ok and type(number) == "number" then
        return number
    end
    return nil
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

local function resolve_finish_blow_command()
    if finish_blow_command_hash ~= nil then
        return finish_blow_command_hash
    end
    local ok, command_type = pcall(function()
        return sdk.find_type_definition("app.hid.PlayerInputCommand")
    end)
    if not ok or command_type == nil then
        return nil
    end

    local ok_field, field = pcall(function()
        return command_type:get_field(FINISH_BLOW_COMMAND)
    end)
    if not ok_field or field == nil then
        return nil
    end

    local ok_static, is_static = pcall(function()
        return field:is_static()
    end)
    if not ok_static or is_static ~= true then
        return nil
    end

    local ok_value, value = pcall(function()
        return field:get_data(nil)
    end)
    if not ok_value then
        return nil
    end
    finish_blow_command_hash = value_to_integer(value)
    return finish_blow_command_hash
end

local function install_finish_blow_input_hooks()
    if finish_blow_hook_attempted then
        return finish_blow_hooks_installed
    end
    finish_blow_hook_attempted = true

    local ok, input_type = pcall(function()
        return sdk.find_type_definition("app.PlayerInputDriver")
    end)
    if not ok or input_type == nil then
        warn_once("finish-input-type", "PlayerInputDriver type is unavailable")
        return false
    end

    local method_signatures = {
        trigger = "isTrigger(System.UInt32)",
        down = "isDown(System.UInt32)",
        release = "isRelease(System.UInt32)",
    }
    local methods = {}
    for phase, signature in pairs(method_signatures) do
        local found, method = pcall(function()
            return input_type:get_method(signature)
        end)
        if not found or method == nil then
            warn_once("finish-input-method:" .. phase, "PlayerInputDriver." .. signature .. " is unavailable")
            return false
        end
        methods[phase] = method
    end

    for phase, method in pairs(methods) do
        local hook_ok, hook_error = pcall(function()
            sdk.hook(method, function(args)
                local hash = value_to_integer(args[3])
                local phase_matches = finish_blow_input_phase == "trigger"
                    and (phase == "trigger" or phase == "down")
                    or finish_blow_input_phase == "release" and phase == "release"
                finish_blow_phase_stacks[phase][#finish_blow_phase_stacks[phase] + 1] =
                    phase_matches and hash == resolve_finish_blow_command()
            end, function(retval)
                local inject = table.remove(finish_blow_phase_stacks[phase])
                if inject then
                    local pointer_ok, pointer = pcall(function()
                        return sdk.to_ptr(1)
                    end)
                    if pointer_ok and pointer ~= nil then
                        return pointer
                    end
                    return 1
                end
                return retval
            end)
        end)
        if not hook_ok then
            warn_once("finish-input-hook:" .. phase, "Could not install input hook: " .. tostring(hook_error))
            return false
        end
    end
    finish_blow_hooks_installed = true
    return true
end

-- Use the engine-reported damage only if the RT input leaves the target ready.
local function try_wide_finish_blow_fallback()
    capture_driver(FINISH_BLOW_DRIVER)
    local driver = get_driver(FINISH_BLOW_DRIVER)
    if driver == nil then
        finish_blow_status = "RT input did not trigger; fallback driver unavailable"
        return
    end

    local get_damage = cached_method(
        "finish-blow:wide-damage",
        FINISH_BLOW_DRIVER,
        { "getWideFinishBlowDamage()" }
    )
    local damage_ok, damage = call_method(
        get_damage,
        driver,
        FINISH_BLOW_DRIVER .. ".getWideFinishBlowDamage()"
    )
    if not damage_ok then
        finish_blow_status = "RT input did not trigger; fallback damage unavailable"
        return
    end
    damage = value_to_integer(damage)
    if damage == nil then
        finish_blow_status = "RT input did not trigger; fallback damage unavailable"
        return
    end

    local request_wide_finish = cached_method(
        "finish-blow:wide-request",
        FINISH_BLOW_DRIVER,
        { "requestWideFinishBlow(System.Int32)" }
    )
    if request_wide_finish == nil then
        finish_blow_status = "RT input did not trigger; fallback method unavailable"
        return
    end

    local invoked, accepted = pcall(function()
        return request_wide_finish:call(driver, damage)
    end)
    if invoked and accepted == true then
        finish_blow_status = "Wide finisher fallback accepted"
    else
        finish_blow_status = "Wide finisher fallback was not accepted"
        if not invoked then
            warn_once("finish-blow:fallback-call", "requestWideFinishBlow failed: " .. tostring(accepted))
        end
    end
end

local function update_auto_finish_blow()
    if not settings.auto_finish_blow then
        finish_blow_was_ready = false
        finish_blow_input_phase = nil
        finish_blow_fallback_attempted = false
        finish_blow_status = "Off"
        return
    end

    capture_driver(PUZZLE_DRIVER)
    capture_driver(FINISH_BLOW_DRIVER)
    local driver = get_driver(PUZZLE_DRIVER)
    if driver == nil then
        finish_blow_was_ready = false
        finish_blow_input_phase = nil
        finish_blow_status = "Waiting for gameplay"
        return
    end

    local can_finish = cached_method(
        "finish-blow:can-from-input",
        PUZZLE_DRIVER,
        { "canFinishTargetFromInput()" }
    )
    local ready_ok, ready = call_method(
        can_finish,
        driver,
        PUZZLE_DRIVER .. ".canFinishTargetFromInput()"
    )
    if not ready_ok or type(ready) ~= "boolean" then
        finish_blow_was_ready = false
        finish_blow_status = "Finish readiness unavailable"
        return
    end
    if not ready then
        finish_blow_was_ready = false
        finish_blow_input_phase = nil
        finish_blow_fallback_attempted = false
        finish_blow_status = "Waiting for an RT finisher prompt"
        return
    end

    if finish_blow_was_ready then
        if finish_blow_input_phase == nil
            and not finish_blow_fallback_attempted
            and frame - finish_blow_start_frame >= FINISH_BLOW_FALLBACK_DELAY_FRAMES then
            finish_blow_fallback_attempted = true
            try_wide_finish_blow_fallback()
        elseif finish_blow_input_phase == nil and not finish_blow_fallback_attempted then
            finish_blow_status = "RT finisher ready"
        end
        return
    end

    finish_blow_was_ready = true
    finish_blow_start_frame = frame
    finish_blow_fallback_attempted = false

    local command_hash = resolve_finish_blow_command()
    if command_hash == nil then
        finish_blow_status = "FinishBlow input is unavailable"
        warn_once("finish-blow-command", "PlayerInputCommand.FinishBlowHash is unavailable")
        finish_blow_start_frame = frame - FINISH_BLOW_FALLBACK_DELAY_FRAMES
        return
    end
    if not install_finish_blow_input_hooks() then
        finish_blow_status = "RT input hooks unavailable; see REFramework log"
        finish_blow_start_frame = frame - FINISH_BLOW_FALLBACK_DELAY_FRAMES
        return
    end

    finish_blow_input_phase = "trigger"
    finish_blow_status = "Sending RT finisher input"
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
        next_hack_attempt_frame = 0
        hack_status = "Off"
        return
    end

    capture_driver(PUZZLE_DRIVER)
    local driver = get_driver(PUZZLE_DRIVER)
    if driver == nil then
        last_hack_target = nil
        hack_attempted_target = nil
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
        next_hack_attempt_frame = 0
        hack_status = "Waiting for a locked hack target"
        return
    end
    if target ~= last_hack_target then
        last_hack_target = target
        hack_attempted_target = nil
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
        if not can_hack_ok or can_hack ~= true then
            hack_status = "Auto-Hack unavailable for this target"
            return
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

local function draw_ui()
    local changed, value = imgui.checkbox("Auto RT finisher", settings.auto_finish_blow)
    if changed then
        settings.auto_finish_blow = value
        finish_blow_was_ready = false
        finish_blow_input_phase = nil
    end
    imgui.text("RT finisher: " .. finish_blow_status)

    changed, value = imgui.checkbox("Auto-Hack locked target", settings.auto_hack)
    if changed then
        settings.auto_hack = value
        last_hack_target = nil
        hack_attempted_target = nil
        next_hack_attempt_frame = 0
    end
    imgui.text("Auto-Hack: " .. hack_status)
end

if reframework:get_game_name() ~= GAME_NAME then
    warn_once("game", "This script is intended for PRAGMATA; current game is not supported.")
    return
end

re.on_application_entry("UpdateBehavior", function()
    frame = frame + 1
    if finish_blow_input_phase == "trigger" then
        finish_blow_input_phase = "release"
    elseif finish_blow_input_phase == "release" then
        finish_blow_input_phase = nil
    end
    update_auto_finish_blow()
    update_auto_hack()
end)

re.on_draw_ui(draw_ui)

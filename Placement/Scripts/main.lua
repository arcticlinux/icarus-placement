local CLASS = "/Game/BP/Behaviours/Actionable/BP_ActionableBehaviour_DeployableBase"
    .. ".BP_ActionableBehaviour_DeployableBase_C"

local placement = { grid = nil, floor = nil, enabled = true }
Placement = placement

local function log(text)
    print("[Placement] " .. text .. "\n")
end

local function is_valid(object)
    return object ~= nil and object.IsValid ~= nil and object:IsValid()
end

local function wrap_angle(angle)
    return (angle + 180) % 360 - 180
end

local config = {}
local settings_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*[/\\])Scripts[/\\]") or "./"
local chunk, load_error = loadfile(settings_dir .. "config.lua")
if chunk then
    local ok, own = pcall(chunk)
    if ok and type(own) == "table" then
        for name, value in pairs(own) do config[name] = value end
    else
        log("config.lua: " .. tostring(own))
    end
elseif load_error and not tostring(load_error):find("No such file", 1, true) then
    log("config.lua: " .. tostring(load_error))
end

for _, found in ipairs(FindAllOf("UserWidget") or {}) do
    local name = is_valid(found) and found:GetFName():ToString() or ""
    if name:find("PlacementHud", 1, true) == 1 and found:IsInViewport() then found:RemoveFromParent() end
end

local ANGLE_FILE = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]Scripts[/\\]") or ".") .. "/angle.txt"

local function load_angle()
    local file = io.open(ANGLE_FILE, "r")
    if not file then return nil end
    local value = tonumber(file:read("*l"))
    file:close()
    return value
end

local function save_angle(value)
    local file = io.open(ANGLE_FILE, "w")
    if not file then return end
    file:write(tostring(value), "\n")
    file:close()
end

placement.angle = load_angle()

local function remember_angle(behaviour)
    local id = behaviour:GetFullName()
    if id ~= placement.behaviour_id then
        placement.behaviour_id = id
        if placement.angle ~= nil and behaviour.AngleSnapAmount ~= placement.angle then
            behaviour.AngleSnapAmount = placement.angle
        end
        return
    end
    local current = behaviour.AngleSnapAmount
    if current ~= placement.angle then
        placement.angle = current
        save_angle(current)
    end
end

local function find_floor_tile()
    local floor = placement.floor
    if not is_valid(floor) then return nil end
    local class = floor:GetClass():GetFName():ToString()
    if class:find("Landscape") or class:find("Terrain") then return nil end
    return floor
end

local function find_wall_normal()
    local normal = placement.normal
    if not normal or math.abs(normal.Z) > 0.5 then return nil end
    local length = math.sqrt(normal.X * normal.X + normal.Y * normal.Y)
    if length < 0.01 then return nil end
    return normal.X / length, normal.Y / length
end

local function lock_yaw(preview, angle)
    if type(angle) ~= "number" or angle <= 0 then return end
    local rotation = preview:K2_GetActorRotation()
    local floor = find_floor_tile()
    local base = floor and floor:K2_GetActorRotation().Yaw or 0
    local snapped = wrap_angle(base + math.floor((rotation.Yaw - base) / angle + 0.5) * angle)
    if math.abs(wrap_angle(snapped - rotation.Yaw)) > 0.05 then
        preview:K2_SetActorRotation({ Pitch = rotation.Pitch, Yaw = snapped, Roll = rotation.Roll }, true)
    end
end

local function get_bounds(actor)
    local origin, extent = {}, {}
    actor:GetActorBounds(true, origin, extent, false)
    if extent.X == nil or extent.X <= 0 then actor:GetActorBounds(false, origin, extent, false) end
    return origin, extent
end

local function find_mesh_part(preview)
    local key = preview:GetFullName()
    if placement.mesh_key == key and is_valid(placement.mesh) then return placement.mesh end
    placement.mesh_key, placement.mesh = key, nil
    local root = preview:K2_GetRootComponent()
    local parts, children = { root }, {}
    root:GetChildrenComponents(true, children)
    for _, child in ipairs(children) do parts[#parts + 1] = child:get() end
    for _, part in ipairs(parts) do
        if is_valid(part) and part:GetClass():GetFName():ToString() == "StaticMeshComponent" then
            placement.mesh = part
            return part
        end
    end
    return nil
end

local function get_ghost_bounds(preview)
    local ok, origin, extent = pcall(function ()
        local part = find_mesh_part(preview)
        if not part then return nil end
        local o, e = {}, {}
        StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):GetComponentBounds(part, o, e, {})
        if type(e.X) ~= "number" or e.X <= 0 then return nil end
        return o, e
    end)
    if ok and origin then return origin, extent end
    return get_bounds(preview)
end

local function snap_to_grid(preview)
    local location, rotation = preview:K2_GetActorLocation(), preview:K2_GetActorRotation()

    preview:K2_SetActorRotation({ Pitch = rotation.Pitch, Yaw = 0, Roll = rotation.Roll }, true)
    local flat_origin = get_ghost_bounds(preview)
    preview:K2_SetActorRotation({ Pitch = rotation.Pitch, Yaw = rotation.Yaw, Roll = rotation.Roll }, true)
    local cos_yaw, sin_yaw = math.cos(math.rad(rotation.Yaw)), math.sin(math.rad(rotation.Yaw))
    local pivot_x = (flat_origin.X - location.X) * cos_yaw - (flat_origin.Y - location.Y) * sin_yaw
    local pivot_y = (flat_origin.X - location.X) * sin_yaw + (flat_origin.Y - location.Y) * cos_yaw

    local wall_x, wall_y = find_wall_normal()
    if wall_x then

        local pivot_z = flat_origin.Z - location.Z
        local across_x, across_y = -wall_y, wall_x
        local size = placement.grid
        local centre_x, centre_y = location.X + pivot_x, location.Y + pivot_y
        local along = centre_x * across_x + centre_y * across_y
        local depth = centre_x * wall_x + centre_y * wall_y
        local gridded = math.floor(along / size + 0.5) * size
        local height = math.floor((location.Z + pivot_z) / size + 0.5) * size
        local x = gridded * across_x + depth * wall_x - pivot_x
        local y = gridded * across_y + depth * wall_y - pivot_y
        local z = height - pivot_z
        if math.abs(x - location.X) > 0.05 or math.abs(y - location.Y) > 0.05 or math.abs(z - location.Z) > 0.05 then
            preview:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, {}, true)
        end
        return
    end
    local origin_x, origin_y, axis = 0, 0, 0
    local floor = find_floor_tile()
    if floor then
        local centre = get_bounds(floor)
        origin_x, origin_y, axis = centre.X, centre.Y, floor:K2_GetActorRotation().Yaw
    end
    local forward = { X = math.cos(math.rad(axis)), Y = math.sin(math.rad(axis)) }
    local right = { X = -forward.Y, Y = forward.X }
    local rel_x, rel_y = location.X + pivot_x - origin_x, location.Y + pivot_y - origin_y
    local size = placement.grid
    local along = math.floor((rel_x * forward.X + rel_y * forward.Y) / size + 0.5) * size
    local across = math.floor((rel_x * right.X + rel_y * right.Y) / size + 0.5) * size
    local x = origin_x + along * forward.X + across * right.X - pivot_x
    local y = origin_y + along * forward.Y + across * right.Y - pivot_y
    if math.abs(x - location.X) > 0.05 or math.abs(y - location.Y) > 0.05 then
        preview:K2_SetActorLocation({ X = x, Y = y, Z = location.Z }, false, {}, true)
    end
end

local HUD_NAME = "PlacementHud"
local hud = {}

local function create_widget(class, owner)
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), owner)
end

local function build_panel()
    local player = FindFirstOf("PlayerController")
    if not is_valid(player) then return false end
    local widget = StaticConstructObject(
        StaticFindObject("/Script/UMG.UserWidget"), player, FName(HUD_NAME .. math.floor(os.clock() * 1000)))
    widget.WidgetTree = create_widget("WidgetTree", widget)
    local canvas = create_widget("CanvasPanel", widget.WidgetTree)
    widget.WidgetTree.RootWidget = canvas
    local middle_left = { Minimum = { X = 0, Y = 0.5 }, Maximum = { X = 0, Y = 0.5 } }
    local function place_child(child, x, width, height)
        local slot = canvas:AddChildToCanvas(child)
        slot:SetAnchors(middle_left)
        slot:SetAlignment({ X = 0, Y = 0.5 })
        slot:SetPosition({ X = x, Y = 0 })
        slot:SetSize({ X = width, Y = height })
    end
    local back = create_widget("Image", canvas)
    back:SetColorAndOpacity({ R = 0, G = 0, B = 0, A = 0.6 })
    back:SetVisibility(3)
    place_child(back, 16, 270, 70)
    local block = create_widget("TextBlock", canvas)
    local style = block.Font
    style.Size = 11
    block:SetFont(style)
    block:SetColorAndOpacity({ SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 }, ColorUseRule = 0 })
    block:SetVisibility(3)
    place_child(block, 24, 254, 56)
    widget:AddToViewport(90)
    hud.widget, hud.block, hud.shown = widget, block, nil
    return true
end

local function watch_panel()
    ExecuteWithDelay(400, function ()
        ExecuteInGameThread(function ()
            if placement.frames ~= hud.checked then
                hud.checked = placement.frames
                return watch_panel()
            end
            placement.placing, hud.watching = false, false
            if is_valid(hud.widget) then hud.widget:SetVisibility(1) end
        end)
    end)
end

local function show_panel()
    if not placement.placing then return end
    local ok, err = pcall(function ()
        if not (is_valid(hud.widget) and is_valid(hud.block)) and not build_panel() then return end
        hud.widget:SetVisibility(3)
        if not hud.watching then
            hud.watching, hud.checked = true, placement.frames
            watch_panel()
        end
        local text = string.format("Placement\n%s (on/off): %s\n%s (%s): %d", placement.toggle_label,
            placement.enabled and "on" or "off", placement.grid_label, placement.grid_range, placement.grid or 0)
        if text == hud.shown then return end
        hud.shown = text
        hud.block:SetText(FText(text))
    end)
    if not ok and not hud.failed then
        hud.failed = true
        log("panel error: " .. tostring(err))
    end
end

local function handle_frame(self)
    placement.placing = true
    placement.frames = (placement.frames or 0) + 1
    show_panel()
    local ok, err = pcall(function ()
        if not placement.enabled then return end
        local behaviour = self:get()
        if not is_valid(behaviour) then return end
        remember_angle(behaviour)
        local preview = behaviour.PreviewActor

        if not is_valid(preview) or behaviour.IsRotating then return end
        if not find_wall_normal() then lock_yaw(preview, behaviour.AngleSnapAmount) end
        if placement.grid then snap_to_grid(preview) end
    end)
    if not ok and err ~= placement.last_error then
        placement.last_error = err
        log("error: " .. tostring(err))
    end
end

function placement.handle_hook(name, self, ...)
    if name == "GetPreviewMeshPlacement" then
        local args = { ... }
        pcall(function ()
            local floor = args[3]:get()
            placement.floor = is_valid(floor) and floor or nil
            local normal = args[2]:get()
            placement.normal = { X = normal.X, Y = normal.Y, Z = normal.Z }
        end)
    elseif name == "CheckValidPlacement" then
        handle_frame(self)
    end
end

local function register_hooks()
    if PlacementHooked then return end
    PlacementHooked = true
    for _, name in ipairs({ "GetPreviewMeshPlacement", "CheckValidPlacement" }) do
        local ok, err = pcall(RegisterHook, CLASS .. ":" .. name,
            function (self, ...) Placement.handle_hook(name, self, ...) end)
        if not ok then
            PlacementHooked = false
            log("hook " .. name .. " failed: " .. tostring(err))
        end
    end
end

register_hooks()
if not PlacementHooked then
    NotifyOnNewObject(CLASS, function () ExecuteWithDelay(500, function () ExecuteInGameThread(register_hooks) end) end)
end

local KEY_NAMES = {
    INSERT = "INS", MOUSE3 = "MIDDLE_MOUSE_BUTTON", MOUSE4 = "XBUTTON_ONE", MOUSE5 = "XBUTTON_TWO",
    NUMPADDIVIDE = "DIVIDE", NUMPADMULTIPLY = "MULTIPLY", NUMPADADD = "ADD", NUMPADSUBTRACT = "SUBTRACT",
    NUMPADDECIMAL = "DECIMAL",
}
local DIGIT_NAMES = { "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }
for digit = 0, 9 do
    KEY_NAMES["NUMPAD" .. digit] = "NUM_" .. DIGIT_NAMES[digit + 1]
end
local PANEL_NAMES = {
    NUMPADDIVIDE = "Numpad /", NUMPADMULTIPLY = "Numpad *", NUMPADADD = "Numpad +", NUMPADSUBTRACT = "Numpad -",
    NUMPADDECIMAL = "Numpad .",
}
for digit = 0, 9 do
    PANEL_NAMES["NUMPAD" .. digit] = "Numpad " .. digit
end

local function parse_hotkey(combo)
    local key, modifiers = nil, {}
    for word in combo:upper():gmatch("[^+%-%s]+") do
        if word == "CTRL" or word == "SHIFT" or word == "ALT" then
            modifiers[#modifiers + 1] = ModifierKey[word == "CTRL" and "CONTROL" or word]
        elseif key == nil and Key[KEY_NAMES[word] or word] ~= nil then
            key = Key[KEY_NAMES[word] or word]
        else
            return nil, "cannot read " .. word
        end
    end
    if key == nil then return nil, "no key" end
    return key, modifiers
end

local function format_hotkey(combo)
    local words = {}
    for word in combo:gmatch("[^+%-%s]+") do
        words[#words + 1] = PANEL_NAMES[word:upper()] or word
    end
    return table.concat(words, "-")
end

local function bind_hotkey(setting, callback)
    local combo = config[setting]
    if type(combo) ~= "string" or combo == "" then return end
    local key, modifiers = parse_hotkey(combo)
    if not key then
        log(setting .. " = \"" .. combo .. "\": " .. tostring(modifiers))
        return
    end
    if #modifiers > 0 then RegisterKeyBind(key, modifiers, callback) else RegisterKeyBind(key, callback) end
end

local sizes = type(config.grid_sizes) == "table" and config.grid_sizes or { 5, 10, 20, 30, 40 }
local range = { "0" }
for _, size in ipairs(sizes) do range[#range + 1] = tostring(size) end
placement.toggle_label = format_hotkey(tostring(config.toggle_key))
placement.grid_label = format_hotkey(tostring(config.grid_key))
placement.grid_range = table.concat(range, "/")
placement.grid_index = 0

bind_hotkey("grid_key", function ()
    placement.grid_index = (placement.grid_index + 1) % (#sizes + 1)
    placement.grid = sizes[placement.grid_index]
    show_panel()
    log("grid " .. tostring(placement.grid or "off"))
end)

bind_hotkey("toggle_key", function ()
    placement.enabled = not placement.enabled
    show_panel()
    log(placement.enabled and "on" or "off")
end)

log("loaded")

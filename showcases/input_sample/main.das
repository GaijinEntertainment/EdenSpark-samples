require engine.core
require debug_ui


let gamepadButtonNames <- [
    (GamepadButton.Up, "Up"),
    (GamepadButton.Down, "Down"),
    (GamepadButton.Left, "Left"),
    (GamepadButton.Right, "Right"),
    (GamepadButton.Back, "Back"),
    (GamepadButton.L3, "L3"),
    (GamepadButton.R3, "R3"),
    (GamepadButton.A, "A"),
    (GamepadButton.B, "B"),
    (GamepadButton.X, "X"),
    (GamepadButton.Y, "Y"),
    (GamepadButton.LeftBumper, "LB"),
    (GamepadButton.RightBumper, "RB"),
    (GamepadButton.LeftTrigger, "LT"),
    (GamepadButton.RightTrigger, "RT")
]

def get_gamepad_buttons(buttons : GamepadButtons) : string {
    var names = ""
    for (entry in gamepadButtonNames) {
        if ((buttons & entry._0) != bitfield(0)) {
            names += "{entry._1} "
        }
    }
    return names
}

def has_gamepad_button(buttons : GamepadButtons) : bool {
    for (entry in gamepadButtonNames) {
        if ((buttons & entry._0) != bitfield(0)) {
            return true
        }
    }
    return false
}


let actionSetName = "input_demo"

def register_input_actions() {
    // Define actions once during initialization. Device bindings can change without changing code that queries the action.
    add_and_activate_action_set(actionSetName, {
        // Button Actions: Query buttons with is_action_pressed, is_action_just_pressed, or is_action_just_released.
        // Use the edge queries for one-shot work; use the held query for continuous work.

        // Jump can be used as a one-shot command; start it from is_action_just_pressed.
        "jump" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.Space)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.A)]
            )
        ),
        // Button action for firing or a quick melee attack that triggers once on press.
        "fire" => Action(
            buttonActions = ButtonAction(
                mouseButtons = [MouseButtonInput(idx = MouseButton.Left)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.RightTrigger)]
            )
        ),
        // Button action for interaction prompts such as pickup, talk, use, or confirm actions.
        "interact" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.E)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.X)]
            )
        ),
        // Sprint is a held modifier for movement, not a one-shot action; use is_action_pressed.
        "sprint" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.LShift)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.LeftBumper)]
            )
        ),
        // Crouch can be held or toggled by reacting to its just-pressed edge.
        "crouch" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.C)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.RightBumper)]
            )
        ),
        // Button action for toggling a pause/menu state, typically used for a non-engine-reserved shortcut.
        // Escape and gamepad Start are reserved by the engine; use Tab and Back for pause.
        "pause" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.Tab)],
                gamepadButtons = [GamepadButtonInput(idx = GamepadButton.Back)]
            )
        ),
        // Button action for a manual save shortcut or other one-shot command input.
        "save" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx = KeyCode.S, modifier = KeyboardShifts.Ctrl)]
            )
        ),

        // Trigger Actions: Query their value with get_action_axis. They produce a non-negative value,
        // usually in [0, 1], for charge, throttle, pressure, or other positive input.
        // You can also use is_action_pressed for active/inactive state, or is_action_just_* functions
        // to detect when the trigger leaves or returns to zero.

        // Charge action for abilities, throttles, or any input whose strength grows while held.
        "charge" => Action(
            triggerActions = TriggerAction(
                keyboardTriggers = [KeyboardTriggerInput(maxIdx = KeyCode.F)],
                mouseTriggers = [MouseTriggerInput(maxIdx = MouseButton.Right)],
                gamepadTriggers = [GamepadTriggerInput(
                    maxIdx = GamepadButton.LeftTrigger,
                    axisIdx = GamepadAxis.LTrigger,
                    deadZone = 0.08f,
                )]
            )
        ),

        // Axis Actions: Query their value with get_action_axis. They produce a signed value for zoom,
        // scrolling, steering, or any input with negative and positive directions.
        // Use is_action_pressed to check for a nonzero value, or is_action_just_* functions
        // to detect when the axis starts or stops producing a value.

        // Zoom action for camera distance, scope level, or any continuous value controlled in both directions.
        "zoom" => Action(
            axisActions = AxisAction(
                stickAxis = [GamepadAxisInput(idx = GamepadAxis.LRTrigger, deadZone = 0.08f)],
                mouseMoveAxis = [MouseMoveAxisInput(idx = MouseMoveAxis.Wheel, sensitivity = 0.01f)]
            )
        ),
        // Discrete axes are useful for menus: each key, D-pad direction contributes -1 or 1.
        "menu_scroll" => Action(
            axisActions = AxisAction(
                keyboardAxis = [KeyboardBtnAxisInput(negativeIdx = KeyCode.Next, positiveIdx = KeyCode.Prior)],
                gamepadAxis = [GamepadBtnAxisInput(negativeIdx = GamepadButton.Down, positiveIdx = GamepadButton.Up)],
            )
        ),
        // One signed axis covers previous (-1) and next (+1) weapon, inventory, or tab selection.
        "weapon_cycle" => Action(
            axisActions = AxisAction(
                keyboardAxis = [KeyboardBtnAxisInput(negativeIdx = KeyCode.Minus, positiveIdx = KeyCode.Equals)],
                gamepadAxis = [GamepadBtnAxisInput(negativeIdx = GamepadButton.Left, positiveIdx = GamepadButton.Right)],
                mouseAxis = [MouseBtnAxisInput(negativeIdx = MouseButton.WheelDown, positiveIdx = MouseButton.WheelUp)]
            )
        ),

        // Joystick Actions: Query their value with get_action_vector2. They produce a signed 2D vector
        // for movement, aiming, steering, or any two-dimensional direction.
        // Use is_action_pressed to check whether the vector is nonzero, or is_action_just_* functions
        // to detect when the direction leaves or returns to zero.

        // Move action for WASD, D-pad, or left stick movement. The vector is normalized to a maximum length of 1.
        "move" => Action(
            joystickActions = JoystickAction(
                keyboardDPads = [KeyboardDPadInput(leftIdx = KeyCode.A, rightIdx = KeyCode.D, upIdx = KeyCode.W, downIdx = KeyCode.S)],
                gamepadDPads = [GamepadDPadInput(leftIdx = GamepadButton.Left, rightIdx = GamepadButton.Right, upIdx = GamepadButton.Up, downIdx = GamepadButton.Down)],
                sticks = [GamepadStickInput(
                    xIdx = GamepadAxis.LThumbH,
                    yIdx = GamepadAxis.LThumbV,
                    deadZoneX = 0.18f,
                    deadZoneY = 0.18f,
                )]
            )
        ),

        // Pointer Actions: Query their value with get_action_vector2. Use Delta for frame-local look or aim,
        // and consume it in on_update rather than once per fixed physics step.
        // is_action_pressed checks for nonzero movement; is_action_just_* detect movement starting or stopping.
        // These edge queries are not reliable for Accumulate pointers, which represent an absolute position.

        // Look action for mouse or right stick camera control. The vector is a delta movement, not an absolute position.
        "look" => Action(
            pointerActions = PointerAction(
                valueType = ValueType.Delta,
                mouse = MouseInput(active = true, sensitivity = 0.01f),
                gamepadPointers = [GamepadPointerInput(
                    xIdx = GamepadAxis.RThumbH,
                    yIdx = GamepadAxis.RThumbV,
                    isYInverted = true,
                    deadZoneX = 0.18f,
                    deadZoneY = 0.18f,
                    sensitivity = 2f,
                )]
            )
        ),
        // Accumulate keeps absolute mouse position for a cursor or UI pointer, not camera look.
        // is_action_just_pressed and is_action_just_released cannot be used for Accumulate value types.
        "cursor" => Action(
            pointerActions = PointerAction(
                valueType = ValueType.Accumulate,
                mouse = MouseInput(active = true)
            )
        ),
    })
}


[export]
def on_initialize() {
    // Create a camera to view the debug text.
    add_component(create_node(), new Camera(backgroundColor = float3(0.035, 0.055, 0.06)))

    // Initialize the debug text system and display instructions.
    init_debug_text()
    set_debug_title(0, "CROSS-DEVICE INPUT")
    set_debug_info(1, "This sample shows how to query input from multiple devices using the same gameplay API.")
    set_debug_section(2, "01  RAW DEVICE EVENTS")
    set_debug_info(3, "The command buffer reports keyboard, mouse and gamepad input events.")
    set_debug_info(4, "Read per-key data, cursor movement, button states, sticks and triggers.")
    set_debug_section(5, "RECENT EVENTS")
    set_debug_section(14, "02  ACTION SET")
    set_debug_info(15, "The Action Set describes gameplay intent rather than raw device events.")
    set_debug_info(16, "It is device-agnostic, so controls can be remapped without code changes.")
    set_debug_info(17, "Query actions for button, trigger, axis, joystick and pointer input.")
    set_debug_info(18, "Activated at initialization, these names give the same API across devices.")
    set_debug_info(19, "See the code for the action set definition and its device bindings.")
    set_debug_section(20, "LIVE ACTION STATE")
    set_debug_live_value(21, "")
    set_debug_live_value(22, "")
    set_debug_live_value(23, "")
    set_debug_live_value(24, "Last action: none")

    // Register the action set and its bindings for gameplay queries.
    register_input_actions()

    show_mouse_cursor(true)
}


[export]
def on_update() {
    // 01. Raw device events
    // Raw commands are individual device events. Use this path when you need exact device data,
    // event order, key identity, character codes, mouse coordinates, or gamepad bitmasks.
    // For gameplay purposes, prefer the following named actions, as they allow controls to remain remappable across devices
    // (keyboard, mouse and gamepad) without changing the game logic.
    for (cmd in get_input_command_buffer()) {
        // The command buffer is a variant stream: match only the event types your system needs.
        match (cmd) {
            // Keyboard events report key presses and releases, including character codes for text input.
            if (RawKeyboardInputEvent(kind = RawKeyboardInputEventKind.KeyDown, buttonIdx = $v(buttonIdx), charCode = $v(charCode), repeat = $v(repeat))) {
                // charCode == 0 is a valid key press with no printable character (e.g. arrows, F-keys)
                let charInfo = charCode == 0u ? "no character" : "character code {charCode}"
                add_debug_line("KBD DOWN  {charInfo}  | key {buttonIdx}  | repeat {repeat}")
            }
            if (RawKeyboardInputEvent(kind = RawKeyboardInputEventKind.KeyUp, buttonIdx = $v(buttonIdx))) {
                add_debug_line("KBD UP  key {buttonIdx} ({int(buttonIdx)})")
            }

            // Mouse events report button presses, releases, movement, and wheel deltas.
            if (RawMouseInputEvent(kind = RawMouseInputEventKind.MouseDown, buttonIdx = $v(buttonIdx), absolutePosition = $v(position))) {
                add_debug_line("MOUSE DOWN  {buttonIdx}  at {position}")
            }
            if (RawMouseInputEvent(kind = RawMouseInputEventKind.MouseUp, buttonIdx = $v(buttonIdx), absolutePosition = $v(position))) {
                add_debug_line("MOUSE UP  {buttonIdx}  at {position}")
            }
            if (RawMouseInputEvent(kind = RawMouseInputEventKind.MouseMove, absolutePosition = $v(position), deltaPosition = $v(delta))) {
                add_debug_line("MOUSE MOVE  {position}  delta {delta}")
            }
            if (RawMouseInputEvent(kind = RawMouseInputEventKind.MouseWheel, wheel = $v(wheel))) {
                // Wheel input is an event delta, not a button that stays held.
                add_debug_line("MOUSE WHEEL  {wheel}")
            }

            // Gamepad events report button presses, releases, and analog stick/trigger values.
            if (match_type(type<RawGamepadInputEvent>, $v(gamepad))) {
                let hasButtons = has_gamepad_button(gamepad.buttonDownState) || has_gamepad_button(gamepad.buttonPressedState) || has_gamepad_button(gamepad.buttonReleasedState)
                let leftStick = gamepad.xyz
                let rightStick = gamepad.rxyz
                let slider = gamepad.slider
                if (hasButtons || leftStick != float3() || rightStick != float3() || slider != float2()) {
                    let eventText = build_string() $(var text) {
                        if (hasButtons) {
                            let down = get_gamepad_buttons(gamepad.buttonDownState)
                            let pressed = get_gamepad_buttons(gamepad.buttonPressedState)
                            let released = get_gamepad_buttons(gamepad.buttonReleasedState)
                            write(text, " Dwn:[{down}] Prs:[{pressed}] Rls:[{released}]")
                        }
                        if (leftStick != float3()) {
                            write(text, " LS({leftStick.x:0.2f},{leftStick.y:0.2f},{leftStick.z:0.2f})")
                        }
                        if (rightStick != float3()) {
                            write(text, " RS({rightStick.x:0.2f},{rightStick.y:0.2f},{rightStick.z:0.2f})")
                        }
                        if (slider != float2()) {
                            write(text, " Trg({slider.x:0.2f},{slider.y:0.2f})")
                        }
                    }
                    add_debug_line("GAMEPAD {gamepad.gamepadIndex}:{eventText}")
                }
            }
        }
    }

    // 02. Action Set
    // Actions describe intent rather than device events. The set was activated during initialization,
    // so these names now provide the same gameplay API regardless of the physical device used.
    // Edge queries are true for one frame; is_action_pressed stays true while the input is active.
    for (actionName in get_action_names(actionSetName)) {
        continue if (actionName == "cursor") // cursor is an absolute position, not a delta or held input; skip edge queries
        if (is_action_just_pressed(actionName)) {
            set_debug_line(24, "Last action: {actionName} pressed")
        }
        if (is_action_just_released(actionName)) {
            set_debug_line(24, "Last action: {actionName} released")
        }
    }

    let jumpHeld = is_action_pressed("jump")
    let fireHeld = is_action_pressed("fire")
    let interactHeld = is_action_pressed("interact")
    let sprintHeld = is_action_pressed("sprint")
    let crouchHeld = is_action_pressed("crouch")
    let pauseHeld = is_action_pressed("pause")
    let saveHeld = is_action_pressed("save")

    let charge = get_action_axis("charge")
    let zoom = get_action_axis("zoom")
    let menuScroll = get_action_axis("menu_scroll")
    let weaponCycle = get_action_axis("weapon_cycle")

    let move = get_action_vector2("move")
    let look = get_action_vector2("look")
    let cursor = get_action_vector2("cursor")

    set_debug_line(21, "JUMP:{jumpHeld} FIRE:{fireHeld} INTERACT:{interactHeld} SPRINT:{sprintHeld} CROUCH:{crouchHeld} PAUSE:{pauseHeld} SAVE:{saveHeld}")
    set_debug_line(22, "CHARGE {charge:0.2f}    ZOOM {zoom:0.2f}    MENU SCROLL {menuScroll:0.2f}    WEAPON CYCLE {weaponCycle:0.2f}")
    set_debug_line(23, "MOVE {move}    LOOK {look}    CURSOR {cursor}")
}

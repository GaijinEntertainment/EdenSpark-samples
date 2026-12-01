require engine.core

let LINES_COUNT = 25
let EVENT_LINES_START = 6
let EVENT_LINES_END = 14

let TITLE_COLOR = float4(0.88, 0.96, 0.91, 1)
let SECTION_COLOR = float4(0.42, 0.9, 0.72, 1)
let BODY_COLOR = float4(0.75, 0.82, 0.8, 1)
let HIGHLIGHT_COLOR = float4(0.98, 0.79, 0.42, 1)

var debug_text_node : NodeId[LINES_COUNT]

def style_debug_text(node : NodeId; color : float4; fontSize : float = 0f) {
    if (fontSize != 0f) {
        set_text_font_size(node, fontSize)
    }
    set_text_color(node, color)
}

def get_debug_text_position(index : int) : float2 {
    if (index == 0) {
        return float2(60, 32)
    }
    if (index == 1) {
        return float2(60, 82)
    }
    if (index <= 13) {
        var y = 145f + float(index - 2) * 34f
        if (index > 2) {
            y += 16f
        }
        if (index >= 5) {
            y += 29f
        }
        if (index > 5) {
            y += 16f
        }
        return float2(60, y)
    }
    if (index <= 19) {
        let y = 145f + float(index - 14) * 38f + (index > 14 ? 12f : 0f)
        return float2(900, y)
    }
    let y = 410f + float(index - 20) * 38f + (index > 20 ? 12f : 0f)
    return float2(900, y)
}

def init_debug_text() {
    for (node, i in debug_text_node, count()) {
        let position = get_debug_text_position(i)
        if (!valid(node)) {
            node = create_debug_text(position, TOP_LEFT_ANCHOR)
        } else {
            update_debug_text(node, "", position, TOP_LEFT_ANCHOR)
        }
        let isEventLine = i == EVENT_LINES_END - 2 || i == EVENT_LINES_END - 1
        style_debug_text(node, isEventLine ? HIGHLIGHT_COLOR : BODY_COLOR, 13f)
    }
}

def set_debug_title(index : int; text : string) {
    set_debug_line(index, text)
    style_debug_text(debug_text_node[index], TITLE_COLOR, 30f)
}

def set_debug_section(index : int; text : string) {
    set_debug_line(index, text)
    style_debug_text(debug_text_node[index], SECTION_COLOR, 22f)
}

def set_debug_info(index : int; text : string) {
    set_debug_line(index, text)
    style_debug_text(debug_text_node[index], BODY_COLOR, 15f)
}

def set_debug_live_value(index : int; text : string) {
    set_debug_line(index, text)
    style_debug_text(debug_text_node[index], HIGHLIGHT_COLOR, 13f)
}

def add_debug_line(text : string) {
    for (i in range(EVENT_LINES_START, EVENT_LINES_END - 1)) {
        let nextText = (get_component(debug_text_node[i + 1], type<UIText>)).text
        update_debug_text(debug_text_node[i], nextText)
    }

    update_debug_text(debug_text_node[EVENT_LINES_END - 1], text)
}

def set_debug_line(index : int; text : string) {
    update_debug_text(debug_text_node[index], text)
}

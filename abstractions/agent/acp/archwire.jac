graph layers {
    held | said | tools | line | worker;
}

graph import {
    held ++> line { held_at, text_at, take_at }
    held ++> tools { held_at, take_at }
    held ++> worker { held_at, take_at, text_at }
    said ++> tools { blocks_of }
    said ++> line { way_in }
    said ++> worker {
        blocks_of,
        choices_of,
        option_of,
        output_of,
        text_of,
        tokens_of,
        way_in,
    }
    tools ++> worker {
        TOOL_ASKED,
        is_own,
        offer_tools,
        tool_done,
        tool_rooms,
        tool_servers,
        withdraw_tools,
    }
    line ++> worker {
        ERROR_LATE,
        ERROR_LOST,
        Halted,
        gates,
        line_free,
        LINE_PUT,
        LINE_TICK,
        failure,
        line_ask,
        line_call,
        line_end,
        line_hello,
        line_of,
        line_send,
        line_up,
        line_why,
        mail,
        programs,
        spec_dir,
        spec_name,
    }
}

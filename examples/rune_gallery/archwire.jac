graph layers {
    main
        | pages.events
        | pages.widgets
        | pages.overlays
        | pages.panels
        | pages.inputs
        | pages.shell
        | pages.media;
}

graph spaces {
    space gallery: native { entry main; }
    app gallery { run gallery; }
}

graph import {
    pages.events ++> main { events_page }
    pages.widgets ++> main { widgets_page }
    pages.overlays ++> main { overlays_page }
    pages.panels ++> main { panels_page }
    pages.inputs ++> main { inputs_page }
    pages.shell ++> main { shell_page }
    pages.media ++> main { media_page }
}

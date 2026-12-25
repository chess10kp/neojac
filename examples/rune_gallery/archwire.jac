graph layers {
    basics | forms | views | gallery;

    """The gallery's pages, one module for each rune_api module."""
    layer pages { pages.*; }
}

graph spaces {
    space basics: native { entry basics; }
    space forms: native { entry forms; }
    space views: native { entry views; }
    app basics { run basics; }
    app forms { run forms; }
    app views { run views; }
}

graph import {
    """Each app shows the pages of its area."""
    edge Pages: pages --> basics | forms | views;

    gallery ++> basics { Gallery }
    gallery ++> forms { Gallery }
    gallery ++> views { Gallery }
    pages.events ++> basics { events_page }
    pages.widgets ++> basics { widgets_page }
    pages.shell ++> basics { shell_page }
    pages.inputs ++> forms { inputs_page }
    pages.overlays ++> forms { overlays_page }
    pages.panels ++> views { panels_page }
    pages.media ++> views { media_page }
}

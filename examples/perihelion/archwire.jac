graph layers {
    main | disk | camera | source | page;
}

graph spaces {
    space orbit: native { entry main; }
    space sky: browser { entry page; }
    space bake: native { source; }
    app perihelion { run orbit; }
    app observatory { run bake; serve sky; }
}

graph import {
    disk ++> main | source { build }
    camera ++> main | page { Camera, notes }
    source ++> page { starlight }
}

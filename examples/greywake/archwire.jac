graph layers {
    regatta | terrain | tide | voyage | shore | main | beacon | pilot | film | passage;
}

graph spaces {
    space web: browser { entry main; terrain | tide | voyage | shore; }
    space races: native { regatta; }
    app greywake { run races; serve web; }
    space coast: native { entry pilot; }
    space tour: browser { entry passage; }
    space bake: native { film; }
    app passage { run bake; serve tour; }
    app beacon { run coast; }
}

graph import {
    beacon ++> pilot { run }
    beacon ++> film { record_tour }
    film ++> passage { crossing }
    regatta ++> main { board_race, race_inputs, Seat, Packet }
    terrain ++> shore { Cell, cell_at, ground, cell_id, SPAN }
    terrain ++> tide { cell_at, ground, cell_id, SPAN, FINE }
    tide ++> voyage { Basin, Contact }
    tide ++> main { Basin }
    voyage ++> main | shore { Voyage }
    shore ++> main { Harbor }
}

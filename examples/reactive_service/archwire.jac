graph layers {
    service | main | bench;
}

graph spaces {
    space tasks: native { entry main; service | bench; }
    app tasks { run tasks; }
}

graph import {
    service ++> main { open_service }
    service ++> bench { Task, TaskService, open_service }
    bench ++> main { benchmark }
}

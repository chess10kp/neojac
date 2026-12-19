graph layers {
    main;
}

graph spaces {
    space services: native { entry main; }
    app services { run services; }
}

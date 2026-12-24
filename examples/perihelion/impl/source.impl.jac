impl cook -> bytes {
    plan = WebGraph(1280, 720);
    build(plan);
    return plan.pack();
}

impl starlight -> File {
    return stars.serve();
}

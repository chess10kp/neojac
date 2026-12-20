impl load_cpython_space(space: str, dir: str) -> tuple[any, any, dict[str, str]] {
    sys_ = importlib.import_module("sys");
    sys_.path.insert(0, dir);
    manifest: dict[str, any] = {};
    with open(dir + "/@jac/space.json") as f {
        manifest = json.load(f);
    }
    modules: dict[str, str] = manifest["runtime_modules"];
    runtime = importlib.import_module(str(manifest["runtime"]));
    main = runtime.install(dir, False);
    jobs = importlib.import_module(modules["rt.stdjac.jobs"]);
    jobs.set_job_command(
        sys.orig_argv[0:len(sys.orig_argv) - len(sys.argv) + 1], space
    );
    return (main, jobs, modules);
}

impl run_cpython_space(
    space: str,
    dir: str,
    mine: list[str],
    port: Callable[[str, bytes, str, bool], tuple[int, bytes]],
) -> list[Scheduled] {
    (main, _, modules) = load_cpython_space(space, dir);
    remote = importlib.import_module(modules["rt.stdjac.remote"]);
    for sp in mine {
        remote.carry_in_process(sp, port);
    }
    its_port = main.in_process;
    carry_in_process(
        space,
        lambda (
            path: str, body: bytes, caller: str, trusted: bool
        ) -> tuple[int, bytes] {
            reply = its_port(path, body, caller, trusted);
            status: int = reply[0];
            got: bytes = reply[1];
            return (status, got);
        },
    );
    work: list[Scheduled] = [];
    for t in main.space_scheduled() {
        work.append(space_scheduled(t));
    }
    return work;
}

impl space_scheduled(t: any) -> Scheduled {
    name: str = t.name;
    every: float = t.every;
    work = t.run;
    return Scheduled(name=name, every=every, run=lambda { work() });
}

impl run_cpython_job(
    space: str, dir: str, name: str, input: any, note: Callable[[str, str], None]
) -> any {
    (_, jobs, _) = load_cpython_space(space, dir);
    theirs = importlib.import_module("json");
    out = jobs.run_job(name, theirs.loads(json.dumps(input)), note);
    return json.loads(str(theirs.dumps(out)));
}

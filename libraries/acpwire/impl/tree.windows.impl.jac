impl tree_kept(child: subprocess.Popen) -> int {
    job = CreateJobObjectW(0, 0);
    if job == 0 {
        return 0;
    }
    limits = bytearray(TREE_LIMITS_SIZE);
    limits[TREE_FLAGS_AT:TREE_FLAGS_AT + 4] = TREE_KILL_ON_CLOSE.to_bytes(4, "little");
    SetInformationJobObject(
        job, i32(TREE_LIMITS), __bytearray_data(limits), u32(TREE_LIMITS_SIZE)
    );
    held = OpenProcess(u32(TREE_JOINS), i32(0), u32(child.pid));
    joined = held != 0 and int(AssignProcessToJobObject(job, held)) != 0;
    if held != 0 {
        CloseHandle(held);
    }
    if not joined {
        CloseHandle(job);
        return 0;
    }
    return job;
}

impl tree_ended(child: subprocess.Popen, tree: int) {
    if tree != 0 {
        TerminateJobObject(tree, u32(1));
    } elif child.poll() is None {
        child.kill();
    }
    child.wait();
    if tree != 0 {
        while tree_active(tree) {
            time.sleep(TREE_LOOK);
        }
        CloseHandle(tree);
    }
}

impl tree_active(tree: int) -> bool {
    room = bytearray(TREE_COUNTS_SIZE);
    known = QueryInformationJobObject(
        tree, i32(TREE_COUNTS), __bytearray_data(room), u32(TREE_COUNTS_SIZE), 0
    );
    return int(known) != 0
        and int.from_bytes(room[TREE_ACTIVE_AT:TREE_ACTIVE_AT + 4], "little") != 0;
}

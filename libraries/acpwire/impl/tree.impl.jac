impl tree_kept(child: subprocess.Popen) -> int {
    return child.pid;
}

impl tree_ended(child: subprocess.Popen, tree: int) {
    if child.returncode is None {
        try {
            os.killpg(tree, signal.SIGKILL);
        } except OSError {}
        child.wait();
    }
}

impl show(path: str = "", args: list[str] | None = None) {
    p = plan();
    win = p.window;
    if p.app == "" {
        raise RuntimeError(
            "show() shows an app's page in a window, and this program is no app's: "
            "`neojac build <app>` builds an app's program",
        );
    }
    if win is None {
        raise RuntimeError(f"{p.app} has no page to show");
    }
    if len(_shown) > 0 {
        raise RuntimeError(f"{p.app} has shown its window: its program shows it once");
    }
    page = path if path != "" else win.page;
    if not page.startswith("/") {
        raise ValueError(
            f"show() takes the path of a page, from /, and was given '{path}'"
        );
    }
    _shown.append(True);
    if server_host().serves_window() {
        server_host().served();
        return;
    }
    server = started(p.app, args if args is not None else sys.argv[1:len(sys.argv)]);
    dev = os.environ.get(DEV_PAGE, "");
    url = dev.rstrip("/") + page if dev != "" else f"http://{server.at}{page}";
    threading.Thread(target=lambda { server.watch(); }, daemon=True).start();
    try {
        webwindow.show(
            url,
            win.title,
            win.width,
            win.height,
            win.min_width,
            win.min_height,
            titled_by_page=True,
            identifier=win.identifier,
        );
    } except OSError as e {
        server.end();
        sys.stderr.write(f"this app's window cannot be shown: {e}\n");
        sys.exit(1);
    }
    server.end();
}

impl started(app: str, args: list[str]) -> Server {
    ear = socket.socket(socket.AF_INET, socket.SOCK_STREAM);
    ear.bind(("127.0.0.1", 0));
    ear.listen(4);
    ear.settimeout(0.1);
    token = os.urandom(16).hex();
    env: dict[str, str] = {k: os.environ[k] for k in os.environ.keys()};
    env[SERVES_WINDOW] = f"{ear.getsockname()[1]}:{token}";
    child = subprocess.Popen([sys.executable] + args, env=env);
    link = heard(ear, token, child);
    ear.close();
    at = "";
    while link is not None and at == "" {
        said: str | None = None;
        try {
            said = link.line();
        } except OSError {
            said = None;
        }
        if said is None {
            link = None;
        } elif said.startswith("at ") {
            at = said[3:len(said)];
        }
    }
    if at == "" {
        child.wait();
        if child.returncode == 0 {
            sys.stderr.write(f"{app}: its server ended before it listened\n");
            ended(app, 1);
        }
        ended(app, child.returncode);
    }
    return Server(child=child, link=link, at=at);
}

impl heard(ear: any, token: str, child: subprocess.Popen) -> Link | None {
    while child.poll() is None {
        conn: any = None;
        try {
            (conn, _peer) = ear.accept();
        } except OSError {
            continue;
        }
        conn.settimeout(SERVER_SAYS);
        link = Link(sock=conn);
        said: str | None = None;
        try {
            said = link.line();
        } except OSError {
            said = None;
        }
        if said == token {
            conn.settimeout(None);
            return link;
        }
        conn.close();
    }
    return None;
}

impl Link.line -> str | None {
    while b"\n" not in self.kept {
        got: bytes = self.sock.recv(4096);
        if len(got) == 0 {
            return None;
        }
        self.kept += got;
    }
    (one, _mark, rest) = self.kept.partition(b"\n");
    self.kept = rest;
    return one.decode("utf-8");
}

impl Server.watch {
    link = self.link;
    while link is not None {
        said: str | None = None;
        try {
            said = link.line();
        } except OSError {
            said = None;
        }
        if said is None {
            link = None;
        } elif said == "again" {
            self.again = True;
        }
    }
    with self.held {
        if self.closing {
            return;
        }
        self.gone = True;
    }
    self.child.wait();
    if self.again {
        again_here();
    }
    ended(plan().app, self.child.returncode);
}

impl Server.end {
    gone = False;
    with self.held {
        self.closing = True;
        gone = self.gone;
    }
    link = self.link;
    if link is not None {
        try {
            link.sock.shutdown(socket.SHUT_RDWR);
        } except OSError {}
    }
    if gone {
        return;
    }
    try {
        self.child.wait(SERVER_ENDS);
    } except subprocess.TimeoutExpired {
        self.child.kill();
        self.child.wait();
    }
}

impl ended(app: str, status: int) {
    if status < 0 {
        sys.stderr.write(f"{app}: its server was stopped by signal {-status}\n");
    } elif status > 1 {
        sys.stderr.write(f"{app}: its server ended with status {status}\n");
    }
    sys.stdout.flush();
    sys.stderr.flush();
    os._exit(0 if status == 0 else 1);
}

impl again_here {
    sys.stdout.flush();
    sys.stderr.flush();
    os.execv(sys.executable, [sys.executable] + sys.argv[1:len(sys.argv)]);
}

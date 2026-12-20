impl SequenceClock.position(now: float, hz: int) -> float {
    if self.origin < 0.0 {
        self.origin = now;
    }
    return self.first + (now - self.origin) * hz / 1000.0;
}

impl GameView.listen(describe: any, command: any) {
    if self.listening {
        raise RuntimeError("GameView already connected");
    }
    self.describe = describe;
    self.command = command;
    self.attach();
}

impl GameView.fail(message: str) {
    self.failure = message or "Game stopped";
    self.attach();
    self.publish();
}

impl GameView.attach {
    if self.listening {
        return;
    }
    self.listening = True;
    if self.browser.parent is not self.browser {
        self.browser.addEventListener("message", lambda (e: any) { self.receive(e); });
        if self.origin != "" {
            self.browser.parent.postMessage(
                {"gameview": 1, "ready": True}, self.origin
            );
        }
    }
}

impl GameView.receive(e: any) {
    if e.source is not self.browser.parent
        or e.origin == "null"
        or not e.data
        or getattr(e.data, "gameview", None) != 1
    {
        return;
    }
    msg: any = e.data;
    if not isinstance(getattr(msg, "channel", None), str) or msg.channel == "" {
        return;
    }
    if msg.op == "inspect" {
        if self.origin != "" and e.origin != self.origin {
            return;
        }
        self.host = e.origin;
        self.channel = msg.channel;
    } elif self.host == e.origin and self.channel == msg.channel {
        if not self.failure and msg.op != "read" {
            self.command(msg);
        }
    } else {
        return;
    }
    self.publish(getattr(msg, "request", 0));
}

impl GameView.publish(request: int = 0) {
    if self.host != "" {
        self.serial += 1;
        self.browser.parent.postMessage(
            {
                "gameview": 1,
                "channel": self.channel,
                "serial": self.serial,
                "request": request,
                "failure": self.failure,
                "state": None if self.failure else self.describe(),
            },
            self.host,
        );
    }
}

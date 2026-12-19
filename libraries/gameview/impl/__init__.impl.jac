impl GameView.listen {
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
        if msg.op != "read" {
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
                "state": self.describe(),
            },
            self.host,
        );
    }
}

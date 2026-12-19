"""Where the hosts of a space, of the window and of the server register, so that the
app's program finds each."""

import from schedule.contract { Scheduled }

obj:pub SpaceHost {
    has start: Callable[[
            str,
            str,
            list[str],
            Callable[[str, bytes, str, bool], tuple[int, bytes]],
        ], list[Scheduled]],
        job: Callable[[str, str, str, any, Callable[[str, str], None]], any]
            | None = None;
}

obj:pub WindowHost {
    has show: Callable[[str], None];
}

obj:pub ServerHost {
    has served: Callable[[], None],
        serves_window: Callable[[], bool];
}

glob _window_host: list[WindowHost] = [],
     _server_host: list[ServerHost] = [];

def:pub register_window_host(h: WindowHost) -> bool;

def:pub window_host -> WindowHost;

def:pub register_server_host(h: ServerHost) -> bool;

def:pub server_host -> ServerHost;

glob _space_hosts: dict[str, SpaceHost] = {};

def:pub register_space_host(host: str, h: SpaceHost) -> bool;

def:pub space_host(host: str) -> SpaceHost;

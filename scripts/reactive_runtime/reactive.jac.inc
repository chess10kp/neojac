def lookup_context -> ExecutionContext;

obj:pub NativeObservation {
    has topology: Source = Source(),
        context: ExecutionContext | None = None,
        locations: dict[int, Source] = {},
        addresses: dict[int, int] = {},
        busy: bool = False,
        depth: int = 0;

    def install {
        if _native_owner is not None {
            raise RuntimeError("native observation is already installed");
        }
        # A collection read can occur under ContextVar.get's non-reentrant lock.
        # Never look the context up again from the native read callback.
        self.context = current_context();
        rt_observe_with(
            lambda (kind: int, addr: int) { self.event(kind, addr); }, self.addresses
        );
        _native_owner = self;
    }

    def close {
        if _native_owner is self {
            if self.depth != 0 {
                raise RuntimeError("cannot stop native observation during an update");
            }
            rt_observe_with(None, self.addresses);
            _native_owner = None;
            for (addr, source) in self.locations.items() {
                source.version += 1;
                rt_rc_release(addr);
            }
            self.addresses = {};
            self.locations = {};
        }
    }

    def:priv event(kind: int, addr: int) {
        if kind == 5 {
            self.read(addr);
        } elif kind == 6 or kind == 8 {
            self.write(kind, addr);
        } elif kind == 9 {
            # Freed despite the reference held here: the address may be reused.
            self.forget(addr);
        } elif kind == 1 {
            self.topology.read();
        } elif kind == 2 {
            self.topology.invalidate();
        } elif kind == 7 {
            self.topology.ensure_writable();
        } elif kind == 3 {
            begin_update();
            self.depth += 1;
        } elif kind == 4 {
            self.depth -= 1;
            end_update();
        }
    }

    # `busy` covers every read this object causes itself, which would otherwise
    # recurse or make the reactive runtime's own containers dependencies.
    def:priv read(addr: int) {
        if self.busy {
            return;
        }
        self.busy = True;
        try {
            context = self.context;
            if context is not None and context.reading and len(context.collecting) != 0 {
                source = self.locations.get(addr);
                if source is None {
                    source = Source(idle=lambda { self.release(addr); });
                    # Held while registered, so the address names one collection.
                    rt_rc_retain(addr);
                    self.locations[addr] = source;
                    self.addresses[addr] = 1;
                }
                record_read(source, context);
            }
        } finally {
            self.busy = False;
        }
    }

    def:priv write(kind: int, addr: int) {
        held = self.busy;
        self.busy = True;
        try {
            source = self.locations.get(addr);
            watched = source is not None and len(source.watchers) != 0;
        } finally {
            self.busy = held;
        }
        if source is None {
            return;
        }
        if watched {
            if kind == 8 {
                source.ensure_writable();
            } else {
                source.invalidate();
            }
        } elif kind == 6 and current_context().computing == 0 {
            # A computation may keep changing a collection only it has read;
            # outside one, a pending commit has to see the change.
            source.version += 1;
        }
    }

    def:priv release(addr: int) {
        held = self.busy;
        self.busy = True;
        try {
            source = self.locations.get(addr);
            if source is not None and len(source.watchers) == 0 {
                # Another draft may still hold this source: make it recompute.
                source.version += 1;
                self.forget(addr);
                rt_rc_release(addr);
            }
        } finally {
            self.busy = held;
        }
    }

    def:priv forget(addr: int) {
        held = self.busy;
        self.busy = True;
        try {
            self.locations.pop(addr, None);
            self.addresses.pop(addr, None);
        } finally {
            self.busy = held;
        }
    }
}

glob _native_owner: NativeObservation | None = None;

graph layers {
    native_ui;

    """The cells, jobs and drivers a native root is built from."""
    layer native_cells {
        native_driver
            | native_async_effects
            | native_jobs
            | native_collections
            | native_records
            | native_sockets;
    }

    """What attaches tasks, asyncio and scheduling to a native root."""
    layer native_hosts { native_tasks | native_asyncio | native_scheduler; }
}

graph import {
    native_ui ++> native_async_effects {
        NativeRoot,
        Frame,
        Cell,
        Lifetime,
        check_frame,
        ensure_ui,
        effect,
        write_cell,
    }
    native_asyncio ++> native_async_effects {
        UiLoop,
        async_active,
        spawn_async,
        cancel_async,
    }
    native_ui ++> native_collections {
        NativeRoot,
        Frame,
        Cell,
        hook_cell,
        write_cell,
        ensure_ui,
    }
    native_ui ++> native_driver {
        NativeRoot,
        Schedule,
        Cell,
        native_root,
        poll_view,
        commit_view,
        abort_view,
        close_root,
        dispatch,
    }
    native_tasks ++> native_driver { TaskLease, lease_matches, publish_task }
    native_ui ++> native_jobs {
        NativeRoot,
        Frame,
        Cell,
        Lifetime,
        check_frame,
        ensure_ui,
        effect,
        write_cell,
    }
    native_scheduler ++> native_jobs {
        UiScheduler,
        scheduler_active,
        start_job,
        cancel_job,
    }
    native_ui ++> native_records {
        NativeRoot,
        Frame,
        Cell,
        Lifetime,
        check_frame,
        ensure_ui,
        hook_cell,
        write_cell,
    }
    native_scheduler ++> native_sockets {
        UiScheduler,
        scheduler_active,
        start_job,
        cancel_job,
        notify_scheduler,
        wait_descriptor,
        delay_job,
    }
    native_ui ++> native_tasks { NativeRoot, Frame, effect, Cell, Schedule, write_cell }
    edge NativeHosts: native_hosts --> native_cells;
    edge NativeUi: native_ui --> native_cells | native_hosts;
}

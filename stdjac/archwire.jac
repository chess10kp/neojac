graph layers {
    codec | reply | hosts | app;

    """The app's plan and the host a plugin is opened with, and the plugin bound to each
    abstraction."""
    layer binding { plan | bound; }

    """What a program says of each abstraction, and the plugin bound for it that
    answers."""
    layer abstractions {
        auth | files | graph | jobs | limits | mail | schedule;

        """What a `by` call is, and the model or the coding agent that answers it."""
        layer models { by | answers | agent | llm; }

        """Calls that cross into the app: endpoints between spaces, REST routes, and a
        space's files by path."""
        layer calls { remote | routes | static_files; }
    }

    """The spaces an app's program runs inside itself, and the window it shows its page
    in."""
    layer hosted { cpython_space | node_space | desktop; }

    """What a JS space's program runs with: its calls to other spaces, its `File`, JSX's
    types, and the signing pages."""
    layer js {
        crossing | page_files | jsx;

        """The pages a program signs in by, and what they share."""
        layer signing { signing | signing_parts | pages.*; }
    }
}

graph spaces {
    space signing: browser { entry signing; signing_parts | pages.*; }
}

graph import {
    edge Abstractions: abstractions --> app | hosted;
    edge Binding: binding --> abstractions | app | calls | hosted | models;
    edge Calls: calls --> app | hosted | schedule;
    edge Codec: codec --> abstractions | binding | calls | js | models;
    edge Files: files --> calls | models;
    edge Graph: graph --> calls;
    edge Hosts: hosts --> abstractions | hosted;
    edge Reply: reply --> abstractions;

    bound ++> app | auth | files | jobs | limits | mail | remote | schedule { bound }
    bound ++> agent { bound }
    bound ++> llm { bound_as }
    by ++> [
        agent { By, ByCall, ByStreams, ByTool },
        answers { ByCall, ByTool, Shown },
        llm { By, ByCall, ByChoice, ByChooser, ByStreams, ByTool, Shown },
    ]
    answers ++> [
        agent {
            Handle,
            begun,
            halted,
            last_json,
            misfit,
            offered,
            over,
            run_tool,
            shown_files,
            spent,
            told_of,
        },
        llm {
            begun,
            halted,
            misfit,
            offered,
            over,
            run_tool,
            shown_files,
            spent,
            told_of,
            tool_args,
        },
    ]
    codec ++> [
        agent { CodecError },
        bound { decode },
        by { decode, each_sent, encode },
        crossing { CodecError, declares_reports, decode, each_held, each_sent, encode },
        files { CodecError, each_held },
        graph {
            CodecError,
            EncodeError,
            decode_object,
            encode_object,
            fill_object,
            shape_of,
        },
        jobs { decode, encode },
        plan { decode },
        remote {
            CodecError,
            EncodeError,
            declares_reports,
            decode,
            each_held,
            each_sent,
            encode,
        },
        routes { CodecError, decode, encode },
    ]
    plan ++> [
        app {
            Page,
            data_dir,
            env_name,
            host,
            keep_arrangement,
            plan,
            remote_url,
            space_code,
            upgrades_made,
        },
        auth { ProgramHost, plan },
        desktop { plan },
        files { ProgramHost, app_data, plan },
        jobs { ProgramHost, plan, space_code },
        limits { host },
        agent { host },
        llm { host },
        mail { host },
        remote { host, plan, remote_url },
        schedule { host },
        static_files { plan },
    ]
    files ++> [
        answers { File },
        app { asked, files_route, open_files },
        graph { File, depart, files_in, holds_files, sweep_files },
        jobs { depart },
        remote {
            File,
            FileSource,
            also_held,
            arrive,
            depart,
            file_from,
            file_sent,
            held_bytes,
            keeps,
            takes_files,
        },
        routes { File, arrive, takes_files },
    ]
    page_files ++> crossing { File }
    graph ++> [
        app { StoreCodec, Turns, graph_open, held_files, store_in_turn },
        auth { caller },
        remote {
            Flight,
            caller,
            kept_call,
            stream_begun,
            stream_failed,
            stream_kept,
            stream_paused,
            stream_resumed,
        },
        routes {
            Flight,
            kept_call,
            stream_begun,
            stream_failed,
            stream_kept,
            stream_paused,
            stream_resumed,
        },
        schedule { kept_call },
    ]
    remote ++> [
        app {
            answer_stream,
            carried,
            carry_stream,
            forward_file,
            forward_remote,
            open_stream,
            pull_stream,
            refused,
            transport,
        },
        cpython_space { carry_in_process },
        node_space { carry_in_process, loop_serving, on_loop },
        routes {
            Endpoint,
            answer,
            endpoint_named,
            json_values,
            raised_at,
            refuse_unknown,
            refused,
            reply_fail,
        },
        schedule { settle },
    ]
    auth ++> app { auth_caller, auth_route, deployment_signed, open_auth }
    hosts ++> [
        app { ServerHost, register_server_host, space_host, window_host },
        cpython_space { SpaceHost, register_space_host },
        desktop { WindowHost, register_window_host, server_host },
        jobs { space_host },
        node_space { SpaceHost, register_space_host },
    ]
    jobs ++> [
        app { ran_job },
        cpython_space { register_hosted_jobs },
        node_space { register_hosted_jobs },
    ]
    limits ++> [
        app { limited, limited_files },
        auth { consume_limit },
    ]
    mail ++> auth { mailer }
    reply ++> app | auth | files { json_ok }
    routes ++> app { route_answer, route_of, routes }
    schedule ++> app { schedule_timers, scheduled }
    static_files ++> app { carried_file }
    signing_parts ++> [
        pages.check { Said, again_on_new_link, mailed_token, reason },
        pages.device { Said, reason },
        pages.index { reason },
        pages.reset { Said, again_on_new_link, mailed_token, reason },
    ]
}

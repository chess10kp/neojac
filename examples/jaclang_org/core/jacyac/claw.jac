"""The ninjaclaw and tutorials views' data: activity, a job, the tutorials, fetched, and
activity polled every 3 seconds."""

import from "react" { useRef }
import from "@jac/runtime" { RemoteError }

obj ClawModel {
    has activity: Activity | None,
        job: JobView | None,
        tutorials: list[TutorialCard],
        tutorial: TutorialView | None,
        loading: bool,
        error: str,
        refresh: Callable[[], Coroutine[any, any, None]];
}

glob CLAW_POLL_MS: int = 3000;

def useClaw(view: str, focus: str) -> ClawModel;

impl Task.done.getter {
    self.completion.read();
    return self.finished;
}

impl Task.done.setter(value: bool) {
    if value != self.finished {
        self.completion.ensure_writable();
        self.finished = value;
        self.completion.invalidate();
    }
}

impl open_service -> TaskService {
    service = TaskService(project=Project());
    service.remaining = observe(lambda -> int { return service.unfinished(); });
    return service;
}

impl TaskService.tasks -> list[Task] {
    self.project.holding.read();
    return [self.project ->:Holds:->];
}

impl TaskService.add(title: str) -> Task {
    self.project.holding.ensure_writable();
    task = Task(title=title);
    self.project +>:Holds:+> task;
    self.project.holding.invalidate();
    return task;
}

impl TaskService.complete(task: Task) {
    task.done = True;
}

impl TaskService.drop(task: Task) {
    self.project.holding.ensure_writable();
    self.project del --> task;
    self.project.holding.invalidate();
}

impl TaskService.unfinished -> int {
    count = 0;
    for task in self.tasks() {
        if not task.done {
            count += 1;
        }
    }
    return count;
}

impl TaskService.subscribe(on_change: Callable[[int], None]) -> Subscription[int] {
    return self.remaining.subscribe(on_change);
}

impl TaskService.close {
    self.remaining.dispose();
}

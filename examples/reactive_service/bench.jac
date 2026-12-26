"""Time task service subscriptions and check batching and disposal."""

import time;
import from stdjac { Source, batch, observe }

glob TASKS: int = 500,
     CLIENTS: int = 100,
     READS: int = 100000,
     ROUNDS: int = 500;

def timing(name: str, started: float, operations: int);

def require(held: bool, fault: str);

def ignore(count: int);

def filled(count: int) -> tuple[TaskService, list[Task]];

def untracked_reads;

def recompute;

def fan_out;

def churn;

def benchmark;

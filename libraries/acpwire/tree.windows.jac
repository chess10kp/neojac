import subprocess;
import time;

import from neojac {
    def __bytearray_data(b: bytearray) -> int;
}

import from kernel32 {
    def OpenProcess(access: u32, inherit: i32, pid: u32) -> int;
    def CloseHandle(handle: int) -> i32;
    def CreateJobObjectW(attributes: int, name: int) -> int;
    def SetInformationJobObject(job: int, kind: i32, info: int, size: u32) -> i32;
    def AssignProcessToJobObject(job: int, process: int) -> i32;
    def TerminateJobObject(job: int, code: u32) -> i32;
    def QueryInformationJobObject(
        job: int, kind: i32, info: int, size: u32, got: int
    ) -> i32;
}

glob TREE_JOINS: int = 257,
     TREE_LIMITS: int = 9,
     TREE_LIMITS_SIZE: int = 144,
     TREE_FLAGS_AT: int = 16,
     TREE_KILL_ON_CLOSE: int = 8192,
     TREE_COUNTS: int = 1,
     TREE_COUNTS_SIZE: int = 48,
     TREE_ACTIVE_AT: int = 40,
     TREE_LOOK: float = 0.01;

def tree_kept(child: subprocess.Popen) -> int;
def tree_ended(child: subprocess.Popen, tree: int);
def tree_active(tree: int) -> bool;

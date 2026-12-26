"""An agent's process with every process it starts, ended as one.

`tree_kept` is asked as the agent starts, and names its tree. `tree_ended` ends what
the name stands for, and returns once the agent's own process is gone.
"""

import os;
import signal;
import subprocess;

def tree_kept(child: subprocess.Popen) -> int;
def tree_ended(child: subprocess.Popen, tree: int);

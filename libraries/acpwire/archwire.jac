graph layers {
    tree | __init__;
}

graph import {
    tree ++> __init__ { tree_ended, tree_kept }
}

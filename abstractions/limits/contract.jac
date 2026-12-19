"""The `limits` contract: `Limits`, which counts an actor's uses in a scope and says how
long until the next is allowed."""

import from common.contract { Host }

obj Limits {
    def open(host: dyn Host) abst;
    def consume(scope: str, actor: str, limit: int, seconds: int) -> int abst;
}

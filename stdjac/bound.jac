"""The plugin a program was built with for each abstraction, picked by an environment
variable, and its settings given."""

import json;
import os;
import sys;
import from jaclang.comptime { Kind, fields, get_field, kind, set_field, subclasses }
import from common.contract { Secret }

obj:pub Offers {
    has variables: list[str],
        listed: list[str],
        named: str,
        makers: list[Callable[[], any]],
        tabled: dict[str, Callable[[], any]] = {};
}

glob _made: dict[str, any] = {},
     _tabled: dict[str, dict[str, Callable[[], any]]] = {};
def:pub bound(abstraction: str, offers: Callable[[], Offers] | None = None) -> any;
def:pub bound_as[T](
    abstraction: str, x: T, offers: Callable[[], Offers] | None = None
) -> tuple[str, any];
def:pub plugin(abstraction: str, offers: Callable[[], Offers] | None = None) -> any;
def:pub settle[T](x: T, variables: list[str]) -> T;
def:pub give_settings[S](settings: S, plugin: S);
def given(variables: list[str], field: str) -> tuple[str, str] | None;
def unfit(got: tuple[str, str], field: str, why: Exception);

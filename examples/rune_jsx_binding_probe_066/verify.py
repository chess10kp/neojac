#!/usr/bin/env python3
"""Reproduce the 0.6.6 native JSX binding boundary without Rune or npm."""

import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


PROJECT = '[project]\nname = "binding_probe"\n'
WIRES = 'graph layers { layer all { *; } }\ngraph spaces { space ui: HOST { entry main; } }\n'
SELECT = '\n[spaces.ui.ui]\nplugin = "rune"\n'
PLUGIN = '''[project]
name = "rune"
kind = "plugin"

[plugin]
fills = "ui"
interface_ver = 1

[ui]
model = "rerender"
hosts = ["native"]

[ui.jsx]
form = "native"
lowercase_tags = false
keys = true

[ui.native]
abi_version = 1
library = "rune_api"
adapter = "rune_api.native.adapter"
'''
COMPONENT = '''def Counter -> JsxElement;

with entry {
    print(Counter());
}
'''
BODY = '''impl Counter -> JsxElement {
    return <b>counter</b>;
}
'''


def run(name, cwd, args, expected, code=0):
    result = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    print(f'[{name}] {" ".join(map(str, args))} (exit {result.returncode})', flush=True)
    if output:
        print(output.rstrip(), flush=True)
    if result.returncode != code or expected not in output:
        raise SystemExit(f'{name}: expected exit {code} and {expected!r}')


def project(root, name, host, selection='', result='JsxElement', plugin=None):
    path = root / name
    path.mkdir()
    manifest = PROJECT + selection
    if plugin is not None:
        manifest += '\n[packages]\nrune = { path = "binding" }\n'
        (path / 'binding').mkdir()
        (path / 'binding' / 'jac.toml').write_text(plugin)
    (path / 'jac.toml').write_text(manifest)
    (path / 'archwire.jac').write_text(WIRES.replace('HOST', host))
    (path / 'main.jac').write_text(COMPONENT.replace('JsxElement', result))
    (path / 'impl').mkdir()
    (path / 'impl' / 'main.impl.jac').write_text(BODY.replace('JsxElement', result))
    return path


def main():
    with TemporaryDirectory(prefix='rune-jsx-binding-066-') as tmp:
        root = Path(tmp)
        run('version', root, ['neojac', '--version'], 'neojac ')
        check = ['neojac', 'check', '--space', 'ui']
        html = project(root, 'html', 'native', result='Markup')
        run('native HTML', html, check, '')
        unbound = project(root, 'unbound', 'native')
        run('unbound native component', unbound, check, 'E2018', 1)
        js = project(root, 'js', 'browser')
        run('browser JSX emission', js, ['neojac', 'emit-js', 'ui', '-o', 'out'], '')
        emitted = [file for file in (js / 'out').rglob('*') if file.suffix in {'.js', '.mjs'}]
        if not any('react/jsx-runtime' in file.read_text() for file in emitted):
            raise SystemExit(f'browser JSX emission: no react/jsx-runtime import in {emitted}')
        bound = project(root, 'bound', 'native', SELECT, plugin=PLUGIN)
        run('proposed native plugin', bound, check, "error[E2018]: unknown type 'JsxElement'", 1)
        bound_html = project(root, 'bound-html', 'native', SELECT, 'Markup', PLUGIN)
        run('native HTML with proposed selection', bound_html, check, '')
        schema = project(root, 'schema', 'browser', SELECT, plugin=PLUGIN.replace(
            'hosts = ["native"]', 'hosts = ["browser"]'))
        run('proposed form on a UI-enabled host', schema, check,
            'error[E5158]: jac.toml\'s [ui.jsx] form is not `calls`, `dom` or `text`', 1)


if __name__ == '__main__':
    main()

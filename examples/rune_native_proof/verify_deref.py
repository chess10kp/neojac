"""Reproduce the 0.6.7 binding failure on a dependency-free Deref target."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent / "deref_probe"


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / "probe"
        shutil.copytree(ROOT, stage, ignore=shutil.ignore_patterns(".jac", "target"))
        report["sha256"] = {str(f.relative_to(stage)): hashlib.sha256(f.read_bytes()).hexdigest()
                            for f in stage.rglob("*") if f.is_file()}
        report["sha256"]["verify_deref.py"] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
        for name in ("wrapped", "plain"):
            if name == "plain":
                source = stage / "wrapped/src/lib.rs"
                code = source.read_text()
                for before, after in (("Option<Wrapped>", "Option<String>"),
                                      ('Some(Wrapped("sample".into()))', 'Some("sample".into())')):
                    if code.count(before) != 1:
                        raise ValueError(f"expected exactly one {before}")
                    code = code.replace(before, after)
                source.write_text(code)
                report["sha256"]["plain/src/lib.rs"] = hashlib.sha256(source.read_bytes()).hexdigest()
            result = subprocess.run(["neojac", "run", "main.jac"], cwd=stage, text=True,
                                    capture_output=True, timeout=180)
            if result.returncode == 0 and result.stdout.strip() == "True":
                report[name] = "passed"
            elif name == "wrapped" and result.returncode and set(re.findall(r"\bE[0-9]{4}\b", result.stderr)) == {
                    "E0507", "E5190"} and all(
                    text in result.stderr for text in
                    ("E0507", "E5190", "dereference of `Wrapped`", ".into_bytes()", ".into_boxed_str()")):
                report[name] = "E5190 / E0507 on inherited into_bytes and into_boxed_str"
            else:
                raise RuntimeError((name, result.stdout, result.stderr))
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()

"""Isolate the generated mutable pointer conversion for a vector of enum values."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent / "enum_vec_probe"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def control(code):
    before = "pub enum ChordMod {\n    Shift,\n    Control,\n}"
    after = """pub struct ChordMod(u8);

#[allow(non_upper_case_globals)]
impl ChordMod {
    pub const Shift: Self = Self(1);
    pub const Control: Self = Self(2);
}"""
    if code.count(before) != 1:
        raise ValueError("review enum fixture")
    return code.replace(before, after)


def verify():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
              "sha256": {"verify_enum_vec.py": digest(Path(__file__))}}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / "probe"
        shutil.copytree(ROOT, stage, ignore=shutil.ignore_patterns(".jac", "target", "Cargo.lock"))
        report["sha256"].update({str(path.relative_to(stage)): digest(path)
                                 for path in stage.rglob("*") if path.is_file()})
        for case in ("enum", "struct"):
            if case == "struct":
                src = stage / "chords/src/lib.rs"
                src.write_text(control(src.read_text()))
                report["sha256"]["struct/src/lib.rs"] = digest(src)
            result = subprocess.run(["neojac", "run", "main.jac"], cwd=stage, text=True,
                                    capture_output=True, timeout=180)
            if result.returncode == 0 and result.stdout.splitlines() == ["True"]:
                report[case] = "passed"
            elif (case == "enum" and result.returncode == 1 and not result.stdout
                  and re.findall(r"error\[(E\d+)\]", result.stderr) == ["E1030"]
                  and "ChordMod has no field '__neojac_at'" in result.stderr
                  and "r.__neojac_at" in result.stderr):
                report[case] = "E1030 on generated r.__neojac_at for ChordMod"
            else:
                raise RuntimeError((case, result.returncode, result.stdout, result.stderr))
    return report


if __name__ == "__main__":
    print(json.dumps(verify(), indent=2, sort_keys=True))

"""Isolate the 0.6.7 Rust wait-flow lowering regression from Rune."""
from pathlib import Path
import subprocess
import tempfile


def main():
    with tempfile.TemporaryDirectory(prefix="rune-foreign-wait-") as tmp:
        root = Path(tmp)
        crate = root / "bridge"
        (crate / "src").mkdir(parents=True)
        (crate / "Cargo.toml").write_text('[package]\nname="bridge"\nversion="0.1.0"\nedition="2024"\n')
        (crate / "src/lib.rs").write_text("pub fn result() -> i64 { 42 }\n")
        (root / "main.jac").write_text(
            "import from bridge { result }\nwith entry { print(wait flow result()); }\n"
        )
        subprocess.run(["neojac", "--version"], check=True, cwd=root)
        for profile in ("debug", "release"):
            args = ["neojac", "build", "main.jac", "-o", profile]
            if profile == "release":
                args.append("--release")
            build = subprocess.run(args, cwd=root, capture_output=True, text=True, timeout=180)
            if build.returncode:
                log = build.stderr + build.stdout
                if profile == "debug" and "rust-native) read j.rt._tasks.rt_task_wait" in log:
                    print("debug: reproduced rust-native rt_task_wait compiler failure")
                    continue
                raise RuntimeError(log)
            result = subprocess.run([root / profile], cwd=root, capture_output=True,
                                    text=True, check=True, timeout=10)
            if result.stdout.strip() != "42":
                raise RuntimeError(f"{profile}: unexpected output {result.stdout!r}")
            print(f"{profile}: foreign wait returned 42")


if __name__ == "__main__":
    main()

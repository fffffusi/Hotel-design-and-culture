from pathlib import Path
import argparse
import os
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--complete", type=Path, required=True)
    args = parser.parse_args()
    environment = os.environ.copy()
    environment["PYTHONIOENCODING"] = "utf-8"
    for script in ("diagnostics.py", "clustering.py"):
        print(f"Running {script}", flush=True)
        subprocess.run(
            [sys.executable, "-B", str(ROOT / "python" / script)],
            cwd=ROOT, env=environment, check=True,
        )
    args.complete.write_text("complete\n", encoding="utf-8")


if __name__ == "__main__":
    main()

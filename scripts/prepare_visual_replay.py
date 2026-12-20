"""Prepare one fresh, external report stage. Run from the visual worktree."""
from pathlib import Path
import argparse
import hashlib
import os
import re
import sys


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def required_directory(key):
    value = os.getenv(key, "").strip()
    if not value or not Path(value).is_absolute() or not Path(value).is_dir():
        raise SystemExit(f"Set {key} to an existing absolute directory")
    return Path(value).resolve()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=("M74", "M81", "M82"))
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    evidence = required_directory("VISUAL_EVIDENCE_ROOT")
    output = args.destination.resolve()
    if output.exists() or not output.parent.is_dir():
        raise SystemExit("Choose an unused path under an existing scratch directory")
    if output.is_relative_to(Path.cwd().resolve()) or output.anchor.lower() != Path.cwd().anchor.lower():
        raise SystemExit("Use an external destination on the monitored worktree volume")
    if not __debug__ or not Path("scripts/supervise_visual_diagnostics.py").is_file():
        raise SystemExit("Run Python -B without optimization from the visual worktree")
    if args.stage == "M74":
        folder = required_directory("M7_ARCHIVES")
        for name in ("Meriam-M5.1.zip", "Meriam-" + "V2.zip"):
            if not (folder / name).is_file():
                raise SystemExit(f"Missing M7 archive {name}")
    sys.path.insert(0, "scripts")
    import supervise_visual_diagnostics as driver
    driver.resources()
    folder = Path(__file__).resolve().parent / ("visual_m" + args.stage[1]) / args.stage
    names = {
        "M74": "sources.py reconcile.py publish.py verify.py M7.md print.css README.md",
        "M81": "common.py release.py protocol.md",
        "M82": "sources.py analysis.py figures.py report.py certify.py protocol.md",
    }[args.stage].split()
    files = {name: folder / name for name in names}
    if args.stage in ("M81", "M82"):
        stage = evidence / "VisualAnalysis-M81"
        manifest = stage / "SHA256SUMS"
        if digest(manifest) != "879702d4f0f3dad6be9b2a378c46e1214b21864ae3520330f92f58a895fa4f74":
            raise SystemExit("Unexpected M81 manifest")
        pins = {k: h for h, k in (s.split(None, 1) for s in manifest.read_text().splitlines())}
        needs = ["print.css", "cases.csv"] if args.stage == "M82" else (
            "cases.csv factors.csv scenarios.csv screens.csv verified.csv M81.md M81.html M81.docx".split()
            + [stem + ext for stem in ("threshold_effects", "membership_changes", "repetitions", "paired_fidelity")
               for ext in (".pdf", ".png")])
        for name in needs:
            path = stage / name
            if not path.is_file() or digest(path) != pins[name]:
                raise SystemExit(f"Missing or changed M81 prerequisite {name}")
            if args.stage == "M81":
                files[name] = path
    payloads = {name: path.read_bytes() for name, path in files.items()}
    if args.stage == "M74":
        report = re.sub(rb"^> Replay figure: ([^|]+) \| ([^\r\n]+)$",
                        rb"![\2](\1){width=95%}", payloads["M7.md"], flags=re.M)
        if hashlib.sha256(report).hexdigest() != "f1281117651007a89813d1e854a1cd8da487bc4ec7f5cdd91fda8ab163d16a48":
            raise SystemExit("M7 template did not restore the accepted report")
        payloads["M7.md"] = report
    output.mkdir()
    for name, data in payloads.items():
        with (output / name).open("xb") as stream:
            stream.write(data)
        if digest(output / name) != hashlib.sha256(data).hexdigest():
            raise SystemExit(f"Copy mismatch for {name}")
    print(args.stage, len(files), "files verified")


if __name__ == "__main__":
    main()

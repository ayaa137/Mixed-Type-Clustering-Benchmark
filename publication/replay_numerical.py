"""Recreate M5 and M5.1 from an external certified numerical output directory."""
import argparse, os, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="V2 output containing data, releases, results and summaries")
    parser.add_argument("destination", type=Path, help="New private directory outside the repository")
    parser.add_argument("--report", default="report-30f411317b6f")
    parser.add_argument("--check-only", action="store_true", help="Validate paths without writing or running analyses")
    args = parser.parse_args()
    src = args.source.resolve(strict=True)
    dst = args.destination.resolve()
    if not __debug__ or dst.exists() or dst.is_relative_to(HERE.parent) or dst.is_relative_to(src):
        parser.error("Use assertions and a new destination outside the repository and input tree")
    if not args.report.startswith("report-") or Path(args.report).name != args.report:
        parser.error("Select a single report directory name")
    report = src / "summaries" / args.report
    if not all((src / k).is_dir() for k in ("data","releases","results")) or not all(
        (report / k).is_file() for k in ("report_hashes.csv","run_summary.csv","integration_keys.csv")):
        parser.error("Incomplete input or report path")
    if args.check_only:
        print("Input layout and destination OK")
        return
    dst.mkdir(parents=True,exist_ok=False)
    for name in ("M5","M5.1"):
        (dst/name).mkdir()
    env = dict(os.environ,V2_OUTPUT=str(src),NUMERICAL_RESULTS=str(dst),V2_REPORT=args.report,
               MPLCONFIGDIR=str(dst/".matplotlib"),OPENBLAS_NUM_THREADS="1",OMP_NUM_THREADS="1",MKL_NUM_THREADS="1")
    for step in ("M5/audit.py","M5/paired.py","M5/checks.py","M5.1/diagnostics.py","M5.1/summary.py"):
        subprocess.run([sys.executable,"-B",str(HERE/step)],cwd=dst,env=env,check=True)
if __name__=="__main__":
    main()

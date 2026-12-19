# M7 consolidated scientific record

Open M7_Synthesis.docx for dissertation editing or M7_Synthesis.html for offline reading. M7.md is the report source. The nine tables use rounded values from the original CSVs. The five figures are available as PDF and PNG. No numerical and visual outcomes have been joined.

## Evidence map

- M7.1 has no separate manifest. Use generation.csv and sources.csv with the canonical protocol, M4 documentation and M5.1 covariance summaries.
- M7.2 supplies grid_intervals.csv and directions.csv. Primary and contrasts are separate simultaneous families. Pointwise rows include complete-cell minority sensitivity. The 41 contrasts use n for sample size, p for dimension, K for cluster count and omega for target overlap.
- M7.3A supplies design.csv. The certify column identifies the four pilot datasets. The original pilot column refers to the canonical generation plan.
- M7.3B supplies sensitivity.csv and reversals.csv. nn5 and nn30 vary fitting neighbors, md01 and md30 vary minimum distance to 0.01 and 0.30. Seed SD uses three default fits. The residual is unsigned.
- sources.csv records upstream fingerprints. Entry counts can overlap across nested manifests. reconciliation.csv summarizes direct numerical checks. The SHA256SUMS file protects this release except itself.

## Rebuilding the synthesis

Use Windows PowerShell from the approved visual worktree at the commit in M7.md. Follow the certified environment assignments in docs/visual_m63_supervisor.md for RS_EXE and R_LIBS_USER. Set M7_ARCHIVES to the directory containing both original numerical ZIPs. Retain the canonical production, M6-final, M63-final, M72, M73A and M73B sibling directories. Use the existing Python environment with NumPy 2.4.3, psutil and Pillow and the Pandoc executable supplied with Quarto. No fit or resampling command is needed.

Copy only sources.py, reconcile.py, publish.py, verify.py, M7.md, print.css and README.md into an unused sibling directory named M7-reproduction. Run each stage only after its predecessor succeeds. The destination must be fresh. Do not retry a safety stop automatically.

    python -B ../M7-reproduction/sources.py
    python -B ../M7-reproduction/reconcile.py
    python -B ../M7-reproduction/publish.py
    python -B ../M7-reproduction/verify.py

Compare numerical tables, figures and audit outputs with the release. Monitoring times and document container metadata can change between builds. Source verification checks SHA-256, canonical states and archive membership. Reconciliation reads saved deviations and checks intervals, direction counts, checkpoint keys and dataset effects. Verification checks the two report structures, embedded images, table values and source copies. Word pagination may vary with local fonts.

## Independent integrity check

Run in PowerShell from the worktree.

    $folder = '../VisualAnalysis-M7-consolidated'
    foreach ($line in Get-Content "$folder/SHA256SUMS") {
        $hash, $name = $line -split '  ', 2
        if ((Get-FileHash -LiteralPath "$folder/$name" -Algorithm SHA256).Hash -ne $hash) { throw $name }
    }

Only VisualAnalysis-M7-consolidated is authoritative. Earlier M7-final, M7-synthesis and M7-release build directories were retained outside Git as working drafts. The release corrects a Pandoc export invocation and rounds directly from source precision for the overlap by cluster count lower bound and 30-neighbor local contrast.
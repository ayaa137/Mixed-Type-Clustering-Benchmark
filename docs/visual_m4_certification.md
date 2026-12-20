# Visual production certification, 17 December 2026

**Technical GO for serial execution, awaiting user launch approval**. Full production was not launched. No pilot checkpoint may be promoted.
The team agreed that native MixSim PiLow 0.05 bounds generating probabilities.
The supplied RC1 protocol still records a pending decision. Its bytes remain unchanged.
This team agreement does not imply professor approval.

## Evidence and scope

The transferred data and release ZIPs passed local SHA-256, CRC, exact entry
allowlist and extracted-byte verification. V2_SHA256SUMS.txt matched both pins.
See visual_m4_candidate.json for the full input, implementation and runtime fingerprints.
The input root is ../CanonicalProduction, separate from the proposed ../VisualProduction.
All 2,400 releases passed the full reader checks including label counts, feature types,
ordered levels, metadata, complete RNG records and observation IDs. All ten registered
pilot IDs and two explicit nominal supplements used genuine releases. The optional
61-file recreated development package remains unverified. No fixture was substituted.

First pass. Times in seconds, memory in MiB. FL/FG and UL/UG denote FAMD and UMAP local/global scores.
RSS is the largest half-second sample per case. Heap is the R estimate. Total includes checks and GC.
Zero timings reflect timer resolution.

|ID|n|p|FL|FG|UL|UG|Total|Heap|Input|Gower|FAMD|UMAP|Fidelity|Publish|RSS|
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
|v2_s002_r01|100|3|0.624|0.7907|0.7487|0.4411|6.83|249.9|0.39|0.07|0.08|1.13|0.24|0.14|286.9|
|v2_s020_r01|100|3|0.4227|0.5458|0.756|0.8605|1.56|178.3|0.06|0.01|0.04|0.95|0.05|0.04|273.3|
|v2_s053_r01|100|9|0.3307|0.41|0.6133|0.4624|1.75|179.5|0.09|0|0.03|0.97|0.11|0.07|275.8|
|v2_s077_r01|1000|3|0.3689|0.7515|0.803|0.8034|8.97|429.1|0.08|0.3|0.06|4.31|3.75|0.08|469.4|
|v2_s116_r01|1000|9|0.0849|0.4453|0.4423|0.4213|8.64|461.2|0.11|0.09|0.08|3.78|4.06|0.08|578|
|v2_s125_r01|100|3|0.5147|0.5858|0.624|0.4121|1.61|178.3|0.08|0|0.04|0.96|0.08|0.04|282.4|
|v2_s158_r01|100|9|0.3513|0.3992|0.4613|0.3128|1.63|178.9|0.1|0|0.03|0.97|0.08|0.03|283.6|
|v2_s194_r01|1000|3|0.5651|0.7009|0.7396|0.7645|7.25|489.8|0.08|0.06|0.04|3.29|3.24|0.09|624.3|
|v2_s221_r01|1000|9|0.1184|0.5714|0.4365|0.5697|9.75|493.5|0.11|0.1|0.12|5.05|3.75|0.08|629.7|
|v2_s239_r01|1000|9|0.0672|0.3443|0.4103|0.3479|7.82|463.2|0.09|0.1|0.09|3.59|3.41|0.11|629.8|
|v2_s219_r01|1000|9|0.0759|0.312|0.2839|0.2687|8.02|489.8|0.1|0.09|0.07|3.87|3.34|0.09|601.3|
|v2_s220_r01|1000|9|0.0719|0.295|0.2809|0.2633|8.91|489.8|0.1|0.11|0.05|3.75|4.26|0.09|613|

All 24 coordinate and 12 fidelity files matched byte-for-byte in reverse order.
Fresh-process resume verified all 12. No recorded warnings or failures.
First and reverse process peaks were 637.5 and 643.6 MiB, with minimum available
memory 890 and 907 MiB. Live R heap after GC stayed around 155.3 MiB. System CPU
averaged 60 and 62 percent. Page inputs averaged 198 and 47 pages/s, outputs 4 and 18.
No sustained low-memory condition was observed. Use one worker. Start with at least
1 GiB available. Reassess the first 50 cases before unattended operation.

Plan 1,200 small and 1,200 large datasets. Warm first-pass means were 1.64 and
8.48 seconds. Allow 8 minutes for 48 separate process starts at 10 seconds each.
Optimistic (1.5/7.5 s), central (1.7/8.5 s), conservative (2.5/12 s) estimates
are 3 h 08, 3 h 32 and 4 h 58. Expect about 176 MB logical output plus logs and
allocation overhead. Reserve at least 1 GB. No pilot promotion, since mode is keyed.

Windows process peak is cumulative per process. Per-case sampled working sets are
lower bounds on instantaneous peaks. R heap is the sum of GC maxima. System page
reads include file-backed paging. Assess sustained activity together with free RAM.
Fidelity is agreement with Gower, which also supplies UMAP input. Scores are not
a threshold for acceptance. Keep all supplemental and pilot evidence outside production.

## Serial operation after explicit approval

Start PowerShell from the approved development worktree. Use the existing locked
library. The two external directories below are siblings of the worktree.
Use the same settings for every attempt. No concurrent writers. Check the source
fingerprint after Git line-ending conversions. Never merge historical outputs.

~~~powershell
$ErrorActionPreference = 'Stop'
$r = Join-Path $env:ProgramFiles 'R/R-4.6.2/bin/Rscript.exe'
$env:R_LIBS_USER = (Resolve-Path '../Mixed-Type-Clustering-Benchmark/renv/library/windows/R-4.6/x86_64-w64-mingw32').Path
$env:LC_ALL = 'C'
$env:OMP_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
$inputRoot = '../CanonicalProduction'
$out = '../VisualProduction'
$freeze = Get-Content docs/visual_m4_candidate.json -Raw | ConvertFrom-Json
if ((Get-FileHash renv.lock).Hash -ne $freeze.lock_sha256) { throw 'Lockfile drift' }
foreach ($p in $freeze.source.PSObject.Properties) {
    if ((Get-FileHash -LiteralPath $p.Name).Hash -ne $p.Value) { throw $p.Name }
}
$contractRoot = Join-Path $inputRoot 'v2'
foreach ($p in $freeze.plan.PSObject.Properties) {
    $file = Join-Path $contractRoot ("config/" + $p.Name + ".csv")
    if ((Get-FileHash $file).Hash -ne $p.Value) { throw $p.Name }
}
$ids = (Import-Csv "$contractRoot/config/datasets.csv").dataset_id
if ($ids.Count -ne 2400) { throw 'Unexpected plan' }
$env:VISUAL_PRODUCTION_APPROVED = 'yes'
try {
    for ($i = 0; $i -lt $ids.Count; $i += 50) {
        $ram = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory
        if ($ram.AvailableMBytes -lt 1024 -or $ram.PercentCommittedBytesInUse -ge 90) {
            throw 'Pause for memory headroom'
        }
        $subset = $ids[$i..($i+49)]
        & $r --vanilla scripts/run_visual_v2_batch.R $inputRoot $out production @subset
        if ($LASTEXITCODE) { throw 'Inspect the latest batch CSV' }
        $log = Get-ChildItem "$out/production/batch-*.csv" |
            Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
        $rows = @(Import-Csv $log.FullName)
        if ($rows.Count -ne 50 -or ($rows.dataset_id -join ',') -ne ($subset -join ',') -or
            ($rows | Where-Object status -NotIn 'success','resumed')) {
            throw 'Incomplete batch'
        }
    }
} finally {
    Remove-Item Env:VISUAL_PRODUCTION_APPROVED -ErrorAction SilentlyContinue
}
~~~

Monitor in a second PowerShell window from the same directory.

~~~powershell
while ($true) {
    Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory |
        Format-Table AvailableMBytes,PercentCommittedBytesInUse,PagesInputPersec,PagesOutputPersec
    Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" |
        Select-Object PercentProcessorTime
    Get-Process Rscript -ErrorAction SilentlyContinue | Format-Table Id,WorkingSet64,PeakWorkingSet64,CPU
    Get-ChildItem ../VisualProduction/production -Filter 'batch-*.csv' |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1 |
        ForEach-Object { Get-Content $_.FullName -Tail 2 }
    Start-Sleep -Seconds 5
}
~~~

Stop the launch console with Ctrl+C if memory falls persistently below 250 MiB,
commit approaches 90%, heavy paging persists with falling headroom, or the system
becomes unresponsive. Wait for R to exit. Restart the first block after reviewing
the logs and restoring headroom. It verifies previous checkpoints before reuse.
Do not delete or overwrite corrupt results. Investigate and use a new OUT after
review. Hidden abandoned staging directories do not count as successes.
Require 2,400 unique verified IDs, 4,800 coordinate files, 2,640,000 coordinate rows,
9,600 primary values and zero missing or failed cases. Do not sum repeated log rows.

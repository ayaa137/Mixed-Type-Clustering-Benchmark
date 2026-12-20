# Sensitivity of visual embeddings to random initialization and fitting parameters

## Scope and reproducibility

The canonical design, M6 sources and checkpoints remain immutable. The accepted worktree HEAD is e94440c993f263da8e23d19365b3dacd8eead3aa. The frozen protocol defines the outcome-independent selection. The unique design covers 24 cells, 12 per balance regime, with two or three observations per overlap by balance combination. The pilot includes only nominal and mixed compositions. A single cell represents each n by p combination.

Use certified/ for accepted pilot evidence. The first register.R attempt failed because the repetition expression needed parentheses. The corrected design.R implements the original protocol. The first pilot launcher lacked the locked R library path and failed before fitting. The root-level failed logs and initial script are preserved. Do not invoke the obsolete register entry point. The certified pilot used R 4.6.2 with the read-only library and RS_EXE defined in docs/visual_m63_supervisor.md. No dependency was installed.

To reproduce registration alone in a future authorized clean directory, copy certified/design.R, protocol.md and supervisor.py there. From the approved worktree with the certified environment and that new directory on PYTHONPATH, use Python -B and the following code.

    from supervisor import monitor,save,out,digest
    monitor("design","design.R")
    save(out/"registration.json",{f:digest(out/f) for f in ["protocol.md","design.R","selection.csv","states.csv","schedule.csv"]})

Compare the frozen CSV digests against certified/registration.json. The pilot entry point is supervisor.py pilot with pilot.R beside it. Reproduction of fits requires separate authorization. Do not rerun these 48 sensitivity fits for M7.3B. The existing verify.py reads certified/ and creates new verification tables exclusively. To repeat verification, copy it and certified/ to a fresh external directory. The schedule covers all 288 sensitivity fits. Subtract the 48 keys in paired_changes.csv using dataset_id, method, seed and condition. Production baselines supply the remaining comparisons without replay fits. The pilot launcher accepts only the four registered pilot IDs.

## Findings and verification

All eight production replays reproduced exact coordinate CSV bytes and final RNG states. Fidelity and supervised eligibility were checked against M5 and M6 with absolute tolerance 1e-10. Set intersections and separately calculated Spearman correlations checked the scoring implementation. Synthetic rigid transformations passed. The Python verifier checked the selection, schedule, unique starts, matched UMAP states, parameter values, coordinate file identities and row alignment. No minority result was undefined. All four datasets included observations without eligible same-label neighbors. The smallest-cluster eligible counts were 9/10, 18/20, 110/112 and 42/51.

Relative to production, the largest additional-seed FAMD residual was 1.06e-9 and UMAP residuals ranged from 0.231 to 1.146. Gower-UMAP local changes ranged from -0.01933 to +0.01200 and global rank changes from -0.13884 to -0.00075. Relative to matched defaults the mean local changes for 5 and 30 fitting neighbors were -0.04958 and -0.00384. Mean local changes for minimum distances 0.01 and 0.30 were -0.00907 and -0.00611. The eight comparisons per condition are nested within four datasets. These results validate measurement and motivate broader evaluation. They cannot establish general method rankings or optimal settings.

## Resources and decision

The four worker durations total 167.048 seconds. Five further datasets per n by p cell imply 835.24 seconds for 240 remaining fits and 1002.288 seconds for the entire design at the measured pace, excluding orchestration and final audit time. This proxy includes the cost of replay checks that need not recur. Time varies with paging, composition and cluster count. Maximum sampled process-tree peak working sets summed to 404.53 MiB. The lowest available memory was 573 MiB. System-wide paging reached 84562 pages output per second with 741 MiB available. No recorded sample met the certified unsafe predicate. All worker launches passed the 1024 MiB RAM and 22 GiB disk gates. Recheck gates before each further dataset and avoid competing memory loads. Persistent stop requests block further fits at boundaries. No interruption was deliberately induced. No full-grid computation was launched.

M7.3A passes pilot certification. Further execution requires explicit approval.
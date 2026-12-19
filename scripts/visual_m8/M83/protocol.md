# M8.3 reproduction

Use a fresh external sibling directory of the approved visual worktree. Copy only this protocol and the Python scripts there. Preserve VisualAnalysis-M81 and VisualAnalysis-M82 as unchanged siblings. Start in the approved worktree at cb3a923748403c79d298a143ec482d324d3d0c05 with the certified M6 Windows environment, R library and RS_EXE settings, Python with assertions enabled, Matplotlib, Pillow and Quarto Pandoc. Use one worker and existing thread limits. Replace NEW with the fresh directory name.

    python -B ../NEW/evidence.py
    python -B ../NEW/synthesis.py
    python -B ../NEW/check.py

Stop on a failed gate. Never reuse an output directory. Verify SHA256SUMS over binary files relative to the manifest directory. Resource logs and rendering metadata may vary. Only aggregate accepted scores and diagnostics. Treat repeated settings as sensitivity checks. No fitting or numerical linkage.

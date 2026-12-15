# Link Start Workspace Rules (`AGENTS.md`)

Follow these rules for every code or feature change in this repository (`C:\Users\bevan\Documents\BeverlyHub\linkstart`):

1. **Always bump the version on every change**
   - Increment the minor version by `+0.1` on every change (for example: `2.1` -> `2.2` -> `2.3`).
   - Update the script's version string(s) in `src/` so the in-game UI badge reflects the new version immediately.

2. **Always rebuild before committing**
   - Run `powershell -ExecutionPolicy Bypass -File .\build.ps1` and confirm exit code `0` and a clean build check.
   - Keep generated outputs (`main.lua`, etc.) in sync with `src/`.

3. **Always commit and push to GitHub after every change**
   - Stage the modified `src/` files, rebuilt output (`main.lua`), and any updated workspace files.
   - Commit with the new version noted in the commit message (e.g. `v2.2: ...`) and push to the repository's remote branch (`origin main`) so `loader.lua` always pulls the latest build.

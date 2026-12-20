# Git & GitHub Guide (for Andrew)

A plain-language guide to getting, playing, and saving the game from any computer.

## Key ideas (30-second version)
- **Repository (repo):** the project folder, stored on GitHub.
- **Commit:** a saved snapshot of changes, with a short message.
- **Push:** upload your commits to GitHub. **Pull:** download others' commits (e.g. Antigravity's).
- **Branch:** a separate line of work. `main` is the official version. Antigravity does each stage on its own branch.
- **Pull Request (PR):** a request to merge a branch into `main`. You review it on GitHub, then click **Merge**.
- **Tag / Release:** a named checkpoint (e.g. `stage-01-restructure`) you can download any time.

## One-time setup on each computer
1. Install **LÖVE 11.5**: https://love2d.org/
2. Install **GitHub Desktop**: https://desktop.github.com/ and sign in with your GitHub account.
3. In GitHub Desktop: **File → Clone repository → `AndrewWood99/Crab_Attack_3`** → choose a local folder → **Clone**.

## Everyday loop
### Get the latest version
1. Open GitHub Desktop and make sure **Current repository** is `Crab_Attack_3` and **Current branch** is `main`.
2. Click **Fetch origin**, then **Pull origin** if it appears.

### Play it
- Drag the `game` folder (inside your local clone) onto LÖVE.

### Review a new stage from Antigravity
1. Antigravity opens a **Pull Request** on GitHub and sends you the link.
2. To playtest before merging: in GitHub Desktop, **Current branch → pick the PR's branch** (e.g. `stage-01-restructure`) → **Fetch/Pull** → play.
3. Happy with it? On the PR page, click **Merge pull request → Confirm merge**.
4. Switch GitHub Desktop back to `main` and **Pull**.

### Save your own changes (art, music, tweaks)
1. Edit or add files in your local clone (e.g. drop an image in `game/graphics/`).
2. GitHub Desktop lists the changed files on the left.
3. Type a short **Summary** (e.g. "Add new player ship sprite") → **Commit to main**.
4. Click **Push origin**. It's now on GitHub, and Antigravity and your other computers can pull it.

> Tip: tell Antigravity when you've pushed something so it pulls before making changes. That avoids conflicts.

## If something looks wrong
- **"Conflict" message:** don't panic and don't force anything. Ask Antigravity to sort it out.
- **Want an old version:** every checkpoint is on the repo's **Tags/Releases** page as a downloadable zip.

---
trigger: always_on
description: Use dedicated Gemini gitconfig when the AI agent creates git commits.
---

When creating a `git commit` as the AI agent, always include `~/.gitconfig-gemini` so commits use the dedicated agent identity without modifying the user's global `~/.gitconfig`:

```powershell
git -c include.path=~/.gitconfig-gemini commit -m "..."
```

(`C:\Users\letwir\.gitconfig-gemini` sets `user.name = Antigravity (Gemini)` and `user.email = gemini-agent@users.noreply.github.com`.)

# Proof-of-concept docs

Working docs for the first build: plan, step guides, results and status. They record experiments, including ones that fail. Once the PoC works, they get replaced by a short, tested setup guide and this folder is deleted.

- [plan.md](plan.md): goals, stack, power safety, updates, stages
- [stage1-guide.md](stage1-guide.md): hardware spike, step by step
- [status.md](status.md): progress checklist
- `stage1-results.md`: versions and findings (created during stage 1)
- [spotify.md](spotify.md): Spotify on the GPi with Soloist, and why Apple Music has no route (stage 7)
- [battery-results.md](battery-results.md): whether the Pi can read the battery (it can't, stock)

Same rule as the rest of the repo: no Wi-Fi details, passwords, keys, tokens, hostnames, IPs, serials or raw logs. Use placeholders such as `<user>`, `<hostname>` and `<wifi>`. Real values stay on your machine in ignored files (`.env`, `**/secrets/`) or on the device.

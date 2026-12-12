# dragos-bootstrap

One command to set up a new Mac from three private repos:

- a **nix-darwin** flake: the machine (software, fonts, macOS settings, `/etc`)
- a **chezmoi** source: the dotfiles in `$HOME`
- a **working repo**: your notes, tasks and docs, cloned to a path you choose

This repo is public and holds only the bootstrap script. It contains no
secrets, and the script has no repo names baked in; you pass them as arguments. All three repos are
cloned over SSH with keys from the 1Password SSH agent.

## Before you start

- Apple Silicon Mac running macOS, logged in as your normal (admin) user.
- Command Line Tools installed (`xcode-select --install`). The script stops
  and says so if `git` is missing.
- The 1Password app installed and signed in.
- The SSH key for the GitHub account that owns the private repos is in
  1Password, in your Personal/Private vault. The agent offers only that vault
  until chezmoi installs its own `agent.toml`; after that it offers the
  "SSH Credentials" vault.
- On a Zscaler-inspected network, the Zscaler Root CA must already be in the
  System keychain (Jamf/Zscaler enrollment puts it there). Wait for
  enrollment to finish before running the script; if `curl` reports
  certificate errors, that is the cause. Nix reads the same keychain.

## Run it

Copy and paste this:

```bash
curl -fsSL https://raw.githubusercontent.com/ivanpointer/dragos-bootstrap/main/bootstrap.sh | bash -s -- IPointer_dragos/nix-darwin IPointer_dragos/chezmoi 'IPointer_dragos/admin:~/Source/dragos/admin'
```

The first two arguments (the nix-darwin and chezmoi repos) are required. The
third, `OWNER/REPO:DESTINATION`, is optional: the working repo and where to
clone it (an absolute path or one starting with `~/`). Quote it so your shell
passes the `~` through for the script to expand. Leave it off to skip that
repo.

The repos can also come from the environment instead of arguments:

```bash
export BOOTSTRAP_NIX_REPO=IPointer_dragos/nix-darwin
export BOOTSTRAP_CHEZMOI_REPO=IPointer_dragos/chezmoi
export BOOTSTRAP_WORK_REPO='IPointer_dragos/admin:~/Source/dragos/admin'
curl -fsSL https://raw.githubusercontent.com/ivanpointer/dragos-bootstrap/main/bootstrap.sh | bash
```

## What it does

1. **Installs Determinate Nix** if it is not already present.
2. **Stops for the 1Password SSH agent.** In 1Password, go to
   Settings → Developer and turn on "Use the SSH agent", then press Return.
   This is the only manual step.
3. **Clones the nix-darwin repo** to `/etc/nix-darwin`, then runs its
   `apply.sh`, which builds and switches the system. It asks for your
   password (sudo) and may ask to move `/etc/zshrc` aside the first time.
4. **Clones the chezmoi repo** to `/etc/chezmoi` and runs `chezmoi apply`.
5. **Clones the working repo**, if you gave one, to the destination you gave. This is last, so
   the git identities and ssh config from the dotfiles are in place. If the repo has an
   executable `script/setup`, it runs it (for example to unlock encrypted folders with a
   key from 1Password). A failure there is a warning: rerun `script/setup` afterwards.

Open a new terminal when it finishes.

## After it finishes: sign back in

Config files come back automatically, but sign-ins are not files and do not.
Run the ones you use:

- `gh auth login` (GitHub CLI)
- `aws sso login --profile <profile>` (AWS)
- `gcloud auth login` (Google Cloud)
- `docker login`, if you use a registry
- JetBrains Toolbox: sign in, then reinstall GoLand and other IDEs
- Chrome, Firefox, Raycast, Slack, Notion and Zoom: sign in so they sync
- 1Password: turn on the SSH agent (done during bootstrap) and the CLI
  integration (Settings → Developer)
- Let your terminal read 1Password's app data: run `op vault list` in it and
  click **Allow** when macOS asks to "access data from other apps". If `op`
  says "No accounts configured" with the integration on, the terminal was
  refused: `tccutil reset SystemPolicyAppData <terminal bundle id>` (Ghostty:
  `com.mitchellh.ghostty`), quit and reopen the terminal, and try again.
  Nix cannot grant this; it is a per-app macOS privacy permission.

## Re-running and recovery

The script is safe to re-run. It skips Nix if installed and skips any repo
already cloned, so after fixing a failure you can run the same command again.

| Symptom | Cause and fix |
| --- | --- |
| "Still no agent socket" | The SSH agent is off. Turn it on in 1Password settings, then re-run. |
| "Clone of … failed" | The agent is not offering the right key. Check the key is in the Personal/Private vault, or in the "SSH Credentials" vault once `agent.toml` is applied. |
| `git` prompts to install developer tools | Run `xcode-select --install`, wait for it to finish, re-run. |
| `apply.sh` fails to build | Fix the flake, then run `/etc/nix-darwin/apply.sh` directly. |
| `chezmoi apply` fails on a 1Password template | Turn on 1Password → Settings → Developer → "Integrate with 1Password CLI", then run `chezmoi apply`. |

## Security

Read the script before piping it to a shell:
[bootstrap.sh](bootstrap.sh). It is short and installs only Nix and what your
own flake declares.

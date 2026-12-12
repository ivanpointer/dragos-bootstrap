# dragos-bootstrap

One command to set up a new Mac from two private repos:

- a **nix-darwin** flake: the machine (software, fonts, macOS settings, `/etc`)
- a **chezmoi** source: the dotfiles in `$HOME`

This repo is public and holds only the bootstrap script. It contains no
secrets and no repo names; you pass those as arguments. Both private repos are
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

Replace the two arguments with `OWNER/nix-darwin-repo` and
`OWNER/chezmoi-repo`:

```bash
curl -fsSL https://raw.githubusercontent.com/ivanpointer/dragos-bootstrap/main/bootstrap.sh | bash -s -- OWNER/nix-darwin-repo OWNER/chezmoi-repo
```

The repos can also come from the environment instead of arguments:

```bash
export BOOTSTRAP_NIX_REPO=OWNER/nix-darwin-repo
export BOOTSTRAP_CHEZMOI_REPO=OWNER/chezmoi-repo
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

Open a new terminal when it finishes.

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

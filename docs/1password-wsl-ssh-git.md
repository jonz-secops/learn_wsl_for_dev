# 1Password SSH Agent + Git in WSL

Use the 1Password SSH agent running on Windows to authenticate Git operations inside WSL distros. No keys on disk inside WSL, no relay processes needed.

Reference: [developer.1password.com/docs/ssh/integrations/wsl](https://developer.1password.com/docs/ssh/integrations/wsl)

## How it works

```text
WSL distro
  → ssh.exe  (Windows OpenSSH binary, called via WSL interop)
    → \\.\pipe\openssh-ssh-agent  (Windows named pipe)
      → 1Password SSH agent
        → your stored SSH key
```

WSL's built-in Windows interoperability lets Linux processes invoke Windows executables directly. Git in WSL is configured to call `ssh.exe` instead of the Linux `ssh` binary. `ssh.exe` talks to the 1Password agent on the Windows side over the named pipe — no socat, no npiperelay needed.

## Prerequisites

Windows side:

- 1Password 8+ installed
- 1Password SSH agent running (see Step 1)
- Windows OpenSSH Authentication Agent service **disabled** (see Step 1)

WSL side:

- Any Linux-based distro imported from this lab
- WSL interop enabled (default; verify below if needed)

## Step 1: Set up the 1Password SSH agent on Windows

**Disable the Windows OpenSSH Authentication Agent service** so 1Password can take over the named pipe:

1. Press `Win+R`, type `services.msc`, press Enter.
2. Find **OpenSSH Authentication Agent**.
3. If present: open it, set **Startup type** to **Disabled**, and stop the service if it is running.

**Enable the 1Password SSH agent:**

1. Open 1Password → your account → **Settings** → **Developer**.
2. Select **Set Up SSH Agent**.
3. Optionally enable **Display key names when authorizing connections**.
4. To keep the agent running when 1Password is minimized: **Settings** → **General** → enable **Keep 1Password in the notification area**.

## Step 2: Add an SSH key to 1Password

1. In 1Password, create a new **SSH Key** item.
2. Select **Add Private Key** → **Generate New Key** → choose `Ed25519` (recommended) or `RSA`.
3. Save the item.
4. Upload the public key to GitHub: [github.com/settings/ssh/new](https://github.com/settings/ssh/new). The 1Password browser extension can autofill this.

## Step 3: Verify the agent is reachable from Windows

In a Windows PowerShell terminal:

```powershell
ssh-add.exe -l
```

Expected: one or more key fingerprints from your 1Password vault. If you see an error instead, the agent is not running — re-check Step 1.

## Step 4: Verify WSL interop is forwarding SSH requests

Inside WSL, run the same Windows binary:

```bash
ssh-add.exe -l
```

You should see the same fingerprint list as from Windows. If you see `command not found`, WSL interop may be disabled. Check:

```bash
grep -i interop /etc/wsl.conf
```

If `enabled = false` is present, change it to `true` and restart WSL:

```powershell
# From Windows PowerShell
wsl --shutdown
```

## Step 5: Configure Git to use ssh.exe

Tell Git in WSL to delegate SSH calls to the Windows binary:

```bash
git config --global core.sshCommand ssh.exe
```

## Step 6: Test the connection

```bash
ssh.exe -T git@github.com
```

1Password will prompt you to authorize the key. After approving, expected output:

```text
Hi <username>! You've successfully authenticated, but GitHub does not provide shell access.
```

## Step 7: Optional — alias ssh and ssh-add

If you want `ssh` and `ssh-add` on the command line to transparently use the Windows binaries, add to `~/.bashrc`:

```bash
alias ssh='ssh.exe'
alias ssh-add='ssh-add.exe'
```

Then reload:

```bash
source ~/.bashrc
```

## Step 8: Optional — Git commit signing with SSH

If your Windows gitconfig already has commit signing configured via 1Password, it will look like:

```text
gpg.format=ssh
gpg.ssh.program=C:/Users/<username>/AppData/Local/Microsoft/WindowsApps/op-ssh-sign.exe
user.signingkey=ssh-ed25519 AAAA...
commit.gpgsign=true
```

WSL needs the same values, but with a different binary. The Windows `op-ssh-sign.exe` cannot be called from WSL — 1Password ships a separate `op-ssh-sign-wsl.exe` at the same Windows path that is WSL-interop compatible.

**Option A — let 1Password generate the snippet:**

1. In 1Password, open the SSH key item.
2. Select **···** → **Configure Commit Signing**.
3. Check **Configure for Windows Subsystem for Linux (WSL)**, then **Copy Snippet**.
4. Paste into `~/.gitconfig` inside WSL.

**Option B — set it manually in WSL** (useful when you already know your key):

```bash
git config --global gpg.format ssh
git config --global commit.gpgsign true
git config --global user.signingkey "ssh-ed25519 AAAA..."   # your public key
git config --global gpg.ssh.program "/mnt/c/Users/<username>/AppData/Local/Microsoft/WindowsApps/op-ssh-sign-wsl.exe"
```

The only difference from the Windows config is the binary name: `op-ssh-sign-wsl.exe` instead of `op-ssh-sign.exe`, accessed via the `/mnt/c/...` WSL mount path.

## Troubleshooting

### `ssh-add.exe -l` in WSL shows "command not found"

WSL interop is off or `ssh.exe` is not on the WSL PATH. Try the full path:

```bash
/mnt/c/Windows/System32/OpenSSH/ssh-add.exe -l
```

If that works, add the OpenSSH directory to your PATH in `~/.bashrc`:

```bash
export PATH="$PATH:/mnt/c/Windows/System32/OpenSSH"
```

### `ssh-add.exe -l` shows no identities

- 1Password must be unlocked and the SSH agent must be running.
- Confirm the key is an **SSH Key** item type (not a Login item with an SSH key field).

### Git commit signing error: `cannot run ... op-ssh-sign-wsl: No such file or directory`

1Password 8.11.18+ changed the MSIX install path. Reconfigure commit signing from scratch using Step 8 above to pick up the updated path.

### Works in one distro but not another

No per-distro configuration is needed beyond `git config --global core.sshCommand ssh.exe`. Confirm you ran that command inside the failing distro and that interop is enabled in its `/etc/wsl.conf`.

# First-Boot Provisioning

After import, WSL starts as root by default for imported distros. Provision once, then switch to non-root dev user.

## Root bootstrap responsibilities

- apt update and baseline package install
- create dev user
- add sudo access
- configure /etc/wsl.conf default user
- optionally enable systemd

## Run root bootstrap

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-root.sh -Raw | wsl -d <DISTRO> -u root -- bash -lc "tr -d '\r' > /tmp/bootstrap-root.sh"
wsl -d <DISTRO> -u root -- bash /tmp/bootstrap-root.sh -u dev
```

If the bootstrap script hits dpkg lock issues on retry, recover first:

```powershell
wsl -d <DISTRO> -u root -- bash -c "dpkg --configure -a && apt-get update"
```

Then restart WSL VM:

```powershell
wsl --shutdown
wsl -d <DISTRO>
```

## User bootstrap responsibilities

- install nvm
- install Node LTS
- enable corepack
- activate pnpm via corepack

## Run user bootstrap

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-user.sh -Raw | wsl -d <DISTRO> -- bash -lc "tr -d '\r' > /tmp/bootstrap-user.sh"
wsl -d <DISTRO> -- bash /tmp/bootstrap-user.sh -n --lts
```

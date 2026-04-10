# Snapshots And Recovery

Use export/import to create reusable baseline snapshots.

## Export

```powershell
wsl --export <DISTRO> D:\WSL\snapshots\<DISTRO>-2026-04-09.tar
```

## Restore as a new distro

```powershell
wsl --import <NEW_DISTRO> D:\WSL\distros\<NEW_DISTRO> D:\WSL\snapshots\<DISTRO>-2026-04-09.tar --version 2
```

## Verify restored distro

Run validation script from this repo against restored distro before real use.

## Safe teardown

```powershell
wsl --terminate <DISTRO>
wsl --unregister <DISTRO>
```

Warning: unregister permanently deletes distro state.

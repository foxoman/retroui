# retro_shizuku

Shell commands with the shell's rights through [Shizuku](https://shizuku.rikka.app/), for a Retro
Nim UI app on an Android phone that is not rooted: a second way to privileged calls beside the
kit's `runAsRoot`. Shizuku is an app of its own, started once by the user (with wireless debugging,
or root); it runs a service as the shell (uid 2000). That is enough to read what Android hides from
apps -- `/proc/swaps`, zram, the memory's pressure, every process with its memory -- and not enough
for `swapon`, which is root's alone.

```nim
import retroui, retro_shizuku
app "Memory", 400, 600:
  if not canRunAsShell(): label "Start Shizuku to see every app's memory"
  else:
    let r = runAsShell("swaps", "cat /proc/swaps")   # (its answer brings the next frame)
    if r.state == adDone: label r.output
```

- `canRunAsShell()`: Shizuku runs and lets the app in.
- `runAsShell(key, command, why)`: answers as `runAsRoot` does -- `adWaiting` until it ran, then
  `adDone` with `code` and `output`; `adRefused` when the user said no in Shizuku; `adNone` where
  there is no Shizuku. The first call asks Shizuku to let the app in.
- `shellNow(command)`: the same, waited for -- for a thread with no frame.
- With it imported, `retroui/sysmon` reads the processes (`setProcessInterval`), the swap areas and
  the pressure through it where there is no root (`privilegedShell`).

Elsewhere -- computers, iOS, the web -- `canRunAsShell` is false and `runAsShell` answers `adNone`.

## Building

Its Java (`src/android/RetroShizuku.java`) reaches Shizuku's API by its class names alone, so
`retroapk` compiles it with the app, nothing to build first. Shizuku's API and its provider go in
the APK from Maven Central:

```sh
retroapk app.nim --maven:dev.rikka.shizuku:api:13.1.5 --maven:dev.rikka.shizuku:provider:13.1.5
```

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

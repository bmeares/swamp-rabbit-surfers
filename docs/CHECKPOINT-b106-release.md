# Sunday Rides desktop playtest follow-up

## Windows crash during play

A player reached gameplay on Windows and the game subsequently crashed. The
session, activity, graphics card and error message are unknown. The playtest
included both Windows 2.66.0 and 2.66.1. The affected version is unconfirmed.
The winter title music change in 2.66.1 has no demonstrated connection to
this report.

On the next Windows test, identify the running version and preserve its
Godot log and any rotated log for the affected session before relaunch.
Compare the last game activity with the Windows application event and any
crash backtrace. Reproduce on the same release and renderer before assigning
a cause. Keep player logs and saves out of the repository.

## Mac first launch

The full app launched successfully on Apple silicon running macOS Tahoe 26.3.
The first load felt slow. The test provided no duration or subsequent load
time. Confirm the exact ZIP before profiling. The original Tahoe download
and the later universal app share all 13,239 game files. The native library
and pack entry order differ.

On the next Mac run, time launch to title and title to a controllable rider
separately. Compare a first and second run on the same machine, preserving
the profile and saves. Record whether the delay occurs before Godot starts,
during startup loading, or after entering a mode. The Intel build on macOS
15.7.4 still needs a device test.

## Release identity

| Download | SHA-256 |
| --- | --- |
| Windows 2.66.0 | `3aa1836047aea2fe8ffdf5d1a4a84c24a6baad63dfe6e40cb87c7d795bac9923` |
| Windows 2.66.1 | `2d4c2246bb5b4a9ba6a7c9e835385d61d0fd30804cb2a446e20d9ace47d39479` |
| Original Mac 2.66.1 | `50d9ddeb90475aa23b075416e808d168521b84cea6567bb1ccd5e116dbb5cb08` |
| Universal Mac 2.66.1 | `d4b6c279a0509505fd69e15275e4acd6aa1d7889184f6596e8520782c8ef90ca` |

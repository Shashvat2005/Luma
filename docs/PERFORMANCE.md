# Playback measurements

Measured 19 December 2026 on an M2 Pro MacBook Pro with 16 GB of memory, macOS 27.0.1 and Xcode 27.3. These are short, isolated component runs. They are not numbers for the complete desktop application.

## Results

The optimized Swift probe hosts the same LoopView in a 960 × 540 point, 2× nonactivating panel. Inputs were locally generated H.264 at 24 fps. The first loop is ten seconds, the 4K test loop five seconds. Each process waits approximately five seconds idle, plays for 20 seconds, then settles for a second and pauses for five seconds. CPU is the change in process user + system CPU seconds divided by wall time, with 100% corresponding to one core. Memory is process lifetime peak RSS from getrusage in MiB. The probe excludes the gallery, database, multiple screens, Dock, WindowServer and separate media services.

| Source | Idle CPU | Loop CPU | Paused CPU | Peak RSS | First advancing timestamp |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1920 × 1080 | 0.415% | 2.007% | 0.029% | 44.45 MiB | 0.167 s |
| 3840 × 2160 scaled to panel | 0.416% | 1.969% | 0.044% | 44.95 MiB | 0.205 s |

Both probes reported that the player was detached at the end. An advancing player timestamp does not measure the first visible frame. The 4K result used a scaled panel. Do not infer that larger media costs less based on one short sample.

A separate 1080p run with Instruments attached measured 1.748% process CPU over 20.20 s. The attached 12-second Time Profiler process summary reported 2.1% average and the profile contained 251 ms of samples. Core Media image queue and Core Animation work appeared in the sample. A prior direct Instruments launch captured only one sample and was discarded. No access-log dropped frame count was available. No GPU, energy, actual hardware decoder use or whole-app memory claim is supported.

## Repeat

Run from the project root on a Mac with a window server. This creates a temporary panel without touching wallpaper configuration. Use a writable local checkout and an authorized input file.

```sh
./scripts/benchmark.sh Luma/Samples/Solstice.mov 20
xcrun swiftc -parse-as-library -O Tools/GenerateSamples.swift -o .build/generate
.build/generate --4k
./scripts/benchmark.sh .build/4K/Solstice.mov 20
```

The generator expects an unused output location. Reuse the existing 4K file on subsequent runs. For Time Profiler, after compiling the probe, run the following with a new trace path.

```sh
.build/playback-probe "$PWD/Luma/Samples/Solstice.mov" 30 &
pid=$!
sleep 7
xcrun xctrace record --template 'Time Profiler' --time-limit 12s --output .build/Playback.trace --attach "$pid"
wait "$pid"
xcrun xctrace toc --input .build/Playback.trace
xcrun xctrace show .build/Playback.trace --track "playback-probe ($pid)" --summary 'Summary: CPU Usage'
```

## Release measurements still required

Targets for the whole process are idle under 0.5% CPU, paused under 0.2%, 1080p under 3% and 150 MB, 4K under 5% and 300 MB. Target cold startup under two seconds and prepared switches under one second. Record at least five runs with AC and battery, window closed and open, same display brightness, each preset and native panel geometry. Compare VideoToolbox telemetry, Metal System Trace, Energy Log, Allocations, leaks and dropped frames. Run eight hours and at least 100 switches. Include decoder service and WindowServer cost separately. Inspect root app versus media-process memory and profile large reference libraries, first-run video hashing, and simultaneous display reconnection.

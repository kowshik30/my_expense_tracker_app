# Measured performance — 7 December 2026

Android emulator, debug build; isolated synthetic in-memory SQLite records with DemoCipher. These numbers exclude production encrypted disk/Keystore initialization and network access. First settled frame includes test pumping, chart animation and initial font/engine warmup. Scroll measurements time a verified vertical list fling until settled; they are not continuous FPS. RSS is the whole warmed process, not per-ledger allocation.

| Rows | Ledger open ms | Chart aggregation ms | Home settled ms | History settled ms | Scroll settled ms | RSS MiB | Build+raster p90 ms |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1,000 | 126 | 3.59 | 2142 | 868 | 2362 | 511.1 | 50.00 |
| 10,000 | 205 | 9.71 | 742 | 729 | 2035 | 532.3 | 42.81 |
| 50,000 | 918 | 38.69 | 944 | 746 | 1962 | 646.8 | 47.17 |

Debug frame timings exceed a 16.7 ms / 60 Hz frame budget; physical-device release profiling remains necessary before a smoothness claim. The first 1k home mount includes engine/font warmup, while later datasets reuse the process. Cold-start comparisons cannot be inferred.

## Host sync processing

Linux Flutter test VM, in-memory database, synthetic zero-latency Sheets transport. Initial sync includes serialization, row batching and local acknowledgment bookkeeping. Unchanged sync includes reading/validating every remote ledger row; it is not a server-side incremental feed. No Google throughput or network latency is measured.

| Rows | Initial sync ms | Unchanged sync ms | Host RSS MiB |
|---:|---:|---:|---:|
| 1,000 | 587 | 172 | 280.9 |
| 10,000 | 3433 | 1568 | 318.9 |
| 50,000 | 16733 | 6949 | 497.8 |

Raw results: performance.json and sync-performance-host.json. Android source: integration_test/final_upgrade_test.dart; host sync source: integration_test/sync_performance_host_test.dart. Production builds use lib/main.dart and do not include the integration-test entry points.

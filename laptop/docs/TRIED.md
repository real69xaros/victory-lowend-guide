# Everything tried, with the result

Each line is a 12-minute run against a control on the same day (`results/runs.md` has the full numbers). Run-to-run noise is
about ±0.15 fps; scene timing makes the freeze counts swing a lot between runs.

## Kept (in `-Fast`)
| Change | Source | Result |
|---|---|---|
| Dathinel/victory-4gb base + overnight greedy set | Dathinel, fxceless | ~3 -> 6.2 fps |
| `BAKE_SOURCES=full` | Dathinel | faces load |
| `TEXTURE_DROP_MIPS=2` | soldsawn / fxceless #610 (3 commits) | textures fit, rooms lit, same fps |
| Texture keep 2 s (`TEXTURE_KEEP_MS`) | quietdom 6b80df14 | 4.3 -> 5.5 fps, no 5 s freezes, no blinking |
| `AMBIENT=1.2`, `AMBIENT_AIR=1.0` | | less milky |
| Volumetrics skipped | trustno1 / fxceless findings | 5.5 -> 6.25 fps |
| `WIDE_MERGE=1` relay copy-back | fxceless #1066 (5 commits) | 6.42 fps, copy-back 27 ms, cutscene copies 56 ms |
| Pipeline waited for in one frame only | fxceless #1234 | on by default in the build |
| Idle host lists let go | cool_fox (Esteban Viera) | build only, off |
| fps box and captures in the Series S path, watchdog hold/patch, skip list as a set, PREMAKE | ours | |
| Windows Game Mode, RTX for victory.exe; GPU scheduling OFF | | GPU scheduling ON = -20 % |
| `-Lowest`: 960x540 + `DROP_MIPS=4` | | +4-7 %, softer |

## Dropped
| Change | Result |
|---|---|
| `INPLACE=1` / `INPLACE_MB` | no RAM saved, slower |
| `LEVELS_ON_DEMAND=0` (edupode's guide) | slower, hazier, objects missing (needs a big card) |
| Heat-haze pass skipped (Mandy) | no gain here |
| Smaller staging / list pools | 600 MB less commit, slower |
| `SKIP_WC_BACK=1` (fxceless #868) | +5 % but picture broken (tables, ground missing) |
| `LIGHT_REFRESH=1` | empty checks 4,500 -> 1,000 a frame but slower, a 4 s stall |
| `TEXTURE_BACK=0` | slower |
| `CARD_FETCH_INFLIGHT=1` | copy-back 23 ms but card 184 ms: 3.7 fps |
| `WIDE_COPY=1` (AnyXboxX c9c9a642) | 5.5 fps |
| `HELPER_PRIORITY=1` (after trustno1 80c70b7) | same fps, worse cutscenes |
| 6 helper threads | 13,000-texture backlog, flat faces |
| `COPY_PLAIN=1` on top | 4.65 fps |
| `DROP_MIPS=1`, `3` | no gain / more freezes |
| Texture budget 1 GB | card under budget but rooms dark |
| `MASKED_PATCH=1` (fxceless 3221ac42) | cutscenes 1.9 fps |
| `SECTION_MB=2` (fxceless #1274) | cutscene copies 196 ms |
| Mandy low-VRAM numbers (`CARD_BUFFERS_MB=512`, `ROOM_FOR_TARGETS 768`) | slower here |
| `ASYNC_PRESENT`, `PARALLEL_REFRESH`, `QUEUE2=0`, `PREMAKE=0` | slower |
| Lower output resolution only | +4 % for 44 % fewer pixels |
| Hardware GPU scheduling | -20 % |

## Other bases on 4 GB / 16 GB
| Base | Result |
|---|---|
| edupode / felicienradio cold-project-vi (Ultra Low preset, 0.3.x) | out of memory at ~2 min (shared GPU memory full), also with a 40 GB page file |
| trustno1-coder/VIctory-NVIDIA (foxhound) | runs; 2.7 fps: the card takes ~315 ms a frame, also with our render-scale patch at 0.5; its CPU side is leaner (copies 15 ms) |
| Older G line (fxceless older base) | 2.8-3.1 fps |
| XCL | does not reach the world on 4 GB |

## Not tried (and why)
- Anything from the leaked Xbox GDK: not legal to use; it would not change the frame-rate limits anyway.
- DLSS upscaling (trustno1 tree only) and FSR 3 / dlssg-to-fsr3 frame generation: need NVIDIA/AMD files; frame generation is poor below ~30 real fps.
- Release executables of other forks: only source builds were run.

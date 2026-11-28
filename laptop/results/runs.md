# Every measured run (RTX 3050 Laptop 4 GB, i5-12450H, 16 GB RAM, Series S, 1280x720 output unless noted)

12 minutes each. Gameplay columns: mean of the last 40 frame lines. Cutscene: frames over 200 ms in the first 6 minutes.
Freezes: frames over 0.9 s in the whole run. What each run changed:

BEAST2 / B6: base set (dath3/dath6 builds). DROP2: + TEXTURE_DROP_MIPS=2. VR1: DROP_MIPS=3 + budget 1 GB. HZ1: AMBIENT 1.2 / AIR 1.0.
KEEP1: + texture keep (dath7). METER1: GPU timing on (slower by itself). VOL1: + volumetrics skipped. LIGHT1: + LIGHT_REFRESH=1.
LIGHT2: + LIGHT_REFRESH + TEXTURE_BACK=0. F7: all of the above (control of 27 Nov evening). LOW1: 960x540 output. COPY1: + COPY_PLAIN.
FETCH2: + CARD_FETCH_INFLIGHT. WIDE1: + WIDE_COPY. PRIO1: + HELPER_PRIORITY. THR1: + priority + 6 threads. DROP3 / DROP4: DROP_MIPS 3 / 4.
MOVEF: F7 walking (W held 430-700 s). T1 / T3: trustno1/foxhound, own settings / + render scale 0.5. B9: dath9 build control.
MP1: + MASKED_PATCH. WM1: + WIDE_MERGE (= -Fast now). SEC1: + SECTION_MB=2. ALL1: MP + WM + SEC.
HAGS1 / LV1 / LV2: after enabling hardware GPU scheduling (LV: Mandy's low-VRAM numbers). NOHAGS1: GPU scheduling off again.

| Run | fps | frame ms (worst) | CPU preparing ms | copies ms / MB | GPU ms | copy-back ms | cutscene fps | card MB used / budget | freezes > 0.9 s |
|---|---|---|---|---|---|---|---|---|---|
| BEAST2 | 6.22 | 161 (185) | 58 | 30 / 84 | 67 | 33 | 3.8 | 3992 / 3368 | 16 |
| B6 | 5.92 | 169 (182) | 67 | 36 / 82 | 63 | 35 | 4.2 | 3994 / 3368 | 16 |
| DROP2 | 5.91 | 169 (196) | 67 | 35 / 80 | 61 | 35 | 3.0 | 3918 / 3368 | 29 |
| VR1 | 5.67 | 178 (221) | 73 | 39 / 79 | 58 | 38 | 3.3 | 3391 / 3368 | 10 |
| HZ1 | 4.24 | 247 (411) | 100 | 66 / 78 | 75 | 41 | 2.5 | 4007 / 3368 | 24 |
| KEEP1 | 5.50 | 186 (337) | 75 | 46 / 76 | 70 | 33 | 3.3 | 4006 / 3368 | 37 |
| METER1 | 5.21 | 193 (224) | 65 | 33 / 82 | 92 | 35 | 3.2 | 3941 / 3368 | 25 |
| VOL1 | 6.25 | 160 (177) | 57 | 30 / 74 | 66 | 31 | 2.8 | 3887 / 3368 | 29 |
| LIGHT1 | 5.16 | 296 (4153) | 77 | 46 / 84 | 73 | 37 | 3.6 | 3967 / 3368 | 19 |
| LIGHT2 | 4.92 | 208 (346) | 72 | 39 / 75 | 78 | 36 | 3.2 | 4020 / 3368 | 22 |
| F7 | 6.20 | 162 (201) | 60 | 31 / 80 | 66 | 33 | 3.8 | 3926 / 3368 | 14 |
| LOW1 | 6.45 | 155 (164) | 56 | 30 / 81 | 64 | 32 | 4.2 | 3914 / 3368 | 12 |
| COPY1 | 4.65 | 216 (280) | 77 | 54 / 69 | 109 | 27 | 3.9 | 3994 / 3368 | 18 |
| FETCH2 | 3.71 | 270 (312) | 56 | 33 / 80 | 184 | 23 | 2.9 | 3864 / 3368 | 7 |
| WIDE1 | 5.48 | 193 (420) | 74 | 40 / 77 | 71 | 36 | 3.0 | 3993 / 3368 | 52 |
| PRIO1 | 6.28 | 159 (171) | 56 | 30 / 79 | 69 | 32 | 2.7 | 3939 / 3368 | 34 |
| THR1 | 5.29 | 195 (262) | 77 | 45 / 86 | 82 | 38 | 3.9 | 3995 / 3368 | 20 |
| DROP3 | 6.29 | 159 (173) | 56 | 29 / 78 | 68 | 32 | 3.1 | 3763 / 3368 | 33 |
| DROP4 | 6.38 | 157 (170) | 56 | 30 / 80 | 67 | 32 | 3.8 | 3720 / 3368 | 12 |
| MOVEF | 6.22 | 161 (172) | 54 | 28 / 71 | 67 | 26 | 4.1 | 3846 / 3368 | 32 |
| T1 | 2.71 | 371 (507) | 43 | 15 / 84 | 316 | 35 | - | 3818 / 3368 | 0 |
| T3 | 2.69 | 372 (387) | 45 | 16 / 85 | 315 | 36 | - | 3903 / 3368 | 0 |
| B9 | 6.30 | 159 (176) | 58 | 30 / 79 | 64 | 33 | 3.3 | 3891 / 3368 | 39 |
| MP1 | 6.28 | 160 (179) | 58 | 31 / 81 | 68 | 32 | 1.9 | 3937 / 3368 | 19 |
| WM1 | 6.42 | 156 (171) | 54 | 28 / 77 | 69 | 27 | 3.9 | 3823 / 3368 | 29 |
| SEC1 | 6.38 | 157 (168) | 56 | 30 / 79 | 67 | 31 | 2.9 | 3955 / 3368 | 20 |
| ALL1 | 6.30 | 159 (171) | 57 | 29 / 82 | 67 | 28 | 2.8 | 3954 / 3368 | 18 |
| HAGS1 | 4.97 | 212 (479) | 82 | 45 / 80 | 72 | 37 | 3.6 | 3983 / 3368 | 26 |
| LV1 | 4.62 | 218 (314) | 82 | 37 / 86 | 102 | 48 | 3.7 | 3873 / 3368 | 25 |
| LV2 | 5.43 | 184 (203) | 70 | 30 / 80 | 81 | 42 | 2.5 | 3783 / 3368 | 33 |
| NOHAGS1 | 6.38 | 157 (188) | 58 | 30 / 80 | 66 | 29 | 1.7 | 3936 / 3368 | 13 |

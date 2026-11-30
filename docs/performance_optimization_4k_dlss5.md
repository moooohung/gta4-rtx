# 4K Path Tracing & DLSS 5 Performance Optimization Guide

This document summarizes practical optimizations for running **GTA IV RTX Remix** at 4K with **DLSS Ray Reconstruction**, **DLSS Frame Generation**, and **DLSS 5 (Neural Rendering)** on hybrid Intel CPUs and Ada Lovelace GPUs (e.g., RTX 4090).

---

## 1. Hybrid CPU P-Core Isolation (`_LaunchWithProcessorAffinity_PCoresOnly_GTA4.bat`)

The stock `_LaunchWithProcessorAffinity_4Cores_GTA4.bat` assigns the first 4 physical cores to `GTAIV.exe` and gives **all remaining logical processors**—including Efficiency (E) cores on Intel 12th/13th/14th Gen & Core Ultra CPUs—to `NvRemixBridge.exe`.

`_LaunchWithProcessorAffinity_PCoresOnly_GTA4.bat` queries Windows `GetSystemCpuSetInformation` (`EfficiencyClass`) dynamically:
- Identifies Performance (P) cores only (`EfficiencyClass == max`).
- Splits P-core logical processors cleanly between `GTAIV.exe` (up to 4 physical P-cores) and `NvRemixBridge.exe` (remaining P-cores).
- **Excludes E-cores** from both processes and sets `High` process priority.
- Falls back cleanly to splitting all logical processors on non-hybrid CPUs (e.g., AMD Ryzen).
- If `GTAIV.exe` is already running (for example, launched from Steam), it skips launching a duplicate instance and applies the affinity masks live.

---

## 2. 4K + DLSS 5 Performance Preset (`dlss5_4k_performance.conf`)

Added to `rtx_comp/addon_settings/presets/dlss5_4k_performance.conf` (selectable via `F4` -> `Comp Settings` -> `Setting Presets`):

- **Sparse Rendering**: `samplingRate = 0.55` (down from `0.85`). With DLSS-RR + DLSS 5 active, missing samples are reconstructed cleanly with minimal visual difference while cutting primary/secondary RT cost significantly.
- **ReSTIR DI & Indirect Bounces**:
  - `rtx.di.initialSampleCount = 24`, `spatialSamples = 1`, `disocclusionSamples = 1`
  - `rtx.pathMaxBounces = 1` (relying on SHARC cache for multi-bounce indirect lighting) with tuned Russian Roulette termination (`0.45` / `0.8`).
- **Volumetrics & Nubis3 Clouds**:
  - `froxelDepthSlices = 24`, `froxelGridResolutionScale = 12`, `spatialReuseMaxSampleCount = 4`
  - `cloudViewSamplesMax = 64`
- **Frame Generation & OMM**:
  - `rtx.dlfg.litePreset = True` (uses the lightweight DLSS-FG model)
  - `rtx.opacityMicromap.buildRequests.enableParticles = False` (avoids exhausting the 1.5 GiB OMM cache budget on particle effects)
- **Natural Multi-Pass DLSS 5 Balance**:
  - `structuralStrength = 0.6`, `toneStrength = 0.65`, `skinStructureStrength = 0.4` to prevent over-sharpening / waxy faces when using `passCount = 2`.

> **Important Companion Setting in `rtx_comp/comp_settings.toml`:**
> The Compatibility Mod enforces `remix_override_rtxdi_samplecount = 64` by default on every frame. To keep `rtx.di.initialSampleCount = 24` effective, also set:
> ```toml
> remix_override_rtxdi_samplecount = 24
> unpin_main_thread = true
> nocull_dist_far_static = 350.00
> nocull_extended_dist = 350.00
> translate_game_lights_cull_threshold_out_of_view = 0.15
> water_detail_radius = 200.00
> ```

---

## 3. Optional Notes on DLSS 5 Scaling & Multi-Frame Generation (External Tools)

- **Why Remix built-in DLSS-NR runs at full display resolution**:
  RTX Remix applies `rtx.neuralUplift` after DLSS-RR (which denoises and upscales in a single pass), so `rtx.neuralUplift` processes full output pixels (e.g., `3840x2160`). At `passCount = 2`, this becomes the dominant GPU bottleneck on RTX 4090.
- **External / community alternatives** (not bundled in this repository):
  - Users running 4K output who want 1080p-cost 2-pass DLSS 5 or 3x+ Multi-Frame Generation on RTX 40-series GPUs can evaluate community Vulkan wrappers (such as [dashdogy/MFG-Unlocker](https://github.com/dashdogy/MFG-Unlocker)), configuring 50% resolution scale with Residual + Edge-Aware upsampling while keeping `rtx.neuralUplift.enable = False` in Remix to avoid double execution.

---

## 요약 (Korean Summary)

1. **`_LaunchWithProcessorAffinity_PCoresOnly_GTA4.bat`**: Intel 하이브리드 CPU(예: i7-13700K)에서 Windows `GetSystemCpuSetInformation`으로 P코어만 자동 판별해 `GTAIV.exe`와 `NvRemixBridge.exe`에 분리 할당하고 E코어를 배제합니다.
2. **`dlss5_4k_performance.conf`**: 4K 패스트레이싱 + DLSS-RR + DLSS 5 환경에서 화질 손실을 최소화하면서 RT·볼류메트릭·구름·FG 부하를 구조적으로 낮춘 프리셋입니다(`F4` → `Comp Settings` → `Setting Presets`에서 선택 가능). `comp_settings.toml`의 `remix_override_rtxdi_samplecount`도 함께 `24`로 맞추면 효과가 온전히 유지됩니다.

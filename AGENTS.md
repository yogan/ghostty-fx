When editing or testing shaders, see [Changing a shader](shaders/fx/README.md#changing-a-shader) for the offline preview and the macOS coordinate, long-uptime, and transparency pitfalls.

A preset's power or battery cost, a new preset, or the FX page (live previews, measured cost, applying a preset): see [Battery cost](shaders/fx/README.md#battery-cost).

**Measuring** live GPU power is one tool chain: `tools/watch-power.py` → `compare-power.py` → `shader.py measure`, for an optimization, a check of a new effect and an FX page update alike. When a measurement needs something new, extend these tools: one sampler keeps every result comparable and importable into the FX page. The user runs them in their own terminal (root); give them the command. Offline `shader.py bench` timings rank shaders, never stand in for watts.

**Reuse** before asking for a run: `tools/paired-runs/` and `tools/power*.json` may already hold the answer.

**The FX page** takes runs only through `compare-power.py profile`, `shader.py headers` and `shader.py page`, once the user keeps the change. A kept change to a preset's look or cost is finished when the FX page and headers are updated from runs on both displays, or when its commit names the display still showing older figures.

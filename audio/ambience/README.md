# Sounds of the place (`audio/ambience/`)

Procedural ambient soundscapes (G5): wind (speed + altitude), birds by day, insects at dusk and night, distant road noise, and stream water.

- `ambience_synth.gd`: Generates five seamless looping `AudioStreamWAV` clips once in pure GDScript (`22050 Hz`, mono, 16-bit PCM). No external recordings.
- `world_ambience.gd`: Mixes the five loops on a quiet `Ambience` audio bus (`-12 dB` trim, capped gain `<= 0.42`) so the engine remains primary. Updates only smoothed volume/pitch values each frame (`<< 0.2 ms` budget).

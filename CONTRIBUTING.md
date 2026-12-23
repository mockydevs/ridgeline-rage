# Contributing

## Conventions
- GDScript with static types on every variable, parameter and return value. Tabs for indentation.
- SI units. Godot axes: **-Z is forward, +X is right, +Y is up**.
- Positive steer and positive lean both mean **right**. Suspension compression is positive when compressed.
- Tuning numbers belong in `BikeSpec` or `SurfaceSpec`, not in code.
- A bike reads only `RiderInput`. It never reads the keyboard or gamepad itself.
- Physics code runs in `_physics_process` or `_integrate_forces` and must not depend on frame rate.
- Online play is planned from the start: gameplay code must not assume there is only one player, and a server must never trust a client for money, results or hits.
- Never commit passwords, keys, tokens or server addresses.
- Comments explain why, not what.

## Pull requests
- One subject per pull request, touching only the files it needs.
- Add tests in `tests/unit/`. Assert physical behaviour, not the implementation's own formula.
- Never weaken a test to make it pass.
- Do not add assets without a licence that allows redistribution. Log each one in `ASSET_LICENSES.md`.
- Stock art under a personal or paid licence (Vecteezy, Shutterstock and similar) may not be committed, even when modified: those licences do not allow sharing files in a public repository. Keep it in `private-assets/`, which Git ignores.
- No names, logos or content from existing games or motorcycle brands.

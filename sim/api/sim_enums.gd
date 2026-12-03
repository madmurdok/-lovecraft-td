class_name SimEnums
extends RefCounted
## LT-134: sim <-> presentation enums, moved out of SimState.

enum Outcome {NONE, WON, LOST}
## Wave flow (LT-5). NONE = no WaveDirector attached (tests with ScriptedSpawner);
## DONE = the last wave was cleared (the win follows in the same tick).
enum Phase {NONE, BUILD, WAVE, DONE}
## Sanity thresholds, sanest first (GDD §5.3; sanity.json `thresholds`). Derived from
## `sanity` by Simulation.sanity_state_for; MADNESS only at exactly 0 (LT-10).
enum SanityState {LUCID, WHISPERS, FRAYING, MADNESS}
## LT-179: the current wave's flood. NONE = no flood (or the water is gone); PENDING = the
## set is frozen, the rise has not started; RISING up to the peak; FALLING after it.
enum FloodPhase {NONE, PENDING, RISING, FALLING}
## LT-192: the rifts of the next or current wave. NONE = no rift (or closed); PLANNED = sites
## drawn by day; FROZEN = counts fixed at the wave start, not open yet; OPEN = spawning.
enum RiftPhase {NONE, PLANNED, FROZEN, OPEN}

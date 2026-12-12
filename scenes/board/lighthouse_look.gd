class_name LighthouseLook
extends RefCounted
## LT-217 §9.1: which look the lighthouse building wears. One constant, read by Lighthouse3D;
## a look is a value here and a branch in Lighthouse3D._make_visual.
## Static, never instanced.

const PROCEDURAL := 0  ## look A (§3): the tower built from primitives by LighthouseBuilder
## LT-242 (c) / LT-243: a painted card (assets/lighthouse/) standing on a taller 3D plinth,
## with the flat 2D ground beam from the painted lamp (no 3D shaft, no lens bars).
const PAINTED := 1
const DEFAULT := PAINTED

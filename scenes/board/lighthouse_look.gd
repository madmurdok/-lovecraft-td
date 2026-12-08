class_name LighthouseLook
extends RefCounted
## LT-217 §9.1: which look the lighthouse building wears. One constant, read by Lighthouse3D;
## a painted look (brushwork task) adds a value here and a branch in Lighthouse3D._make_visual.
## Static, never instanced.

const PROCEDURAL := 0  ## look A (§3): the tower built from primitives by LighthouseBuilder
const DEFAULT := PROCEDURAL

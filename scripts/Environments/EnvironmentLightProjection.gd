## Read-only projection output from an environment's lighting simulation.
## The caller owns target. Bindings must never attach it to the source scene.
@abstract
extends Node2D

enum ProjectionChange { GEOMETRY, LIGHT, AMBIENT, CASTERS }
signal projection_changed(change: ProjectionChange)

@abstract func has_projection_sample() -> bool
@abstract func configure_projection(target: ShaderMaterial) -> void
@abstract func copy_projection_light(target: ShaderMaterial) -> void
@abstract func copy_projection_ambient(target: ShaderMaterial) -> void
@abstract func copy_perspective_casters(target: ShaderMaterial) -> void

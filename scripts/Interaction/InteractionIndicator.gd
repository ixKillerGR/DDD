extends Node2D
class_name InteractionIndicator
## World-space "press [key]" prompt that floats above an interactable.
##
## Uses `top_level` so this node's own render transform is completely
## independent of whatever scale/rotation its parent interactable has.
## That's what actually fixes the "huge/misplaced button" bug: the old
## version tried to *counteract* the parent's scale every frame, which is
## fragile and stacked badly with any per-instance scale on the parent
## (e.g. a Door placed at 0.6 scale in one room, with InteractingComponents
## itself scaled 1.665 to try to compensate). Now the parent's scale never
## touches this node's rendering at all — the parent only supplies a
## position for this node to follow.
##
## PRESENTATION SYSTEM: this indicator can present as one of several
## IndicatorType "styles" (Passage / Door / NPC / Item / Environmental /
## Default). A style is nothing more than data — see IndicatorStyleData.gd.
## This script owns the ONE implementation of follow/show/hide/bob/lock-driven
## visibility; style only changes which texture/size/motion numbers that
## single implementation reads. Adding another style never means adding
## another script.

## The six interaction-category presentations this system currently
## supports. DEFAULT is intentionally value 0 so a style_library entry
## with no type set, or a lookup for a type nobody configured, degrades to
## the generic/fallback look instead of an arbitrary one. Values are
## serialized numerically in scene files: APPEND new types, never insert
## or reorder — that would silently reassign existing interactions.
enum IndicatorType {
	DEFAULT,      ## Miscellaneous / fallback interactables.
	DOOR,         ## Doors, entrances, exits, gates, access points.
	NPC,          ## Talking to a character.
	ITEM,         ## Keys, documents, pickups, collectibles.
	ENVIRONMENT,  ## Switches, mechanisms, investigation points.
	PASSAGE,      ## Invisible doorways / walkable thresholds without a door sprite.
}

## Used ONLY if `style_library` has no entry for the requested type AND no
## DEFAULT entry either (a misconfigured library). Keeps a missing/broken
## style resource from silently producing an invisible or degenerate
## indicator. These are the original hand-tuned single-style values.
const FALLBACK_DISPLAY_SIZE: Vector2 = Vector2(48, 48)
const FALLBACK_BOB_AXIS: Vector2 = Vector2(0, 1)
const FALLBACK_BOB_DISTANCE_RATIO: float = 0.12
const FALLBACK_BOB_LEG_DURATION: float = 0.28
const FALLBACK_EXPAND_DURATION: float = 0.15

## Bob travel scales with prompt height so it reads as a gentle float, not
## a shake, and stays sane at any display_size — applied to every style.
const BOB_MIN_DISTANCE_PX: float = 1.5
const BOB_MAX_DISTANCE_PX: float = 6.0

## Screen-pixel gap kept between the prompt and the viewport edge when the
## anchor position gets clamped into view (see _follow_anchor).
const SCREEN_EDGE_MARGIN_PX: float = 24.0

const KEY_FONT_RATIO: float = 0.5
const MIN_FONT_SIZE: int = 6

## Distance (screen px) from the visual's bottom edge to the tip of the
## threshold marker triangle (PASSAGE style). Keeps the marker's point
## just inside the box's bottom edge.
const THRESHOLD_MARKER_BOTTOM_INSET_PX: float = 7.0

## One IndicatorStyleData per supported IndicatorType. Configured once on
## the shared InteractionIndicator.tscn (see that file) so every
## interactable in the game draws from the same palette of looks. To add
## another style: add the value to IndicatorType above, then add one more
## entry here with that type set — no other code changes.
@export var style_library: Array[IndicatorStyleData] = []

## Which entry in `style_library` this indicator instance should present.
## Set by InteractionStarter (from its own `indicator_type` export) right
## after instancing this scene, before it's added to the tree.
@export var indicator_type: IndicatorType = IndicatorType.DEFAULT

## Optional per-instance override for this ONE indicator, when the shared
## type default isn't right for it (an oversized door, a tiny prop, a
## bespoke examination point). Leave null — the overwhelming common case —
## to use style_library's entry for `indicator_type` unchanged.
@export var style_override: IndicatorStyleData = null

## Constant world-space offset from the interactable's origin at which the
## prompt is anchored (negative Y = up). InteractionStarter sets this from
## its own `indicator_offset` export right after instancing this scene —
## don't hand-drag this node's position in the editor, it's recalculated
## every frame (see _process below) and a manual drag gets overwritten the
## moment the scene runs. To reposition, change `indicator_offset` on the
## InteractionStarter instance instead.
@export var world_offset: Vector2 = Vector2(0, -80)

@onready var visual: Control = $Visual
@onready var texture_rect: TextureRect = $Visual/IndicatorTexture
@onready var key_label: Label = $Visual/KeyLabel

## Optional minimalist-style children (see IndicatorStyleData): a thin
## dark rounded backing behind the key glyph and a small downward
## triangle marking the exact threshold. Both stay hidden unless the
## applied style enables them; existing styles never touch them.
@onready var key_backing: Panel = $Visual/KeyBacking
@onready var threshold_marker: Polygon2D = $Visual/ThresholdMarker

var _bob: ArrowBob = null
var _tween: Tween = null
var _base_position: Vector2 = Vector2.ZERO
var _bob_distance_px: float = 2.0
var _bob_axis: Vector2 = FALLBACK_BOB_AXIS
var _bob_leg_duration: float = FALLBACK_BOB_LEG_DURATION
var _expand_duration: float = FALLBACK_EXPAND_DURATION
var _anchor: Node2D = null
var _style_by_type: Dictionary[IndicatorType, IndicatorStyleData] = {}
## Camera zoom (x component) this node's scale currently compensates for.
## 0.0 = not synced yet. See _sync_camera_zoom().
var _zoom_compensation: float = 0.0


func _ready() -> void:
	# Detach from the parent's transform entirely. `position`/`scale` below
	# now mean "final on-screen position/scale", full stop — no ancestor
	# scale, rotation, or flip ever leaks into this node again.
	top_level = true
	rotation = 0.0
	scale = Vector2.ONE
	_anchor = get_parent() as Node2D

	# EXPAND_IGNORE_SIZE stops the TextureRect from reporting the SOURCE
	# PNG's pixel size as its own minimum size. That was the actual cause
	# of the giant button in both screenshots: no matter what we set
	# `visual.size` / `custom_minimum_size` to below, the TextureRect kept
	# re-expanding itself back to the raw texture resolution, because its
	# default expand_mode (EXPAND_KEEP_SIZE) treats the texture's native
	# size as a hard minimum that silently overrides a smaller assigned size.
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	key_label.custom_minimum_size = Vector2.ZERO
	key_label.clip_text = true

	# The key glyph is rasterized in WORLD space and then scaled up by the
	# camera zoom, so any anti-aliasing fringe gets stretched into a soft blur.
	# The label uses a pixel font (PixeloidMono); turning its anti-aliasing off
	# keeps the letter a hard, crisp pixel-art glyph when upscaled.
	var key_font: Font = key_label.get_theme_font("font")
	if key_font is FontFile:
		(key_font as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_NONE

	_rebuild_style_lookup()
	# Deferred so the player Camera2D (a sibling that may be instanced later
	# in the scene tree) is active when we read the zoom for screen-space
	# sizing inside _apply_style.
	call_deferred("_apply_style", _resolve_style())

	_follow_anchor()

	# Only re-anchor every frame while actually visible. A house full of
	# interactables (doors, drawers, notes, props...) each carries one of
	# these; ticking _process() unconditionally for every one of them for
	# the entire session - including ones the player isn't near or can't
	# even see - is unnecessary work that scales with interactable count.
	set_process(false)


func _process(_delta: float) -> void:
	# Re-anchored every frame while visible so this also works for
	# interactables that move (NPCs, etc.), not just static ones like the
	# Door. Cheap: one vector add, no scene-tree searching. Disabled
	# whenever the indicator is hidden (see show_indicator/hide_indicator).
	_follow_anchor()
	_sync_camera_zoom()


func _follow_anchor() -> void:
	if not is_instance_valid(_anchor):
		return
	var target: Vector2 = _anchor.global_position + world_offset

	# Keep the prompt inside the camera's visible rect (with a small margin).
	# At normal zoom the anchored position is well inside the view and this
	# clamp changes nothing. At high zoom, the world-space offset can push the
	# prompt past the edge of the (much smaller) visible slice of world —
	# without the clamp the prompt would be off-screen and invisible while
	# the player stands right next to the interactable.
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null and cam.zoom.x > 0.0:
		var zoom: float = cam.zoom.x
		var view_size: Vector2 = get_viewport().get_visible_rect().size / zoom
		# visual.size is in local (screen) pixels and this node's scale is
		# 1/zoom, so the prompt's half-size in world units is size / 2 / zoom.
		var half_prompt: Vector2 = visual.size / (2.0 * zoom)
		var margin: float = SCREEN_EDGE_MARGIN_PX / zoom
		var half_bounds: Vector2 = view_size / 2.0 - half_prompt - Vector2(margin, margin)
		var center: Vector2 = cam.get_screen_center_position()
		target.x = clampf(target.x, center.x - half_bounds.x, center.x + half_bounds.x)
		target.y = clampf(target.y, center.y - half_bounds.y, center.y + half_bounds.y)

	global_position = target


func _sync_camera_zoom() -> void:
	## Keeps this prompt a constant ON-SCREEN size regardless of the active
	## camera's zoom level.
	##
	## The visual is sized in screen pixels (see _apply_style); this node
	## renders in world space (top_level), where 1 local pixel becomes
	## `zoom` screen pixels at the current camera. Setting this node's scale
	## to 1/zoom makes every local pixel render as exactly one screen pixel.
	##
	## Called every frame while visible (plus once at show/style time) so
	## zoom changes AFTER this indicator was created are also compensated:
	## a designer changing the player camera's zoom, or TriggerZone's
	## cutscene zoom tween. The previous approach divided display_size by
	## the zoom read ONCE in _ready() — if the camera wasn't current at that
	## moment (or its zoom changed later), the prompt baked in the wrong
	## size and rendered zoom-times too big forever.
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam == null or cam.zoom.x <= 0.0:
		return
	if is_equal_approx(cam.zoom.x, _zoom_compensation):
		return
	_zoom_compensation = cam.zoom.x
	scale = Vector2.ONE / cam.zoom


func show_indicator(key_text: String) -> void:
	if visual == null:
		await ready
	key_label.text = key_text
	_stop_bob()
	_kill_tween()

	set_process(true)
	_follow_anchor()
	_sync_camera_zoom()

	visual.visible = true
	visual.scale = Vector2.ZERO

	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(visual, "scale", Vector2.ONE, _expand_duration)
	# Chained callback instead of `await tween.finished`: a killed tween
	# never emits "finished", so awaiting it strands the coroutine.
	_tween.tween_callback(_start_bob)


func hide_indicator() -> void:
	if visual == null:
		await ready
	_stop_bob()
	_kill_tween()

	if not visual.visible:
		return

	# Cubic (not BACK): EASE_IN + TRANS_BACK briefly pushed the scale ABOVE
	# 1 before shrinking — a visible "puff" glitch.
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(visual, "scale", Vector2.ZERO, _expand_duration)
	_tween.tween_callback(func() -> void:
		visual.visible = false
		set_process(false)
	)


func _apply_style(style: IndicatorStyleData) -> void:
	## Sizes/fonts/motion for the resolved style. Runs once, from _ready(),
	## after the style has been looked up — everything here reads `style`,
	## nothing here decides WHICH style; that's _resolve_style()'s job.
	if style.use_texture:
		if style.texture != null:
			texture_rect.texture = style.texture
			texture_rect.visible = true
		# else: keep whatever texture the .tscn already assigned as a
		# last-resort visual, so a style with a forgotten texture never
		# renders completely blank.
	else:
		# Deliberately textureless style (e.g. PASSAGE): clear AND hide
		# the texture rect so the scene's default art can never leak
		# through underneath the minimalist presentation.
		texture_rect.texture = null
		texture_rect.visible = false

	# display_size is documented as ON-SCREEN pixels. Size the visual in
	# screen pixels here; _sync_camera_zoom() then sets this node's scale to
	# 1/zoom (re-checked every frame while visible), so the prompt renders at
	# a true screen-pixel size regardless of zoom level — including zoom
	# values read at any time after this indicator was created.
	var final_size: Vector2 = _aspect_fit(style.display_size)

	visual.custom_minimum_size = final_size
	visual.size = final_size
	visual.pivot_offset = final_size / 2.0
	visual.position = -final_size / 2.0
	_base_position = visual.position
	visual.scale = Vector2.ZERO
	visual.visible = false

	# KeyLabel is full-rect anchored to Visual, so its size tracks
	# Visual's size automatically — manually setting `size` here fought the
	# anchors (spawning "size will be overridden" warnings every load) and
	# was overridden anyway.
	key_label.position = style.label_offset
	var font_px: int = style.key_font_size
	if font_px <= 0:
		# Ratio path: final_size.y is in screen pixels, so the product below
		# is a screen-pixel font size (~half the box height).
		font_px = maxi(MIN_FONT_SIZE, int(final_size.y * KEY_FONT_RATIO))
	else:
		# Explicit key_font_size is specified in ON-SCREEN pixels (matching
		# display_size). The node-level 1/zoom scale set by _sync_camera_zoom
		# converts local pixels to screen pixels, so no division is needed.
		font_px = maxi(1, font_px)
	key_label.add_theme_font_size_override("font_size", font_px)

	# Transparent = keep the shared InteractionTheme label color (all
	# existing styles); a visible color applies per-style (PASSAGE).
	if style.key_font_color.a > 0.0:
		key_label.add_theme_color_override("font_color", style.key_font_color)
	else:
		key_label.remove_theme_color_override("font_color")

	# Minimalist-style extras. Both children ride the Visual control's
	# transform, so they scale with the entrance tween and travel with the
	# ArrowBob exactly like the key glyph does.
	if key_backing != null:
		key_backing.visible = style.key_backing
	if threshold_marker != null:
		threshold_marker.visible = style.threshold_marker
		if style.threshold_marker:
			# Bottom-center of the box, pointed downward at the
			# threshold the prompt belongs to.
			threshold_marker.position = Vector2(
				final_size.x * 0.5,
				final_size.y - THRESHOLD_MARKER_BOTTOM_INSET_PX
			)

	_bob_axis = style.bob_axis
	_bob_leg_duration = style.bob_leg_duration
	_expand_duration = style.expand_duration
	_bob_distance_px = clampf(
		final_size.y * style.bob_distance_ratio,
		BOB_MIN_DISTANCE_PX, BOB_MAX_DISTANCE_PX
	)

	# Compensate the current camera zoom right away (if a camera is already
	# active); _process re-syncs it every frame while visible.
	_zoom_compensation = 0.0
	_sync_camera_zoom()


func _resolve_style() -> IndicatorStyleData:
	## style_override always wins (a deliberate per-instance choice).
	## Otherwise look up `indicator_type` in the library, falling back to
	## DEFAULT, then to a built-in emergency style, so a content mistake
	## (empty library, missing DEFAULT entry, unassigned type) degrades
	## gracefully instead of throwing or rendering nothing.
	if style_override != null:
		return style_override

	if _style_by_type.has(indicator_type):
		return _style_by_type[indicator_type]

	if _style_by_type.has(IndicatorType.DEFAULT):
		push_warning(
			"InteractionIndicator '%s': style_library has no entry for %s; falling back to DEFAULT." % [get_path(), IndicatorType.keys()[indicator_type]]
		)
		return _style_by_type[IndicatorType.DEFAULT]

	push_warning(
		"InteractionIndicator '%s': style_library has no DEFAULT entry; using built-in emergency fallback values." % get_path()
	)
	return _build_emergency_fallback_style()


func _rebuild_style_lookup() -> void:
	_style_by_type.clear()
	for style: IndicatorStyleData in style_library:
		if style == null:
			continue
		if _style_by_type.has(style.indicator_type):
			push_warning(
				"InteractionIndicator '%s': style_library has more than one entry for %s; keeping the first, ignoring the rest." % [get_path(), IndicatorType.keys()[style.indicator_type]]
			)
			continue
		_style_by_type[style.indicator_type] = style


func _build_emergency_fallback_style() -> IndicatorStyleData:
	var fallback := IndicatorStyleData.new()
	fallback.indicator_type = IndicatorType.DEFAULT
	fallback.texture = texture_rect.texture  # whatever the .tscn already has
	fallback.display_size = FALLBACK_DISPLAY_SIZE
	fallback.bob_axis = FALLBACK_BOB_AXIS
	fallback.bob_distance_ratio = FALLBACK_BOB_DISTANCE_RATIO
	fallback.bob_leg_duration = FALLBACK_BOB_LEG_DURATION
	fallback.expand_duration = FALLBACK_EXPAND_DURATION
	return fallback


func _aspect_fit(bounds: Vector2) -> Vector2:
	## Fits the texture's native aspect ratio inside `bounds` without ever
	## stretching it (InteractButtonBox.png is not square).
	if texture_rect.texture == null or bounds.y <= 0.0:
		return bounds
	var tex_size: Vector2 = texture_rect.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return bounds
	var tex_aspect: float = tex_size.x / tex_size.y
	var bounds_aspect: float = bounds.x / bounds.y
	if tex_aspect >= bounds_aspect:
		return Vector2(bounds.x, bounds.x / tex_aspect)
	return Vector2(bounds.y * tex_aspect, bounds.y)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _start_bob() -> void:
	_stop_bob()
	_bob = ArrowBob.new()
	_bob.axis = _bob_axis
	_bob.distance_px = _bob_distance_px
	_bob.leg_duration = _bob_leg_duration
	visual.add_child(_bob)
	_bob.attach_to(visual)


func _stop_bob() -> void:
	if _bob != null and is_instance_valid(_bob):
		_bob.queue_free()
	_bob = null
	# Snap back to the anchored position so a bob interrupted mid-leg can't
	# leave the prompt floating off-center.
	if visual != null:
		visual.position = _base_position

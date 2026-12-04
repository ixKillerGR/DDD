extends Control
class_name InteractionChoiceUI


signal dialogue_finished
signal choice_selected(choice_index: int, choice_text: String)
signal perspective_close_requested


enum DialoguePresentationMode {
	BOXED,
	CINEMATIC_LETTERBOX,
	PERSPECTIVE_INTERACTION,
}


# ============================================================================
# PAUSE BLOCKING
# ============================================================================

const PAUSE_BLOCKING_GROUP: StringName = &"pause_blocker"


# ============================================================================
# TYPEWRITER
# ============================================================================

@export_range(10.0, 240.0, 1.0)
var characters_per_second: float = 35.0

@export_range(0.0, 0.30, 0.01)
var punctuation_pause: float = 0.045


# ============================================================================
# TYPEWRITER AUDIO
# ============================================================================

const TYPING_SOUND_NORMAL_VOLUME_DB: float = 0.0
const TYPING_SOUND_FADE_OUT_VOLUME_DB: float = -40.0
const TYPING_SOUND_FADE_OUT_DURATION: float = 0.15


# ============================================================================
# DIALOGUE BOX ANIMATION
# ============================================================================
# The open animation slides the box up from below the screen edge with a
# slight overshoot (TRANS_BACK) and settles with a tiny secondary "breath"
# scale so the box doesn't feel like it just stops dead the instant it hits
# 1.0. Close is a slide-down + fade — a box shouldn't overshoot on the way
# out, that reads as a physics bug rather than a flourish.

const BOX_OPEN_DURATION: float = 0.38
const BOX_OPEN_OVERSHOOT: float = 1.02
const BOX_SETTLE_DURATION: float = 0.14
const BOX_CLOSE_DURATION: float = 0.22

# How far below the screen edge the box starts (px). The slide-up from
# off-screen gives the entrance physical weight — it arrives from somewhere
# rather than just appearing.
const BOX_SLIDE_UP_DISTANCE: float = 80.0

# Drop shadow offset from the dialogue box (px down-right).
const SHADOW_OFFSET: Vector2 = Vector2(6.0, 8.0)
const SHADOW_FADE_IN_DURATION: float = 0.3
const SHADOW_FADE_OUT_DURATION: float = 0.18


# ============================================================================
# CINEMATIC LETTERBOX
# ============================================================================

const CINEMATIC_OPEN_DURATION: float = 0.40
const CINEMATIC_CLOSE_DURATION: float = 0.25
const CINEMATIC_CONTENT_FADE_DURATION: float = 0.22

# -- Cinematic subtitle geometry ----------------------------------------------
# The two content margins are SubtitleContent's resting offsets inside
# BottomBar and are ALSO authored verbatim in InteractionChoiceUI.tscn
# (SubtitleContent offset_top / offset_bottom). Change them together, or the
# authored scene will disagree with the first animated frame.
#
# Sizing rationale (design viewport 1920x1080; BottomBar = 16.5% of the
# viewport height = 178.2 px, so SubtitleContent is 146.2 px tall at rest):
#   - 22 px rest top pad keeps the gold speaker label comfortably clear of
#     the black bar's upper edge even at the highest float point (19 px of
#     Control clearance, with the vertically centred glyphs sitting a few
#     pixels lower again). The previous 10 px pad combined with a 7 px
#     upward float bottomed out at 3 px — the cramped look this fixes.
#   - 10 px rest bottom pad keeps the lowest subtitle line inside the bar at
#     the lowest float point (7 px of Control clearance; the game's real
#     lines, the longest wrapping to ~2 lines, end far above it).
#   - The float translates the whole block by at most 3 px per side, trading
#     top clearance for bottom clearance and back without ever leaving the
#     safe band above.
const CINEMATIC_FLOAT_DISPLACEMENT: float = 3.0
const CINEMATIC_FLOAT_HALF_CYCLE: float = 1.7
const CINEMATIC_CONTENT_TOP_MARGIN: float = 22.0
const CINEMATIC_CONTENT_BOTTOM_OFFSET: float = -10.0


# ============================================================================
# SPEAKER BOX
# ============================================================================

const SPEAKER_OPEN_DURATION: float = 0.25
const SPEAKER_CLOSE_DURATION: float = 0.14
const SPEAKER_BOX_MIN_WIDTH: float = 120.0
const SPEAKER_BOX_HEIGHT: float = 94.0
const SPEAKER_HORIZONTAL_PADDING: float = 50.0 # Left and right combined
const SPEAKER_FONT_SIZE: int = 40

# How far the speaker box slides in from the left (px). A slide reads as
# more intentional than a scale-from-zero pop.
const SPEAKER_SLIDE_DISTANCE: float = 30.0

# Extra slack added on top of the measured text width. Text measurement
# (Font.get_string_size) and actual Label layout can diverge slightly due to
# hinting/kerning/sub-pixel rounding, so this buffer guarantees the box is
# never razor-tight against the label — it can only ever be a little roomier
# than strictly necessary, never tighter.
const SPEAKER_WIDTH_SAFETY_BUFFER: float = 8.0

# How far the SpeakerBox sits from the DialogueBox's top-left corner.
# This MUST stay consistent with SpeakerBox's pivot_offset in the .tscn
# (bottom-left pivot at (0, SPEAKER_BOX_HEIGHT)) — position and pivot are
# both measured from DialogueBox's top-left, so if one changes without the
# other the box will visibly snap sideways as it scales in. The box floats
# above the DialogueBox with no overlap: its bottom edge sits 12 px above
# the panel's top edge (bottom at y = -12 relative to the panel top) and its
# left edge is flush with the panel's left edge (offset x = 0).
const SPEAKER_BOX_OFFSET: Vector2 = Vector2(0.0, -106.0)


# ============================================================================
# CHOICE BOX
# ============================================================================

# Normal width for short choices.
const CHOICE_BOX_MIN_WIDTH: float = 320.0

# Maximum width the choices box is allowed to occupy.
# It expands toward the LEFT because its right edge remains anchored.
const CHOICE_BOX_MAX_WIDTH: float = 720.0

# Minimum height for a normal single-line choice.
const CHOICE_ROW_MIN_HEIGHT: float = 58.0

# Approximate line height used when calculating wrapped choices.
const CHOICE_LINE_HEIGHT: float = 48.0

const CHOICE_HORIZONTAL_PADDING: float = 52.0
const CHOICE_RIGHT_PADDING: float = 18.0

const CHOICE_TOP_PADDING: float = 10.0
const CHOICE_BOTTOM_PADDING: float = 10.0

const CHOICE_OPEN_DURATION: float = 0.28
const CHOICE_CLOSE_DURATION: float = 0.16

# Staggered row entrance — each row fades/slides in one after another.
const CHOICE_ROW_STAGGER: float = 0.05
const CHOICE_ROW_ENTER_DURATION: float = 0.22
const CHOICE_ROW_ENTER_SLIDE: float = 24.0

# Text no longer carries the arrow glyph — the sliding highlight bar (see
# SELECTION HIGHLIGHT below) is what communicates the selected row now, so
# every row can share identical text layout instead of shifting a couple of
# pixels between "  " and "➤ " prefixes.
const CHOICE_UNSELECTED_ALPHA: float = 0.55
const CHOICE_SELECTED_ALPHA: float = 1.0
const CHOICE_ROW_FADE_DURATION: float = 0.14

# How far a row nudges to the right when it becomes selected. Small enough to
# read as "the text leaned toward you," not a layout shift.
const CHOICE_ROW_SELECT_OFFSET: float = 12.0
const CHOICE_ROW_SLIDE_DURATION: float = 0.18

# Highlight bar slide/resize.
const HIGHLIGHT_MOVE_DURATION: float = 0.18

# Selection indicator pulse — the ▸ arrow breathes to draw the eye.
const INDICATOR_PULSE_SCALE_MIN: float = 0.85
const INDICATOR_PULSE_SCALE_MAX: float = 1.1
const INDICATOR_PULSE_DURATION: float = 0.5

# Highlight breathing — the selected row's highlight subtly pulses so it
# feels alive rather than a static rectangle.
const HIGHLIGHT_PULSE_ALPHA_MIN: float = 0.7
const HIGHLIGHT_PULSE_ALPHA_MAX: float = 1.0
const HIGHLIGHT_PULSE_DURATION: float = 0.6

# Safety margin kept between the top of the choices box and the top of the
# dialogue box (or the viewport, whichever is closer) so a long choice list
# can never grow off-screen. This is what CHOICE_BOX above used to lack a
# floor for.
const CHOICES_TOP_SAFETY_MARGIN: float = 12.0


# ============================================================================
# CONTINUE ARROW
# ============================================================================

const ARROW_BOUNCE_DISTANCE: float = 8.0
const ARROW_BOUNCE_DURATION: float = 0.32
const ARROW_PULSE_ALPHA_MIN: float = 0.4
const ARROW_PULSE_ALPHA_MAX: float = 1.0
const ARROW_PULSE_DURATION: float = 0.4


# ============================================================================
# CHOICE VISUAL
# ============================================================================

const CHOICE_FONT_SIZE: int = 40

const CHOICE_FONT_COLOR := Color(
	0.28,
	0.16,
	0.09,
	1.0
)

const CHOICE_FONT: Font = preload(
	"res://Assets/fonts/Qager-zrlmw.ttf"
)


# ============================================================================
# NODES
# ============================================================================

@onready var drop_shadow: ColorRect = $DropShadow
@onready var dialogue_box: NinePatchRect = $DialogueBox
@onready var dialogue_text: Label = $DialogueBox/DialogueText
@onready var continue_arrow: Label = $DialogueBox/ContinueArrow

@onready var speaker_box: NinePatchRect = $DialogueBox/SpeakerBox
@onready var speaker_label: Label = $DialogueBox/SpeakerBox/SpeakerLabel

@onready var choices_box: NinePatchRect = $DialogueBox/ChoicesBox
@onready var choice_list: VBoxContainer = $DialogueBox/ChoicesBox/ChoiceList
@onready var selection_highlight: Panel = $DialogueBox/ChoicesBox/SelectionHighlight
@onready var left_accent: ColorRect = $DialogueBox/ChoicesBox/SelectionHighlight/LeftAccent
@onready var selection_indicator: Label = $DialogueBox/ChoicesBox/SelectionIndicator

@onready var typing_sound_player: AudioStreamPlayer = $DialogueBox/Writing
@onready var choice_hover_sound_player: AudioStreamPlayer = $DialogueBox/Choice_Hover

@onready var cinematic_overlay: Control = $CinematicOverlay
@onready var cinematic_top_bar: ColorRect = $CinematicOverlay/TopBar
@onready var cinematic_bottom_bar: ColorRect = $CinematicOverlay/BottomBar
@onready var cinematic_subtitle_content: Control = $CinematicOverlay/BottomBar/SubtitleContent
@onready var cinematic_speaker_label: Label = $CinematicOverlay/BottomBar/SubtitleContent/CinematicSpeakerLabel
@onready var cinematic_dialogue_text: Label = $CinematicOverlay/BottomBar/SubtitleContent/CinematicDialogueText
@onready var cinematic_continue_indicator: Label = $CinematicOverlay/BottomBar/CinematicContinueIndicator

@onready var perspective_overlay: ColorRect = $PerspectiveOverlay
@onready var perspective_composition: Control = $PerspectiveOverlay/Composition
@onready var perspective_background: TextureRect = $PerspectiveOverlay/Composition/Environment/BackgroundArtwork
@onready var perspective_environment: Control = $PerspectiveOverlay/Composition/Environment
@onready var perspective_choices: Control = $PerspectiveOverlay/Composition/Choices


# ============================================================================
# PLAYER
# ============================================================================

var _player: Node = null
var _player_lock_owner: StringName = &""


# ============================================================================
# DIALOGUE STATE
# ============================================================================

var _dialogue_lines: Array = []
var _current_line_index: int = 0
var _current_speaker: String = ""
var _presentation_mode: DialoguePresentationMode = DialoguePresentationMode.BOXED
var _active_dialogue_label: Label = null
var _active_continue_indicator: Label = null

var _is_open: bool = false
var _is_typing: bool = false
var _is_closing: bool = false
var _can_advance: bool = false
var _cinematic_transitioning_in: bool = false
var _cinematic_transitioning_out: bool = false


# ============================================================================
# CHOICE STATE
# ============================================================================

var _choices: Array[String] = []
var _choice_labels: Array[Label] = []
var _choice_row_tops: Array[float] = []
var _choice_row_heights: Array[float] = []

var _selected_choice_index: int = 0

var _choices_visible: bool = false
var _choices_input_enabled: bool = false

enum PerspectivePhase { INACTIVE, COVERED, OBJECT_READY, REVEALING, CHOICES_READY, DESELECTING }

const PERSPECTIVE_CHOICE_SHADER := preload("res://shaders/perspective_choice.gdshader")
const PERSPECTIVE_SHADOW_VERTICES := 8
const PERSPECTIVE_SHADOW_PADDING := 10.0
const PERSPECTIVE_SCALE_PIXELS := 4.0
const PERSPECTIVE_CHOICE_DURATION := 0.18
const PERSPECTIVE_CHOICE_STAGGER := 0.06
const PERSPECTIVE_GLYPH_INTERVAL := 0.045
const PERSPECTIVE_HOVER_DURATION := 0.12
const PERSPECTIVE_CHOICE_START := 0.04
const PERSPECTIVE_TEXT_DELAY := 0.10
const PERSPECTIVE_CHOICE_START_SCALE := 0.975

class PerspectiveChoice:
	var visual: Node2D
	var hit_region: PackedVector2Array
	var artwork_material: ShaderMaterial
	var initial_glyph_cut: Vector2
	var glyph_cuts: PackedVector2Array
	var hover_scale: Vector2
	var hover_tween: Tween
	var visible_glyphs := 0
	var deselect_hover_offset := Vector2.ZERO

var _perspective_phase := PerspectivePhase.INACTIVE
var _perspective_buttons: Array[PerspectiveChoice] = []
var _perspective_object: TextureRect
var _perspective_object_hit_region: PackedVector2Array
var _perspective_outline: Line2D
var _perspective_reveal: Tween
var _perspective_time := 0.0
var _perspective_reverse_start := 0.0
var _perspective_close_after_deselect := false
var _perspective_deselected := false

# True once the highlight has been snapped to its first position for the
# current choice set. Lets the very first appearance snap instantly instead
# of sliding in from wherever the previous conversation left it.
var _highlight_primed: bool = false


# ============================================================================
# TYPEWRITER STATE
# ============================================================================

var _typing_accumulator: float = 0.0
var _punctuation_timer: float = 0.0


# ============================================================================
# TWEENS
# ============================================================================

var _box_tween: Tween = null
var _arrow_tween: Tween = null
var _choices_tween: Tween = null
var _typing_sound_tween: Tween = null
var _speaker_tween: Tween = null
var _highlight_tween: Tween = null
var _row_tween: Tween = null
var _indicator_tween: Tween = null
var _cinematic_transition_tween: Tween = null
var _cinematic_float_tween: Tween = null

var _arrow_base_position: Vector2
var _dialogue_box_home_position: Vector2
var _drop_shadow_home_position: Vector2


# ============================================================================
# READY
# ============================================================================

func _ready() -> void:
	perspective_environment.interface_light_changed.connect(_on_perspective_interface_light)
	add_to_group(PAUSE_BLOCKING_GROUP)

	visible = false

	dialogue_text.text = ""
	dialogue_text.visible_characters = 0
	cinematic_dialogue_text.text = ""
	cinematic_dialogue_text.visible_characters = 0
	cinematic_speaker_label.text = ""
	cinematic_speaker_label.visible = false

	dialogue_box.visible = true
	cinematic_overlay.visible = false
	cinematic_subtitle_content.modulate.a = 0.0

	continue_arrow.visible = false
	cinematic_continue_indicator.visible = false
	_active_dialogue_label = dialogue_text
	_active_continue_indicator = continue_arrow

	speaker_box.visible = false
	speaker_box.scale = Vector2.ZERO
	speaker_label.text = ""

	choices_box.visible = false

	selection_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selection_highlight.modulate.a = 0.0

	selection_indicator.modulate.a = 0.0
	selection_indicator.visible = false

	if is_instance_valid(left_accent):
		left_accent.modulate.a = 0.0

	if is_instance_valid(drop_shadow):
		drop_shadow.visible = false
		drop_shadow.modulate.a = 0.0

	_arrow_base_position = continue_arrow.position
	_dialogue_box_home_position = dialogue_box.position
	_drop_shadow_home_position = drop_shadow.position if is_instance_valid(drop_shadow) else Vector2.ZERO

	dialogue_box.scale = Vector2(1.0, 0.0)

	typing_sound_player.bus = &"SFX"
	choice_hover_sound_player.bus = &"SFX"

	if (
		is_instance_valid(typing_sound_player)
		and typing_sound_player.stream != null
		and "loop" in typing_sound_player.stream
	):
		typing_sound_player.stream.loop = true

	_update_box_pivot()
	_update_choices_box_pivot()

	var viewport := get_viewport()

	if viewport != null:
		if not viewport.size_changed.is_connected(
			_on_viewport_size_changed
		):
			viewport.size_changed.connect(
				_on_viewport_size_changed
			)


# ============================================================================
# PROCESS
# ============================================================================

func _process(delta: float) -> void:
	if not _is_open or not _is_typing:
		return

	if _punctuation_timer > 0.0:
		_punctuation_timer -= delta
		return

	_typing_accumulator += delta

	var character_interval: float = 1.0 / characters_per_second

	while _typing_accumulator >= character_interval:
		_typing_accumulator -= character_interval

		if not is_instance_valid(_active_dialogue_label):
			return

		if (
			_active_dialogue_label.visible_characters
			>= _active_dialogue_label.get_total_character_count()
		):
			_finish_typing()
			return

		_active_dialogue_label.visible_characters += 1

		var current_char_index: int = (
			_active_dialogue_label.visible_characters - 1
		)

		if current_char_index >= _active_dialogue_label.text.length():
			_finish_typing()
			return

		var current_character: String = (
			_active_dialogue_label.text[current_char_index]
		)

		if current_character in [
			".",
			",",
			"!",
			"?",
			";",
			":"
		]:
			_punctuation_timer = punctuation_pause


# ============================================================================
# START DIALOGUE
# ============================================================================

func start_dialogue(
	lines: Array,
	player: Node = null,
	choice_options: Array[String] = [],
	presentation_mode: DialoguePresentationMode = DialoguePresentationMode.BOXED
) -> void:
	if _is_open or _is_closing:
		return

	if presentation_mode == DialoguePresentationMode.PERSPECTIVE_INTERACTION:
		push_error("InteractionChoiceUI: use start_perspective_interaction() for image choices.")
		return

	# Normalize dialogue input.
	_dialogue_lines.clear()

	for entry in lines:
		var line_data: Dictionary

		if entry is String:
			line_data = {
				"speaker": "",
				"text": entry
			}

		elif entry is Dictionary:
			line_data = entry.duplicate()

			if not line_data.has("text"):
				push_error(
					"InteractionChoiceUI: line dictionary missing 'text'."
				)
				continue

			if not line_data.has("speaker"):
				line_data["speaker"] = ""

		else:
			push_error(
				"InteractionChoiceUI: line must be String or Dictionary."
			)
			continue

		_dialogue_lines.append(line_data)

	_choices.clear()

	for choice in choice_options:
		_choices.append(choice)

	_presentation_mode = presentation_mode
	if (
		_presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX
		and not _choices.is_empty()
	):
		push_warning(
			"InteractionChoiceUI: cinematic letterbox mode does not support choices; "
			+ "falling back to boxed presentation to keep all choices accessible."
		)
		_presentation_mode = DialoguePresentationMode.BOXED

	if _presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX:
		_active_dialogue_label = cinematic_dialogue_text
		_active_continue_indicator = cinematic_continue_indicator
	else:
		_active_dialogue_label = dialogue_text
		_active_continue_indicator = continue_arrow

	_arrow_base_position = _active_continue_indicator.position

	_player = player

	_is_open = true
	_is_closing = false
	_is_typing = false
	_can_advance = false
	_cinematic_transitioning_in = false
	_cinematic_transitioning_out = false

	_choices_visible = false
	_choices_input_enabled = false
	_highlight_primed = false

	_current_line_index = 0
	_selected_choice_index = 0
	_current_speaker = ""

	_clear_choice_labels()

	dialogue_box.visible = (
		_presentation_mode == DialoguePresentationMode.BOXED
	)
	cinematic_overlay.visible = (
		_presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX
	)
	visible = true

	_active_dialogue_label.text = ""
	_active_dialogue_label.visible_characters = 0

	speaker_label.text = ""
	_hide_speaker_box_immediately()
	cinematic_speaker_label.text = ""
	cinematic_speaker_label.visible = false

	continue_arrow.visible = false
	cinematic_continue_indicator.visible = false
	cinematic_continue_indicator.modulate.a = 1.0

	_stop_arrow_animation()
	_kill_tweens()

	if _presentation_mode == DialoguePresentationMode.BOXED:
		# Preserve the existing boxed UI's entrance setup.
		dialogue_box.scale = Vector2(1.0, 0.0)
		dialogue_box.position = (
			_dialogue_box_home_position
			+ Vector2(0.0, BOX_SLIDE_UP_DISTANCE)
		)

		if is_instance_valid(drop_shadow):
			drop_shadow.visible = true
			drop_shadow.modulate.a = 0.0
			drop_shadow.position = (
				_drop_shadow_home_position
				+ Vector2(0.0, BOX_SLIDE_UP_DISTANCE)
			)
	else:
		if is_instance_valid(drop_shadow):
			drop_shadow.visible = false
			drop_shadow.modulate.a = 0.0
		_prepare_cinematic_entrance()

	_update_box_pivot()
	_update_choices_box_pivot()

	_lock_player()

	if _presentation_mode == DialoguePresentationMode.BOXED:
		_start_boxed_entrance()
	else:
		_start_cinematic_entrance()


## The caller owns the gameplay lock and fade. Option geometry uses atlas pixels
## and option_origin places that atlas in the shared background pixel space.
## Each glyph cut gives the top and bottom x of the next text reveal edge.
## The column immediately left of each text bound must contain clean button fill.
func start_perspective_interaction(
	background: Texture2D,
	option_artwork: Texture2D,
	option_origin: Vector2,
	choices: Array[String],
	hit_regions: Array[PackedVector2Array],
	text_bounds: Array[Rect2],
	glyph_cuts: Array[PackedVector2Array],
	shadow_offset: Vector2 = Vector2(-5.5, 1.25),
	shadow_opacity: float = 0.16
) -> bool:
	if _is_open or _is_closing or background == null or option_artwork == null:
		return false
	if (
		choices.is_empty() or choices.size() != hit_regions.size()
		or choices.size() != text_bounds.size() or choices.size() != glyph_cuts.size()
	):
		return false
	for index in choices.size():
		var region := hit_regions[index]
		if (
			region.size() < 3 or region.size() > PERSPECTIVE_SHADOW_VERTICES
			or Geometry2D.triangulate_polygon(region).is_empty()
			or not text_bounds[index].has_area() or glyph_cuts[index].is_empty()
		):
			return false

	_presentation_mode = DialoguePresentationMode.PERSPECTIVE_INTERACTION
	_perspective_phase = PerspectivePhase.COVERED
	_is_open = true
	_choices = choices.duplicate()
	_selected_choice_index = -1
	_choices_input_enabled = false
	set_process(false)
	set_process_input(false)

	perspective_background.texture = background
	perspective_background.size = background.get_size()
	perspective_composition.size = background.get_size()
	perspective_choices.hide()

	for index in choices.size():
		_add_perspective_button(
			option_artwork, option_origin, hit_regions[index], text_bounds[index],
			glyph_cuts[index], shadow_offset, shadow_opacity
		)

	dialogue_box.hide()
	drop_shadow.hide()
	cinematic_overlay.hide()
	perspective_overlay.show()
	show()
	_layout_perspective_composition()
	return true


func _on_perspective_interface_light(tint: Color) -> void:
	perspective_choices.modulate = tint
	if is_instance_valid(_perspective_outline):
		_perspective_outline.self_modulate = tint


func _add_perspective_button(
	texture: Texture2D, origin: Vector2, region: PackedVector2Array,
	text_bounds: Rect2, glyph_cuts: PackedVector2Array, shadow_offset: Vector2,
	shadow_opacity: float
) -> void:
	var bounds := Rect2(region[0], Vector2.ZERO)
	for point in region:
		bounds = bounds.expand(point)
	var center := bounds.get_center()
	var button := PerspectiveChoice.new()
	button.visual = Node2D.new()
	button.visual.name = "Choice%d" % (_perspective_buttons.size() + 1)
	button.visual.position = origin + center
	button.visual.scale = Vector2.ONE * PERSPECTIVE_CHOICE_START_SCALE
	button.visual.modulate.a = 0.0
	button.hit_region = region.duplicate()
	for index in button.hit_region.size():
		button.hit_region[index] -= center
	button.hover_scale = Vector2.ONE * (1.0 + PERSPECTIVE_SCALE_PIXELS / bounds.size.x)
	perspective_choices.add_child(button.visual)
	_perspective_buttons.append(button)

	# The vector contour clips out padding and the source texture's baked shadow.
	var shadow_rect := bounds.grow(PERSPECTIVE_SHADOW_PADDING)
	shadow_rect.position += shadow_offset
	var shadow := ColorRect.new()
	shadow.name = "SoftShadow"
	shadow.position = shadow_rect.position - center
	shadow.size = shadow_rect.size
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = PERSPECTIVE_CHOICE_SHADER
	shadow_material.set_shader_parameter("draw_shadow", true)
	var shadow_outline := region.duplicate()
	shadow_outline.resize(PERSPECTIVE_SHADOW_VERTICES)
	shadow_material.set_shader_parameter("outline", shadow_outline)
	shadow_material.set_shader_parameter("point_count", region.size())
	shadow_material.set_shader_parameter("draw_origin", shadow_rect.position)
	shadow_material.set_shader_parameter("draw_size", shadow_rect.size)
	shadow_material.set_shader_parameter("shadow_offset", shadow_offset)
	shadow_material.set_shader_parameter("opacity", shadow_opacity)
	shadow.material = shadow_material
	button.visual.add_child(shadow)

	# Draw beyond the contour so the shader can antialias the edge on both sides.
	var artwork_rect := bounds.grow(2.0)
	var artwork := TextureRect.new()
	artwork.name = "Artwork"
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	artwork.position = artwork_rect.position - center
	artwork.size = artwork_rect.size
	artwork.texture = texture
	button.artwork_material = ShaderMaterial.new()
	button.artwork_material.shader = PERSPECTIVE_CHOICE_SHADER
	button.artwork_material.set_shader_parameter("outline", shadow_outline)
	button.artwork_material.set_shader_parameter("point_count", region.size())
	button.artwork_material.set_shader_parameter("draw_origin", artwork_rect.position)
	button.artwork_material.set_shader_parameter("draw_size", artwork_rect.size)
	button.artwork_material.set_shader_parameter("text_bounds", Vector4(
		text_bounds.position.x, text_bounds.position.y, text_bounds.end.x, text_bounds.end.y
	))
	button.initial_glyph_cut = Vector2.ONE * text_bounds.position.x
	button.artwork_material.set_shader_parameter("glyph_cut", button.initial_glyph_cut)
	artwork.material = button.artwork_material
	button.visual.add_child(artwork)
	button.glyph_cuts = glyph_cuts.duplicate()


## Environment artwork can have its own material, separate from the choices.
func add_perspective_artwork(texture: Texture2D, reference_rect: Rect2) -> TextureRect:
	var artwork := TextureRect.new()
	artwork.texture = texture
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork.position = reference_rect.position
	artwork.size = reference_rect.size
	perspective_environment.add_child(artwork)
	return artwork


## Object contours use artwork-local reference pixels. Omit the hit contour
## for artwork that fills its rectangle, such as the Home door.
func set_perspective_selectable_object(
	artwork: TextureRect, outline: PackedVector2Array,
	hit_region: PackedVector2Array = PackedVector2Array()
) -> void:
	_perspective_object = artwork
	_perspective_object_hit_region = hit_region.duplicate()
	artwork.pivot_offset = Vector2(artwork.size.x * 0.5, artwork.size.y)

	var stroke := Line2D.new()
	stroke.name = "SelectionOutline"
	stroke.points = outline
	stroke.closed = true
	stroke.joint_mode = Line2D.LINE_JOINT_ROUND
	stroke.antialiased = true
	stroke.width = 2.8
	stroke.default_color = Color(0.78, 0.74, 0.66, 0.70)
	stroke.self_modulate = perspective_choices.modulate
	stroke.width_curve = Curve.new()
	for sample: Vector2 in [
		Vector2(0.0, 0.86), Vector2(0.12, 0.72), Vector2(0.24, 0.96),
		Vector2(0.43, 0.76), Vector2(0.61, 0.95), Vector2(0.84, 0.77),
		Vector2(1.0, 0.86),
	]:
		stroke.width_curve.add_point(sample)
	stroke.modulate.a = 0.0
	# Keep interface ink above every physical object, including later additions.
	perspective_composition.add_child(stroke)
	perspective_composition.move_child(stroke, perspective_choices.get_index())
	var follower := RemoteTransform2D.new()
	artwork.add_child(follower)
	follower.remote_path = follower.get_path_to(stroke)
	_perspective_outline = stroke


func enable_perspective_object_input() -> void:
	if _perspective_phase == PerspectivePhase.COVERED and is_instance_valid(_perspective_object):
		_perspective_phase = PerspectivePhase.OBJECT_READY


func disable_perspective_input() -> void:
	_perspective_phase = PerspectivePhase.INACTIVE
	_choices_input_enabled = false
	_selected_choice_index = -1
	if _perspective_reveal != null:
		_perspective_reveal.kill()
		_perspective_reveal = null
	for button in _perspective_buttons:
		if button.hover_tween != null:
			button.hover_tween.kill()
			button.hover_tween = null


func back_from_perspective() -> void:
	if _perspective_phase == PerspectivePhase.OBJECT_READY:
		perspective_close_requested.emit()
	elif _perspective_phase == PerspectivePhase.DESELECTING:
		_perspective_close_after_deselect = true
	elif _perspective_phase in [PerspectivePhase.REVEALING, PerspectivePhase.CHOICES_READY]:
		var had_hover := _perspective_phase == PerspectivePhase.CHOICES_READY
		disable_perspective_input()
		_perspective_phase = PerspectivePhase.DESELECTING
		_perspective_reverse_start = _perspective_time
		_perspective_close_after_deselect = false
		for button in _perspective_buttons:
			button.deselect_hover_offset = button.visual.scale - Vector2.ONE if had_hover else Vector2.ZERO
		_animate_perspective_selection(0.0, _on_perspective_deselection_finished)


func _perspective_object_contains(overlay_position: Vector2) -> bool:
	var point: Vector2 = _perspective_object.get_global_transform().affine_inverse() * (
		perspective_overlay.get_global_transform() * overlay_position
	)
	if not _perspective_object_hit_region.is_empty():
		return Geometry2D.is_point_in_polygon(point, _perspective_object_hit_region)
	return Rect2(Vector2.ZERO, _perspective_object.size).has_point(point)


func _reveal_perspective_choices() -> void:
	_perspective_phase = PerspectivePhase.REVEALING
	perspective_choices.show()
	var duration := 0.20
	for index in _perspective_buttons.size():
		var button := _perspective_buttons[index]
		var delay := PERSPECTIVE_CHOICE_START + index * PERSPECTIVE_CHOICE_STAGGER
		var text_duration := PERSPECTIVE_TEXT_DELAY + button.glyph_cuts.size() * PERSPECTIVE_GLYPH_INTERVAL
		duration = maxf(duration, delay + maxf(PERSPECTIVE_CHOICE_DURATION, text_duration))
	_animate_perspective_selection(duration, _on_perspective_reveal_finished)


func _animate_perspective_selection(target: float, on_finished: Callable) -> void:
	_perspective_reveal = create_tween()
	_perspective_reveal.tween_method(
		_apply_perspective_selection_at, _perspective_time, target, absf(target - _perspective_time)
	)
	_perspective_reveal.finished.connect(on_finished)


## A shared playhead retraces the same visual states when deselecting mid-reveal.
func _apply_perspective_selection_at(time: float) -> void:
	_perspective_time = time
	var object_progress := sin(clampf(time / 0.15, 0.0, 1.0) * PI * 0.5)
	_perspective_object.scale = Vector2.ONE * (1.0 + object_progress * PERSPECTIVE_SCALE_PIXELS / _perspective_object.size.x)
	_perspective_outline.modulate.a = sin(clampf(time / 0.20, 0.0, 1.0) * PI * 0.5)
	for index in _perspective_buttons.size():
		var button := _perspective_buttons[index]
		var button_time := time - PERSPECTIVE_CHOICE_START - index * PERSPECTIVE_CHOICE_STAGGER
		var progress := sin(clampf(button_time / PERSPECTIVE_CHOICE_DURATION, 0.0, 1.0) * PI * 0.5)
		button.visual.modulate.a = progress
		button.visual.scale = Vector2.ONE * lerpf(PERSPECTIVE_CHOICE_START_SCALE, 1.0, progress)
		if _perspective_phase == PerspectivePhase.DESELECTING:
			var hover_progress := smoothstep(0.0, PERSPECTIVE_HOVER_DURATION, _perspective_reverse_start - time)
			button.visual.scale += button.deselect_hover_offset * (1.0 - hover_progress)
		var glyph_count := clampi(
			floori((button_time - PERSPECTIVE_TEXT_DELAY) / PERSPECTIVE_GLYPH_INTERVAL + 0.00001),
			0, button.glyph_cuts.size()
		)
		if glyph_count != button.visible_glyphs:
			button.visible_glyphs = glyph_count
			var cut := button.glyph_cuts[glyph_count - 1] if glyph_count > 0 else button.initial_glyph_cut
			button.artwork_material.set_shader_parameter("glyph_cut", cut)


func _on_perspective_deselection_finished() -> void:
	_perspective_reveal = null
	perspective_choices.hide()
	_perspective_deselected = true
	_perspective_phase = PerspectivePhase.OBJECT_READY
	if _perspective_close_after_deselect:
		perspective_close_requested.emit()


func _on_perspective_reveal_finished() -> void:
	_perspective_reveal = null
	_perspective_phase = PerspectivePhase.CHOICES_READY
	_choices_input_enabled = true
	_set_perspective_hover(_get_perspective_choice_at(perspective_overlay.get_local_mouse_position()))


func _layout_perspective_composition() -> void:
	if _presentation_mode != DialoguePresentationMode.PERSPECTIVE_INTERACTION:
		return
	var reference_size := perspective_composition.size
	var overlay_size := perspective_overlay.size
	var fit := minf(overlay_size.x / reference_size.x, overlay_size.y / reference_size.y)
	if fit <= 0.0:
		return

	perspective_composition.scale = Vector2.ONE * fit
	perspective_composition.position = (overlay_size - reference_size * fit) * 0.5
	if _choices_input_enabled:
		_set_perspective_hover(_get_perspective_choice_at(perspective_overlay.get_local_mouse_position()))


func _on_perspective_gui_input(event: InputEvent) -> void:
	var mouse_event := event as InputEventMouse
	if mouse_event == null:
		return
	# The full-viewport surface consumes clicks during fades and over padding.
	perspective_overlay.accept_event()
	var click := mouse_event as InputEventMouseButton
	var left_press := click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if _perspective_phase == PerspectivePhase.OBJECT_READY and left_press:
		if _perspective_object_contains(mouse_event.position):
			_reveal_perspective_choices()
		elif _perspective_deselected:
			back_from_perspective()
	elif _perspective_phase in [PerspectivePhase.REVEALING, PerspectivePhase.DESELECTING] and left_press:
		if not _perspective_object_contains(mouse_event.position) and _get_perspective_choice_at(mouse_event.position) < 0:
			back_from_perspective()
	elif _perspective_phase == PerspectivePhase.CHOICES_READY:
		var index := _get_perspective_choice_at(mouse_event.position)
		if mouse_event is InputEventMouseMotion:
			_set_perspective_hover(index)
		elif left_press:
			if index >= 0:
				_selected_choice_index = index
				_confirm_selected_choice()
			elif not _perspective_object_contains(mouse_event.position):
				back_from_perspective()


func _get_perspective_choice_at(overlay_position: Vector2) -> int:
	if not Rect2(Vector2.ZERO, perspective_overlay.size).has_point(overlay_position):
		return -1
	var point := perspective_composition.get_transform().affine_inverse() * overlay_position
	for index in _perspective_buttons.size():
		var button := _perspective_buttons[index]
		var local := button.visual.get_transform().affine_inverse() * point
		if Geometry2D.is_point_in_polygon(local, button.hit_region):
			return index
	return -1


func _set_perspective_hover(index: int) -> void:
	if index == _selected_choice_index:
		return
	if _selected_choice_index >= 0:
		_tween_perspective_hover(_perspective_buttons[_selected_choice_index], Vector2.ONE)
	_selected_choice_index = index
	if index >= 0:
		var button := _perspective_buttons[index]
		_tween_perspective_hover(button, button.hover_scale)


func _tween_perspective_hover(button: PerspectiveChoice, target: Vector2) -> void:
	if button.hover_tween != null:
		button.hover_tween.kill()
	button.hover_tween = create_tween()
	button.hover_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	button.hover_tween.tween_property(button.visual, "scale", target, PERSPECTIVE_HOVER_DURATION)


func _on_perspective_mouse_exited() -> void:
	if _choices_input_enabled:
		_set_perspective_hover(-1)


func _start_boxed_entrance() -> void:
	_box_tween = create_tween()
	_box_tween.set_parallel(true)

	_box_tween.set_ease(Tween.EASE_OUT)
	_box_tween.set_trans(Tween.TRANS_BACK)

	_box_tween.tween_property(
		dialogue_box,
		"scale",
		Vector2(1.0, BOX_OPEN_OVERSHOOT),
		BOX_OPEN_DURATION
	)

	_box_tween.tween_property(
		dialogue_box,
		"position",
		_dialogue_box_home_position,
		BOX_OPEN_DURATION
	).set_trans(Tween.TRANS_QUINT)

	# Drop shadow slides up and fades in with the box.
	if is_instance_valid(drop_shadow):
		_box_tween.tween_property(
			drop_shadow,
			"position",
			_drop_shadow_home_position + SHADOW_OFFSET,
			BOX_OPEN_DURATION
		).set_trans(Tween.TRANS_QUINT)
		_box_tween.tween_property(
			drop_shadow,
			"modulate:a",
			1.0,
			SHADOW_FADE_IN_DURATION
		).set_trans(Tween.TRANS_SINE)

	_box_tween.set_parallel(false)

	# Preserve the existing overshoot-and-settle entrance for BOXED mode.
	_box_tween.tween_property(
		dialogue_box,
		"scale",
		Vector2.ONE,
		BOX_SETTLE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_box_tween.tween_callback(_start_current_line)
	_box_tween.tween_callback(_enable_advance)


func _start_cinematic_entrance() -> void:
	_cinematic_transitioning_in = true
	_cinematic_transitioning_out = false
	_cinematic_transition_tween = create_tween()
	_cinematic_transition_tween.set_parallel(true)
	_cinematic_transition_tween.set_trans(Tween.TRANS_CUBIC)
	_cinematic_transition_tween.set_ease(Tween.EASE_OUT)

	_cinematic_transition_tween.tween_property(
		cinematic_top_bar,
		"offset_top",
		0.0,
		CINEMATIC_OPEN_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_top_bar,
		"offset_bottom",
		0.0,
		CINEMATIC_OPEN_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_bottom_bar,
		"offset_top",
		0.0,
		CINEMATIC_OPEN_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_bottom_bar,
		"offset_bottom",
		0.0,
		CINEMATIC_OPEN_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_subtitle_content,
		"modulate:a",
		1.0,
		CINEMATIC_CONTENT_FADE_DURATION
	).set_trans(Tween.TRANS_SINE).set_delay(0.12)

	_cinematic_transition_tween.set_parallel(false)
	_cinematic_transition_tween.tween_callback(
		_on_cinematic_entrance_finished
	)


func _on_cinematic_entrance_finished() -> void:
	_cinematic_transitioning_in = false
	if not _is_open or _is_closing:
		return

	_start_current_line()
	_enable_advance()


func _prepare_cinematic_entrance() -> void:
	var top_bar_displacement: float = -cinematic_top_bar.size.y
	cinematic_top_bar.offset_top = top_bar_displacement
	cinematic_top_bar.offset_bottom = top_bar_displacement

	var bottom_bar_displacement: float = cinematic_bottom_bar.size.y
	cinematic_bottom_bar.offset_top = bottom_bar_displacement
	cinematic_bottom_bar.offset_bottom = bottom_bar_displacement

	cinematic_subtitle_content.offset_top = CINEMATIC_CONTENT_TOP_MARGIN
	cinematic_subtitle_content.offset_bottom = CINEMATIC_CONTENT_BOTTOM_OFFSET
	cinematic_subtitle_content.modulate.a = 0.0


func _enable_advance() -> void:
	if _is_open and not _is_closing:
		_can_advance = true


# ============================================================================
# PLAYER LOCK
# ============================================================================

func _lock_player() -> void:
	if not is_instance_valid(_player):
		return

	if not _player.has_method("acquire_input_lock"):
		return

	_player_lock_owner = _player.acquire_input_lock(
		&"interaction_choice_ui"
	)


func _unlock_player() -> void:
	if not is_instance_valid(_player):
		_player_lock_owner = &""
		_player = null
		return

	if (
		not String(_player_lock_owner).is_empty()
		and _player.has_method("release_input_lock")
	):
		_player.release_input_lock(
			_player_lock_owner
		)

	_player_lock_owner = &""
	_player = null


# ============================================================================
# BOX
# ============================================================================

func _update_box_pivot() -> void:
	if is_instance_valid(dialogue_box):
		dialogue_box.pivot_offset = (
			dialogue_box.size * 0.5
		)


func _update_choices_box_pivot() -> void:
	if not is_instance_valid(choices_box):
		return

	choices_box.pivot_offset = Vector2(
		choices_box.size.x,
		choices_box.size.y
	)


func _kill_cinematic_transition_tween() -> void:
	if (
		_cinematic_transition_tween != null
		and _cinematic_transition_tween.is_valid()
	):
		_cinematic_transition_tween.kill()

	_cinematic_transition_tween = null


func _on_viewport_size_changed() -> void:
	if _presentation_mode == DialoguePresentationMode.PERSPECTIVE_INTERACTION:
		return # The perspective overlay's resized signal handles its own layout.

	_update_box_pivot()
	_update_choices_box_pivot()

	# The dialogue box's anchored rect moves with the viewport, so the
	# "home" position used by the open animation and by anything that reset
	# position (e.g. a resize mid-open) needs to track it too.
	if is_instance_valid(dialogue_box):
		_dialogue_box_home_position = dialogue_box.position

	if is_instance_valid(drop_shadow):
		_drop_shadow_home_position = drop_shadow.position

	if _presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX:
		if _cinematic_transitioning_out:
			_kill_cinematic_transition_tween()
			_start_cinematic_close()
		elif _cinematic_transitioning_in:
			_kill_cinematic_transition_tween()
			_prepare_cinematic_entrance()
			_start_cinematic_entrance()

	# A live choice box's max width is derived from dialogue_box.size, which
	# just changed — recompute so it doesn't stay clamped to a stale width.
	if _choices_visible:
		_update_choices_box_size()


# ============================================================================
# TYPEWRITER
# ============================================================================

func _start_current_line() -> void:
	if not _is_open or _is_closing:
		return

	if _dialogue_lines.is_empty():
		close_dialogue()
		return

	if _current_line_index >= _dialogue_lines.size():
		close_dialogue()
		return

	var line_data: Dictionary = _dialogue_lines[_current_line_index]

	var speaker: String = str(
		line_data.get("speaker", "")
	)

	var text: String = str(
		line_data.get("text", "")
	)

	if speaker != _current_speaker:
		_current_speaker = speaker
		if _presentation_mode == DialoguePresentationMode.BOXED:
			if not speaker.is_empty():
				speaker_label.text = speaker
				_update_speaker_box_size(speaker)
				_show_speaker_box()
			else:
				_hide_speaker_box()
		else:
			speaker_box.visible = false
			if speaker.is_empty():
				cinematic_speaker_label.text = ""
				cinematic_speaker_label.visible = false
			else:
				cinematic_speaker_label.text = speaker
				cinematic_speaker_label.visible = true

	_active_dialogue_label.text = text
	_active_dialogue_label.visible_characters = 0

	_typing_accumulator = 0.0
	_punctuation_timer = 0.0

	continue_arrow.visible = false
	cinematic_continue_indicator.visible = false

	_stop_arrow_animation()
	_hide_choices_immediately()

	if _presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX:
		_start_cinematic_float()

	# Always re-start (or stop) NPC voice audio for every line, not just
	# when the speaker changes. Otherwise consecutive lines from the same
	# character play silently after the first one finishes typing.
	if not speaker.is_empty():
		if is_instance_valid(AudioManager):
			AudioManager.play_npc_dialogue(speaker)
	else:
		if is_instance_valid(AudioManager):
			AudioManager.stop_npc_dialogue()

	_is_typing = true

	_play_typing_sound()


## Starts the gentle subtitle drift for this cinematic session. Called for the
## first line and again for every following line, but while the loop is alive
## this is a no-op: the motion simply continues across lines and speaker
## changes instead of restarting mid-cycle (no jump, no direction snap, no
## accumulated displacement). Both offsets are driven by the same delta, so
## the whole subtitle block translates; the tween targets are absolute
## constants, so no number of restarts can ever accumulate an offset.
func _start_cinematic_float() -> void:
	if (
		_cinematic_float_tween != null
		and _cinematic_float_tween.is_valid()
		and _cinematic_float_tween.is_running()
	):
		return

	_stop_cinematic_float(false)

	if not is_instance_valid(cinematic_subtitle_content):
		return

	# Continue from wherever the content currently sits and head for the
	# NEAREST extreme first, so even a forced restart (which can only happen
	# after an explicit stop) is a smooth continuation rather than a jump.
	# At the resting position (the normal start) both extremes are equally
	# near and the motion rises first, preserving the original feel.
	var current_delta: float = (
		cinematic_subtitle_content.offset_top
		- CINEMATIC_CONTENT_TOP_MARGIN
	)
	var first_delta: float = (
		-CINEMATIC_FLOAT_DISPLACEMENT if current_delta <= 0.0
		else CINEMATIC_FLOAT_DISPLACEMENT
	)
	var second_delta: float = -first_delta

	_cinematic_float_tween = create_tween()
	_cinematic_float_tween.set_loops()
	_cinematic_float_tween.tween_property(
		cinematic_subtitle_content,
		"offset_top",
		CINEMATIC_CONTENT_TOP_MARGIN + first_delta,
		CINEMATIC_FLOAT_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cinematic_float_tween.parallel().tween_property(
		cinematic_subtitle_content,
		"offset_bottom",
		CINEMATIC_CONTENT_BOTTOM_OFFSET + first_delta,
		CINEMATIC_FLOAT_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cinematic_float_tween.tween_property(
		cinematic_subtitle_content,
		"offset_top",
		CINEMATIC_CONTENT_TOP_MARGIN + second_delta,
		CINEMATIC_FLOAT_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cinematic_float_tween.parallel().tween_property(
		cinematic_subtitle_content,
		"offset_bottom",
		CINEMATIC_CONTENT_BOTTOM_OFFSET + second_delta,
		CINEMATIC_FLOAT_HALF_CYCLE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_cinematic_float(reset_position: bool) -> void:
	if (
		_cinematic_float_tween != null
		and _cinematic_float_tween.is_valid()
	):
		_cinematic_float_tween.kill()

	_cinematic_float_tween = null

	if reset_position and is_instance_valid(cinematic_subtitle_content):
		cinematic_subtitle_content.offset_top = CINEMATIC_CONTENT_TOP_MARGIN
		cinematic_subtitle_content.offset_bottom = CINEMATIC_CONTENT_BOTTOM_OFFSET


func _finish_typing() -> void:
	if not _is_typing:
		return

	_is_typing = false

	_stop_typing_sound_smoothly()
	if is_instance_valid(AudioManager):
		AudioManager.stop_npc_dialogue()

	_active_dialogue_label.visible_characters = -1

	if (
		_current_line_index
		== _dialogue_lines.size() - 1
		and not _choices.is_empty()
	):
		_open_choices()
	else:
		_start_arrow_animation()


func _skip_typewriter() -> void:
	if not _is_typing:
		return

	_is_typing = false

	_stop_typing_sound_smoothly()
	if is_instance_valid(AudioManager):
		AudioManager.stop_npc_dialogue()

	_typing_accumulator = 0.0
	_punctuation_timer = 0.0

	_active_dialogue_label.visible_characters = -1

	if (
		_current_line_index
		== _dialogue_lines.size() - 1
		and not _choices.is_empty()
	):
		_open_choices()
	else:
		_start_arrow_animation()


# ============================================================================
# TYPEWRITER AUDIO
# ============================================================================

func _play_typing_sound() -> void:
	if not is_instance_valid(typing_sound_player):
		return

	if typing_sound_player.stream == null:
		return

	_kill_typing_sound_tween()

	typing_sound_player.volume_db = TYPING_SOUND_NORMAL_VOLUME_DB

	typing_sound_player.play()


func _stop_typing_sound_smoothly() -> void:
	if not is_instance_valid(typing_sound_player):
		return

	if not typing_sound_player.playing:
		return

	_kill_typing_sound_tween()

	_typing_sound_tween = create_tween()

	_typing_sound_tween.tween_property(
		typing_sound_player,
		"volume_db",
		TYPING_SOUND_FADE_OUT_VOLUME_DB,
		TYPING_SOUND_FADE_OUT_DURATION
	)

	_typing_sound_tween.tween_callback(
		_on_typing_sound_faded_out
	)


func _on_typing_sound_faded_out() -> void:
	if not is_instance_valid(typing_sound_player):
		return

	typing_sound_player.stop()
	typing_sound_player.volume_db = TYPING_SOUND_NORMAL_VOLUME_DB


func _kill_typing_sound_tween() -> void:
	if (
		_typing_sound_tween != null
		and _typing_sound_tween.is_valid()
	):
		_typing_sound_tween.kill()

	_typing_sound_tween = null


# ============================================================================
# INPUT
# ============================================================================

func _input(event: InputEvent) -> void:
	if not _is_open:
		return

	if _is_closing:
		return

	if _choices_visible:
		if not _choices_input_enabled:
			return

		_handle_choice_input(event)
		return

	if not _can_advance:
		return

	var advance_pressed: bool = false

	if event is InputEventKey:
		var key_event := event as InputEventKey

		if key_event.pressed and not key_event.is_echo():
			if (
				key_event.is_action("ui_accept")
				or key_event.is_action("Interact")
			):
				advance_pressed = true

	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton

		if (
			mouse_event.pressed
			and mouse_event.button_index
			== MOUSE_BUTTON_LEFT
		):
			advance_pressed = true

	if not advance_pressed:
		return

	get_viewport().set_input_as_handled()

	_advance_dialogue()


# ============================================================================
# CHOICE INPUT
# ============================================================================

func _handle_choice_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey

		if not key_event.pressed or key_event.is_echo():
			return

		if key_event.is_action("ui_up"):
			get_viewport().set_input_as_handled()
			_move_choice_selection(-1)
			return

		if key_event.is_action("ui_down"):
			get_viewport().set_input_as_handled()
			_move_choice_selection(1)
			return

		if (
			key_event.is_action("ui_accept")
			or key_event.keycode == KEY_ENTER
			or key_event.keycode == KEY_KP_ENTER
		):
			get_viewport().set_input_as_handled()
			_confirm_selected_choice()
			return

		return

	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton

		if (
			not mouse_event.pressed
			or mouse_event.button_index
			!= MOUSE_BUTTON_LEFT
		):
			return

		for index in range(_choice_labels.size()):
			var label := _choice_labels[index]

			if not is_instance_valid(label):
				continue

			if label.get_global_rect().has_point(
				mouse_event.position
			):
				get_viewport().set_input_as_handled()

				_select_choice(index)
				return


# ============================================================================
# ADVANCE NORMAL DIALOGUE
# ============================================================================

func _advance_dialogue() -> void:
	if _is_typing:
		_skip_typewriter()
		return

	_current_line_index += 1

	if _current_line_index >= _dialogue_lines.size():
		close_dialogue()
		return

	_start_current_line()


# ============================================================================
# SPEAKER BOX MANAGEMENT
# ============================================================================

func _update_speaker_box_size(text: String) -> void:
	if not is_instance_valid(speaker_box):
		return

	if not is_instance_valid(speaker_label):
		return

	# IMPORTANT: measure using the SpeakerLabel's own font resource and font
	# size, not CHOICE_FONT/CHOICE_FONT_SIZE. Those belong to a different
	# label entirely (the choice list) and can drift out of sync with
	# whatever font/size SpeakerLabel is actually using, which is what let
	# long names spill outside the box in the first place — the box was
	# being sized for a different font than the one actually rendering.
	var speaker_font: Font = speaker_label.get_theme_font("font")
	var speaker_font_size: int = speaker_label.get_theme_font_size("font_size")

	if speaker_font == null:
		speaker_font = CHOICE_FONT

	if speaker_font_size <= 0:
		speaker_font_size = SPEAKER_FONT_SIZE

	var text_width := speaker_font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		-1.0,
		speaker_font_size
	).x

	var required_width: float = max(
		SPEAKER_BOX_MIN_WIDTH,
		text_width
		+ SPEAKER_HORIZONTAL_PADDING
		+ SPEAKER_WIDTH_SAFETY_BUFFER
	)
	required_width = ceilf(required_width)

	# Position and pivot are both anchored to the SAME corner (top-left of
	# DialogueBox) and the SAME height constant, so the box scales in place
	# instead of drifting sideways as its width changes per speaker name.
	# SpeakerBox is pinned top-left in the scene (anchors_preset = 0), so its
	# position and pivot are both measured from DialogueBox's top-left corner
	# and scale in from the bottom-left pivot without drifting sideways.
	speaker_box.size = Vector2(required_width, SPEAKER_BOX_HEIGHT)
	speaker_box.position = SPEAKER_BOX_OFFSET
	speaker_box.pivot_offset = Vector2(0.0, SPEAKER_BOX_HEIGHT)


func _show_speaker_box() -> void:
	if not is_instance_valid(speaker_box):
		return

	if speaker_box.visible and speaker_box.scale == Vector2.ONE:
		return

	speaker_box.visible = true

	if _speaker_tween and _speaker_tween.is_valid():
		_speaker_tween.kill()

	speaker_box.scale = Vector2.ONE
	speaker_box.modulate.a = 1.0


func _hide_speaker_box() -> void:
	if not is_instance_valid(speaker_box) or not speaker_box.visible:
		return

	if _speaker_tween and _speaker_tween.is_valid():
		_speaker_tween.kill()

	speaker_box.visible = false
	speaker_box.scale = Vector2.ONE
	speaker_box.modulate.a = 1.0


func _hide_speaker_box_immediately() -> void:
	if not is_instance_valid(speaker_box):
		return
	speaker_box.visible = false
	speaker_box.scale = Vector2.ZERO
	speaker_box.modulate.a = 0.0
	if _speaker_tween and _speaker_tween.is_valid():
		_speaker_tween.kill()
	_speaker_tween = null


# ============================================================================
# CHOICE CREATION
# ============================================================================

func _create_choice_labels() -> void:
	_clear_choice_labels()

	for index in range(_choices.size()):
		var option_label := Label.new()

		# Allow the label to become multiple lines.
		option_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		# Prevent any overrun behavior from replacing/writing outside
		# the available label width.
		option_label.clip_text = false

		option_label.custom_minimum_size = Vector2(
			0.0,
			CHOICE_ROW_MIN_HEIGHT
		)

		option_label.size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)

		option_label.size_flags_vertical = (
			Control.SIZE_SHRINK_BEGIN
		)

		option_label.mouse_filter = (
			Control.MOUSE_FILTER_STOP
		)

		option_label.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_LEFT
		)

		option_label.vertical_alignment = (
			VERTICAL_ALIGNMENT_CENTER
		)

		option_label.text = _choices[index]

		option_label.add_theme_font_override(
			"font",
			CHOICE_FONT
		)

		option_label.add_theme_font_size_override(
			"font_size",
			CHOICE_FONT_SIZE
		)

		option_label.add_theme_color_override(
			"font_color",
			CHOICE_FONT_COLOR
		)

		option_label.modulate.a = CHOICE_UNSELECTED_ALPHA

		option_label.mouse_entered.connect(
			_on_choice_label_mouse_entered.bind(index)
		)

		choice_list.add_child(option_label)

		_choice_labels.append(option_label)

	_update_choice_labels()


func _clear_choice_labels() -> void:
	_choice_labels.clear()
	_choice_row_tops.clear()
	_choice_row_heights.clear()

	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()
	_row_tween = null

	if not is_instance_valid(choice_list):
		return

	for child in choice_list.get_children():
		child.queue_free()


func _update_choice_labels() -> void:
	# Rebuilds visual state (alpha + horizontal lean) for every row based on
	# which index is currently selected, and repositions the sliding
	# highlight bar to match. Text content itself no longer changes between
	# selected/unselected — only presentation does — which keeps the label's
	# natural width stable instead of reflowing when a prefix glyph appears.
	#
	# FIXED: Previously the tween was killed and recreated inside the loop,
	# so only the LAST row's properties survived — all earlier rows had their
	# tweens killed before they could animate. Now we create ONE tween and
	# add every row's properties to it, then start it once.
	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()

	_row_tween = create_tween()
	_row_tween.set_parallel(true)
	_row_tween.set_trans(Tween.TRANS_SINE)
	_row_tween.set_ease(Tween.EASE_OUT)

	for index in range(_choice_labels.size()):
		var label := _choice_labels[index]

		if not is_instance_valid(label):
			continue

		var is_selected: bool = index == _selected_choice_index

		var target_alpha: float = (
			CHOICE_SELECTED_ALPHA if is_selected
			else CHOICE_UNSELECTED_ALPHA
		)

		var target_offset_x: float = (
			CHOICE_ROW_SELECT_OFFSET if is_selected else 0.0
		)

		_row_tween.tween_property(
			label,
			"modulate:a",
			target_alpha,
			CHOICE_ROW_FADE_DURATION
		)

		_row_tween.tween_property(
			label,
			"position:x",
			target_offset_x,
			CHOICE_ROW_SLIDE_DURATION
		)

	_move_highlight_to_selected()
	_update_selection_indicator()


# ============================================================================
# SELECTION HIGHLIGHT
# ============================================================================

func _move_highlight_to_selected() -> void:
	if not is_instance_valid(selection_highlight):
		return

	if _choice_row_tops.is_empty():
		return

	if (
		_selected_choice_index < 0
		or _selected_choice_index >= _choice_row_tops.size()
	):
		return

	var row_top: float = _choice_row_tops[_selected_choice_index]
	var row_height: float = _choice_row_heights[_selected_choice_index]

	# Highlight sits behind ChoiceList using the same left/right padding
	# ChoiceList itself uses, so its edges line up with the text column.
	var target_left: float = 12.0
	var target_right: float = -12.0
	var target_top: float = 10.0 + row_top
	var target_bottom: float = target_top + row_height

	if not _highlight_primed:
		_highlight_primed = true
		selection_highlight.offset_left = target_left
		selection_highlight.offset_right = target_right
		selection_highlight.offset_top = target_top
		selection_highlight.offset_bottom = target_bottom
		selection_highlight.modulate.a = 1.0

		# Show the left accent bar on the first highlight.
		if is_instance_valid(left_accent):
			left_accent.modulate.a = 1.0

		_start_highlight_pulse()
		return

	if is_instance_valid(_highlight_tween) and _highlight_tween.is_valid():
		_highlight_tween.kill()

	_highlight_tween = create_tween()
	_highlight_tween.set_parallel(true)
	_highlight_tween.set_trans(Tween.TRANS_QUINT)
	_highlight_tween.set_ease(Tween.EASE_OUT)

	_highlight_tween.tween_property(
		selection_highlight,
		"offset_top",
		target_top,
		HIGHLIGHT_MOVE_DURATION
	)

	_highlight_tween.tween_property(
		selection_highlight,
		"offset_bottom",
		target_bottom,
		HIGHLIGHT_MOVE_DURATION
	)


func _update_selection_indicator() -> void:
	# Positions the ▸ arrow on the left edge of the selected row.
	if not is_instance_valid(selection_indicator):
		return

	if _choice_row_tops.is_empty():
		selection_indicator.visible = false
		return

	if (
		_selected_choice_index < 0
		or _selected_choice_index >= _choice_row_tops.size()
	):
		selection_indicator.visible = false
		return

	var row_top: float = _choice_row_tops[_selected_choice_index]
	var row_height: float = _choice_row_heights[_selected_choice_index]

	selection_indicator.visible = true
	selection_indicator.position = Vector2(
		16.0,
		10.0 + row_top + (row_height - selection_indicator.size.y) * 0.5
	)
	selection_indicator.modulate.a = 1.0

	_start_indicator_pulse()


func _start_indicator_pulse() -> void:
	# The ▸ arrow breathes — a subtle scale pulse that draws the eye to the
	# selected row without being distracting.
	if is_instance_valid(_indicator_tween) and _indicator_tween.is_valid():
		_indicator_tween.kill()

	if not is_instance_valid(selection_indicator):
		return

	_indicator_tween = create_tween()
	_indicator_tween.set_loops()
	_indicator_tween.tween_property(
		selection_indicator,
		"scale",
		Vector2(INDICATOR_PULSE_SCALE_MAX, INDICATOR_PULSE_SCALE_MAX),
		INDICATOR_PULSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_indicator_tween.tween_property(
		selection_indicator,
		"scale",
		Vector2(INDICATOR_PULSE_SCALE_MIN, INDICATOR_PULSE_SCALE_MIN),
		INDICATOR_PULSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _start_highlight_pulse() -> void:
	# The highlight bar subtly breathes — a gentle alpha oscillation that
	# makes the selected row feel alive rather than a static rectangle.
	if not is_instance_valid(selection_highlight):
		return

	var pulse_tween := create_tween()
	pulse_tween.set_loops()
	pulse_tween.tween_property(
		selection_highlight,
		"modulate:a",
		HIGHLIGHT_PULSE_ALPHA_MIN,
		HIGHLIGHT_PULSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse_tween.tween_property(
		selection_highlight,
		"modulate:a",
		HIGHLIGHT_PULSE_ALPHA_MAX,
		HIGHLIGHT_PULSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ============================================================================
# CHOICE TEXT MEASUREMENT
# ============================================================================

func _get_required_choice_width() -> float:
	if _choices.is_empty():
		return CHOICE_BOX_MIN_WIDTH

	var longest_text_width: float = 0.0

	for choice in _choices:
		# The selected-state offset (CHOICE_ROW_SELECT_OFFSET) nudges text
		# to the right rather than prepending characters, so the width to
		# reserve is simply the raw text plus that slide distance — using
		# the same value for every row regardless of which one ends up
		# selected, since selection can move at runtime.
		var text_width := CHOICE_FONT.get_string_size(
			choice,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			CHOICE_FONT_SIZE
		).x

		longest_text_width = max(
			longest_text_width,
			text_width + CHOICE_ROW_SELECT_OFFSET
		)

	# Content width + left/right box padding.
	var required_width: float = (
		longest_text_width
		+ CHOICE_HORIZONTAL_PADDING
		+ CHOICE_RIGHT_PADDING
	)

	return clamp(
		required_width,
		CHOICE_BOX_MIN_WIDTH,
		_get_max_choice_box_width()
	)


func _get_max_choice_box_width() -> float:
	if not is_instance_valid(dialogue_box):
		return CHOICE_BOX_MAX_WIDTH

	var dialogue_width: float = dialogue_box.size.x

	if dialogue_width <= 0.0:
		return CHOICE_BOX_MAX_WIDTH

	# Keep a small amount of breathing room so the choice box does not
	# completely consume the dialogue box.
	var max_available_width: float = max(
		CHOICE_BOX_MIN_WIDTH,
		dialogue_width - 20.0
	)

	return min(
		CHOICE_BOX_MAX_WIDTH,
		max_available_width
	)


func _get_max_choice_box_height() -> float:
	# The choices box grows UPWARD from its anchored bottom edge (see
	# _update_choices_box_size). Without a ceiling, a long enough choice
	# list pushes offset_top past the top of DialogueBox — or clean off the
	# top of the viewport — with no error, just a silently clipped box.
	# This computes how much room is actually available above the bottom
	# anchor and clamps to it.
	if not is_instance_valid(choices_box) or not is_instance_valid(dialogue_box):
		return 100000.0

	# ChoicesBox's bottom sits at DialogueBox's bottom minus 10px (see the
	# offset_bottom = -10.0 constant used below). Everything above that,
	# down to the top of DialogueBox itself, is fair game — with a safety
	# margin so the box never touches the very top edge of its parent.
	var available_height: float = (
		dialogue_box.size.y
		- CHOICES_TOP_SAFETY_MARGIN
	)

	return max(CHOICE_ROW_MIN_HEIGHT, available_height)


func _calculate_wrapped_height(
	text: String,
	content_width: float
) -> float:
	if text.is_empty():
		return CHOICE_ROW_MIN_HEIGHT

	if content_width <= 1.0:
		return CHOICE_ROW_MIN_HEIGHT

	var words: PackedStringArray = text.split(
		" ",
		false
	)

	if words.is_empty():
		return CHOICE_ROW_MIN_HEIGHT

	var line_count: int = 1
	var current_line: String = ""

	for word in words:
		var candidate: String

		if current_line.is_empty():
			candidate = word
		else:
			candidate = current_line + " " + word

		var candidate_width := CHOICE_FONT.get_string_size(
			candidate,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			CHOICE_FONT_SIZE
		).x

		if (
			candidate_width <= content_width
			or current_line.is_empty()
		):
			current_line = candidate
		else:
			line_count += 1
			current_line = word

	# A single enormous word cannot be split by word wrapping.
	# Estimate the number of character-sized chunks so its row still
	# receives enough vertical space.
	var current_line_width := CHOICE_FONT.get_string_size(
		current_line,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		CHOICE_FONT_SIZE
	).x

	if current_line_width > content_width:
		var extra_lines: int = int(
			ceil(
				current_line_width
				/ content_width
			)
		)

		line_count += max(
			0,
			extra_lines - 1
		)

	var calculated_height: float = (
		line_count
		* CHOICE_LINE_HEIGHT
	)

	return max(
		CHOICE_ROW_MIN_HEIGHT,
		calculated_height
	)


# ============================================================================
# CHOICE BOX SIZE
# ============================================================================

func _update_choices_box_size() -> void:
	if not is_instance_valid(choices_box):
		return

	if not is_instance_valid(choice_list):
		return

	var box_width: float = _get_required_choice_width()

	# Because the right edge is anchored to the DialogueBox,
	# increasing the width moves the left side further left.
	choices_box.offset_left = -box_width
	choices_box.offset_right = 0.0

	# Content width inside the NinePatchRect.
	var content_width: float = max(
		1.0,
		box_width
		- CHOICE_HORIZONTAL_PADDING
		- CHOICE_RIGHT_PADDING
	)

	_choice_row_tops.clear()
	_choice_row_heights.clear()

	var total_choice_height: float = 0.0

	for index in range(_choice_labels.size()):
		var label := _choice_labels[index]

		if not is_instance_valid(label):
			continue

		var row_height := _calculate_wrapped_height(
			_choices[index],
			content_width
		)

		label.custom_minimum_size = Vector2(
			0.0,
			row_height
		)

		_choice_row_tops.append(total_choice_height)
		_choice_row_heights.append(row_height)

		total_choice_height += row_height

	var required_height: float = (
		CHOICE_TOP_PADDING
		+ total_choice_height
		+ CHOICE_BOTTOM_PADDING
	)

	# Clamp against the available space above the box's anchored bottom
	# edge. If the content is taller than what's available, ChoiceList
	# (a VBoxContainer inside a clipped-by-layout NinePatchRect) will
	# compress its rows rather than the box punching through the top of the
	# screen — trading "every choice visible but tighter" for "choices
	# silently vanish off-screen," which is the correct tradeoff for a
	# shipped game.
	required_height = min(
		required_height,
		_get_max_choice_box_height()
	)

	choices_box.offset_bottom = -10.0
	choices_box.offset_top = (
		-10.0 - required_height
	)

	choice_list.offset_left = CHOICE_HORIZONTAL_PADDING
	choice_list.offset_right = -CHOICE_RIGHT_PADDING
	choice_list.offset_top = CHOICE_TOP_PADDING
	choice_list.offset_bottom = -CHOICE_BOTTOM_PADDING

	# Keep the pivot on the bottom-right corner, so the open animation
	# expands naturally from the bottom-right.
	_update_choices_box_pivot()


# ============================================================================
# CHOICE BOX VISIBILITY
# ============================================================================

func _hide_choices_immediately() -> void:
	if not is_instance_valid(choices_box):
		return

	choices_box.visible = false
	choices_box.scale = Vector2.ZERO

	_choices_visible = false
	_choices_input_enabled = false
	_highlight_primed = false

	if is_instance_valid(selection_highlight):
		selection_highlight.modulate.a = 0.0

	if is_instance_valid(selection_indicator):
		selection_indicator.visible = false
		selection_indicator.modulate.a = 0.0

	if is_instance_valid(left_accent):
		left_accent.modulate.a = 0.0

	if (
		_choices_tween != null
		and _choices_tween.is_valid()
	):
		_choices_tween.kill()

	_choices_tween = null

	if is_instance_valid(_highlight_tween) and _highlight_tween.is_valid():
		_highlight_tween.kill()
	_highlight_tween = null

	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()
	_row_tween = null

	if is_instance_valid(_indicator_tween) and _indicator_tween.is_valid():
		_indicator_tween.kill()
	_indicator_tween = null


# ============================================================================
# CONTINUE ARROW
# ============================================================================

func _start_arrow_animation() -> void:
	if not is_instance_valid(_active_continue_indicator):
		return

	_stop_arrow_animation()
	_active_continue_indicator.visible = true

	_arrow_tween = create_tween()
	_arrow_tween.set_loops()

	# The active mode's continue indicator slides right and back.
	_arrow_tween.tween_property(
		_active_continue_indicator,
		"position",
		_arrow_base_position
		+ Vector2(
			ARROW_BOUNCE_DISTANCE,
			0.0
		),
		ARROW_BOUNCE_DURATION
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_IN_OUT
	)

	_arrow_tween.tween_property(
		_active_continue_indicator,
		"position",
		_arrow_base_position,
		ARROW_BOUNCE_DURATION
	).set_trans(
		Tween.TRANS_SINE
	).set_ease(
		Tween.EASE_IN_OUT
	)


func _stop_arrow_animation() -> void:
	if (
		_arrow_tween != null
		and _arrow_tween.is_valid()
	):
		_arrow_tween.kill()

	_arrow_tween = null

	if is_instance_valid(_active_continue_indicator):
		_active_continue_indicator.position = _arrow_base_position
		_active_continue_indicator.modulate.a = 1.0


# ============================================================================
# CHOICE BOX OPEN
# ============================================================================

func _open_choices() -> void:
	if not _is_open or _is_closing:
		return

	if _choices.is_empty():
		_start_arrow_animation()
		return

	_stop_arrow_animation()

	_selected_choice_index = 0
	_highlight_primed = false

	_create_choice_labels()

	_update_choices_box_size()
	_update_choices_box_pivot()
	_update_choice_labels()

	choices_box.visible = true
	choices_box.scale = Vector2.ZERO

	_choices_visible = true
	_choices_input_enabled = false

	# ── Choice box entrance ──────────────────────────────────────────
	# The box scales in from the bottom-right corner (its pivot), then
	# each choice row staggers in from the right with a fade — like
	# options being dealt onto the table one at a time.
	_choices_tween = create_tween()

	_choices_tween.set_ease(Tween.EASE_OUT)
	_choices_tween.set_trans(Tween.TRANS_BACK)

	_choices_tween.tween_property(
		choices_box,
		"scale",
		Vector2.ONE,
		CHOICE_OPEN_DURATION
	)

	# Kill any lingering row tween from _update_choice_labels() so it
	# doesn't fight the staggered entrance for position:x control.
	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()
		_row_tween = null

	# Staggered row entrance: each row slides in from the right and fades
	# in, one after another. This makes the choice list feel like it's
	# being "dealt" rather than just appearing.
	for index in range(_choice_labels.size()):
		var label := _choice_labels[index]
		if not is_instance_valid(label):
			continue

		var row_delay: float = CHOICE_OPEN_DURATION * 0.4 + index * CHOICE_ROW_STAGGER
		var home_x: float = label.position.x

		# Start off-screen to the right, invisible.
		label.position.x = home_x + CHOICE_ROW_ENTER_SLIDE
		label.modulate.a = 0.0

		_choices_tween.parallel().tween_property(
			label,
			"position:x",
			home_x,
			CHOICE_ROW_ENTER_DURATION
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(row_delay)

		_choices_tween.parallel().tween_property(
			label,
			"modulate:a",
			CHOICE_UNSELECTED_ALPHA,
			CHOICE_ROW_ENTER_DURATION * 0.7
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(row_delay)

	_choices_tween.tween_callback(
		_enable_choice_input
	)


func _enable_choice_input() -> void:
	if _is_open and not _is_closing:
		_choices_input_enabled = true
		# Re-apply selection visuals now that the staggered entrance is done —
		# the entrance set every row to unselected alpha, so the selected row
		# needs its highlight/indicator/alpha corrected.
		_update_choice_labels()


# ============================================================================
# CHOICE SELECTION
# ============================================================================

func _move_choice_selection(direction: int) -> void:
	if _choices.is_empty():
		return

	_selected_choice_index += direction

	if _selected_choice_index < 0:
		_selected_choice_index = (
			_choices.size() - 1
		)

	elif _selected_choice_index >= _choices.size():
		_selected_choice_index = 0

	_update_choice_labels()

	_play_choice_hover_sound()


func _on_choice_label_mouse_entered(index: int) -> void:
	if not _choices_input_enabled:
		return

	if index < 0 or index >= _choices.size():
		return

	if index == _selected_choice_index:
		return

	_selected_choice_index = index

	_update_choice_labels()

	_play_choice_hover_sound()


func _play_choice_hover_sound() -> void:
	if not is_instance_valid(choice_hover_sound_player):
		return

	if choice_hover_sound_player.stream == null:
		return

	choice_hover_sound_player.play()


func _select_choice(index: int) -> void:
	if not _choices_input_enabled:
		return

	if index < 0 or index >= _choices.size():
		return

	_selected_choice_index = index

	_update_choice_labels()

	_confirm_selected_choice()


func _confirm_selected_choice() -> void:
	if not _choices_input_enabled:
		return

	if _selected_choice_index < 0:
		return

	if _selected_choice_index >= _choices.size():
		return

	_choices_input_enabled = false

	var selected_index := _selected_choice_index
	var selected_text := _choices[selected_index]
	var is_perspective := _presentation_mode == DialoguePresentationMode.PERSPECTIVE_INTERACTION
	if is_perspective:
		disable_perspective_input()

	choice_selected.emit(
		selected_index,
		selected_text
	)

	# The perspective owner keeps the composition visible until the fade covers it.
	if not is_perspective:
		close_dialogue()


# ============================================================================
# CLOSE
# ============================================================================

func close_dialogue() -> void:
	if not _is_open or _is_closing:
		return

	if _presentation_mode == DialoguePresentationMode.PERSPECTIVE_INTERACTION:
		_is_open = false
		_is_closing = true
		disable_perspective_input()
		hide()
		remove_from_group(PAUSE_BLOCKING_GROUP)
		queue_free()
		dialogue_finished.emit()
		return

	_is_closing = true
	_is_open = false
	_is_typing = false
	_can_advance = false
	_choices_input_enabled = false

	_stop_arrow_animation()

	if (
		_choices_tween != null
		and _choices_tween.is_valid()
	):
		_choices_tween.kill()

	_choices_tween = null

	if _speaker_tween != null and _speaker_tween.is_valid():
		_speaker_tween.kill()

	_speaker_tween = null

	if is_instance_valid(_highlight_tween) and _highlight_tween.is_valid():
		_highlight_tween.kill()
	_highlight_tween = null

	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()
	_row_tween = null

	if is_instance_valid(_indicator_tween) and _indicator_tween.is_valid():
		_indicator_tween.kill()
	_indicator_tween = null

	if is_instance_valid(selection_indicator):
		selection_indicator.visible = false
		selection_indicator.modulate.a = 0.0

	if is_instance_valid(left_accent):
		left_accent.modulate.a = 0.0

	_kill_typing_sound_tween()

	if is_instance_valid(typing_sound_player):
		typing_sound_player.stop()
		typing_sound_player.volume_db = (
			TYPING_SOUND_NORMAL_VOLUME_DB
		)

	if is_instance_valid(AudioManager):
		AudioManager.stop_npc_dialogue()

	_kill_tweens()

	if _presentation_mode == DialoguePresentationMode.CINEMATIC_LETTERBOX:
		_stop_cinematic_float(false)
		_start_cinematic_close()
		return

	_active_dialogue_label.text = ""
	_active_dialogue_label.visible_characters = 0
	continue_arrow.visible = false
	cinematic_continue_indicator.visible = false

	_box_tween = create_tween()

	_box_tween.set_parallel(true)

	_box_tween.set_ease(Tween.EASE_IN)
	_box_tween.set_trans(Tween.TRANS_QUAD)

	# Slide the dialogue box down and scale it flat — it exits the way it
	# entered, giving the close a physical "putting it away" feel.
	_box_tween.tween_property(
		dialogue_box,
		"scale",
		Vector2(1.0, 0.0),
		BOX_CLOSE_DURATION
	)
	_box_tween.tween_property(
		dialogue_box,
		"position",
		_dialogue_box_home_position + Vector2(0.0, BOX_SLIDE_UP_DISTANCE * 0.5),
		BOX_CLOSE_DURATION
	).set_trans(Tween.TRANS_QUINT)

	# Drop shadow fades out with the box.
	if is_instance_valid(drop_shadow) and drop_shadow.visible:
		_box_tween.tween_property(
			drop_shadow,
			"modulate:a",
			0.0,
			SHADOW_FADE_OUT_DURATION
		).set_trans(Tween.TRANS_SINE)

	if _choices_visible or choices_box.visible:
		_box_tween.tween_property(
			choices_box,
			"scale",
			Vector2.ZERO,
			CHOICE_CLOSE_DURATION
		)

	if speaker_box.visible:
		_box_tween.tween_property(
			speaker_box,
			"scale",
			Vector2.ZERO,
			SPEAKER_CLOSE_DURATION
		)

	_box_tween.set_parallel(false)

	_box_tween.tween_callback(
		_finish_close
	)


func _start_cinematic_close() -> void:
	_cinematic_transitioning_in = false
	_cinematic_transitioning_out = true
	_cinematic_transition_tween = create_tween()
	_cinematic_transition_tween.set_parallel(true)
	_cinematic_transition_tween.set_trans(Tween.TRANS_CUBIC)
	_cinematic_transition_tween.set_ease(Tween.EASE_IN)
	_cinematic_transition_tween.tween_property(
		cinematic_subtitle_content,
		"modulate:a",
		0.0,
		CINEMATIC_CLOSE_DURATION
	).set_trans(Tween.TRANS_SINE)
	_cinematic_transition_tween.tween_property(
		cinematic_continue_indicator,
		"modulate:a",
		0.0,
		CINEMATIC_CLOSE_DURATION
	).set_trans(Tween.TRANS_SINE)
	_cinematic_transition_tween.tween_property(
		cinematic_subtitle_content,
		"offset_top",
		CINEMATIC_CONTENT_TOP_MARGIN,
		CINEMATIC_CLOSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_cinematic_transition_tween.tween_property(
		cinematic_subtitle_content,
		"offset_bottom",
		CINEMATIC_CONTENT_BOTTOM_OFFSET,
		CINEMATIC_CLOSE_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var top_bar_exit_offset: float = -cinematic_top_bar.size.y
	_cinematic_transition_tween.tween_property(
		cinematic_top_bar,
		"offset_top",
		top_bar_exit_offset,
		CINEMATIC_CLOSE_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_top_bar,
		"offset_bottom",
		top_bar_exit_offset,
		CINEMATIC_CLOSE_DURATION
	)

	var bottom_bar_exit_offset: float = cinematic_bottom_bar.size.y
	_cinematic_transition_tween.tween_property(
		cinematic_bottom_bar,
		"offset_top",
		bottom_bar_exit_offset,
		CINEMATIC_CLOSE_DURATION
	)
	_cinematic_transition_tween.tween_property(
		cinematic_bottom_bar,
		"offset_bottom",
		bottom_bar_exit_offset,
		CINEMATIC_CLOSE_DURATION
	)
	_cinematic_transition_tween.set_parallel(false)
	_cinematic_transition_tween.tween_callback(
		_on_cinematic_close_finished
	)


func _on_cinematic_close_finished() -> void:
	_cinematic_transitioning_out = false
	_finish_close()


func _finish_close() -> void:
	choices_box.visible = false
	choices_box.scale = Vector2.ZERO

	speaker_box.visible = false
	speaker_box.scale = Vector2.ZERO

	if is_instance_valid(drop_shadow):
		drop_shadow.visible = false
		drop_shadow.modulate.a = 0.0

	if is_instance_valid(selection_indicator):
		selection_indicator.visible = false
		selection_indicator.modulate.a = 0.0

	if is_instance_valid(left_accent):
		left_accent.modulate.a = 0.0

	_cinematic_transitioning_in = false
	_cinematic_transitioning_out = false
	_stop_cinematic_float(true)
	cinematic_dialogue_text.text = ""
	cinematic_dialogue_text.visible_characters = 0
	cinematic_speaker_label.text = ""
	cinematic_speaker_label.visible = false
	cinematic_continue_indicator.visible = false
	cinematic_continue_indicator.modulate.a = 1.0
	cinematic_subtitle_content.modulate.a = 0.0
	cinematic_top_bar.offset_top = 0.0
	cinematic_top_bar.offset_bottom = 0.0
	cinematic_bottom_bar.offset_top = 0.0
	cinematic_bottom_bar.offset_bottom = 0.0
	cinematic_overlay.visible = false

	if is_instance_valid(_active_dialogue_label):
		_active_dialogue_label.text = ""
		_active_dialogue_label.visible_characters = 0

	_choices_visible = false
	_choices_input_enabled = false
	_highlight_primed = false

	visible = false

	_unlock_player()

	dialogue_finished.emit()

	queue_free()


# ============================================================================
# CLEANUP
# ============================================================================

func _kill_tweens() -> void:
	if (
		_box_tween != null
		and _box_tween.is_valid()
	):
		_box_tween.kill()

	if (
		_arrow_tween != null
		and _arrow_tween.is_valid()
	):
		_arrow_tween.kill()

	if (
		_choices_tween != null
		and _choices_tween.is_valid()
	):
		_choices_tween.kill()

	if (
		_speaker_tween != null
		and _speaker_tween.is_valid()
	):
		_speaker_tween.kill()

	if is_instance_valid(_highlight_tween) and _highlight_tween.is_valid():
		_highlight_tween.kill()

	if is_instance_valid(_row_tween) and _row_tween.is_valid():
		_row_tween.kill()

	if is_instance_valid(_indicator_tween) and _indicator_tween.is_valid():
		_indicator_tween.kill()

	if (
		_cinematic_transition_tween != null
		and _cinematic_transition_tween.is_valid()
	):
		_cinematic_transition_tween.kill()

	if (
		_cinematic_float_tween != null
		and _cinematic_float_tween.is_valid()
	):
		_cinematic_float_tween.kill()

	_kill_typing_sound_tween()

	_box_tween = null
	_arrow_tween = null
	_choices_tween = null
	_speaker_tween = null
	_highlight_tween = null
	_row_tween = null
	_indicator_tween = null
	_cinematic_transition_tween = null
	_cinematic_float_tween = null


func _exit_tree() -> void:
	if _presentation_mode == DialoguePresentationMode.PERSPECTIVE_INTERACTION:
		disable_perspective_input()
	_kill_tweens()

	var viewport := get_viewport()

	if viewport != null:
		if viewport.size_changed.is_connected(
			_on_viewport_size_changed
		):
			viewport.size_changed.disconnect(
				_on_viewport_size_changed
			)

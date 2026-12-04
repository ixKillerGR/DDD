extends Resource
class_name IndicatorStyleData
## One interaction-indicator "look": which texture to show and how it
## behaves, for one InteractionIndicator.IndicatorType. Pure presentation
## data — it has no opinion about detection, locking, or interaction
## logic; InteractionIndicator owns all of that and only reads these
## fields.
##
## InteractionIndicator.tscn embeds one of these per supported
## InteractionIndicator.IndicatorType in its `style_library` export. To add
## another style: add the new value to InteractionIndicator.IndicatorType,
## then add one more entry here with that type set. Nothing else needs to
## change.

## Must match one InteractionIndicator.IndicatorType. Two style_library
## entries with the same type is a configuration mistake — InteractionIndicator
## logs a warning and keeps whichever it saw first.
@export var indicator_type: InteractionIndicator.IndicatorType = InteractionIndicator.IndicatorType.DEFAULT

@export_group("Visual")
## Source art for this style. Every built-in style currently points at
## the same InteractButtonBox.png placeholder — swap in dedicated
## per-category art here later with zero code changes.
@export var texture: Texture2D
## When false, this style deliberately draws NO texture: the texture rect
## is cleared and hidden so a minimalist prompt can present as plain
## glyph/backing art (the PASSAGE style). When true with a null texture,
## the scene's default texture is kept as a last-resort visual — the
## original behavior, unchanged for existing styles.
@export var use_texture: bool = true
## On-screen bounding box in real pixels, fitted to the texture's native
## aspect ratio (never stretched). See InteractionIndicator._aspect_fit().
## For textureless styles the box is used as-is (no texture to fit).
@export var display_size: Vector2 = Vector2(48, 48)
## Nudge for the key label only, for art whose visual center is offset
## (e.g. a speech bubble with a tail at the bottom).
@export var label_offset: Vector2 = Vector2.ZERO
## Key label font size. 0 = derive automatically from display_size
## (InteractionIndicator.KEY_FONT_RATIO / MIN_FONT_SIZE).
@export var key_font_size: int = 0
## Key label color override. The default is fully transparent, which
## keeps the shared InteractionTheme label color — existing styles are
## unchanged. Give it a visible color for styles that render the glyph
## on their own backing (e.g. PASSAGE).
@export var key_font_color: Color = Color(0, 0, 0, 0)
## Draw the thin dark rounded backing (a Panel node in the shared
## InteractionIndicator.tscn) behind the key glyph. Intended for
## textureless styles that need contrast against the world.
@export var key_backing: bool = false
## Show the small downward triangle at the bottom of the box that marks
## the exact threshold/passage point (the PASSAGE style). The marker is a
## lightweight Polygon2D in the shared InteractionIndicator.tscn; it moves
## with the same bob as the key glyph.
@export var threshold_marker: bool = false

@export_group("Motion")
## Direction the idle bob travels, e.g. Vector2(0, 1) = straight up/down.
## Does not need to be a unit vector, but should be close to one —
## distance is controlled entirely by bob_distance_ratio below.
@export var bob_axis: Vector2 = Vector2(0, 1)
## Bob travel as a fraction of display_size.y; InteractionIndicator clamps
## the result to a small pixel range so it can never become a shake at
## any display_size.
@export var bob_distance_ratio: float = 0.12
## Seconds for one leg of the bob loop (there are 4 legs per full cycle).
## Keep the full cycle (4 × leg) around 1.0–1.5 s: slower reads as sluggish
## rather than gentle.
@export var bob_leg_duration: float = 0.28
## Seconds for the show/hide scale tween.
@export var expand_duration: float = 0.15

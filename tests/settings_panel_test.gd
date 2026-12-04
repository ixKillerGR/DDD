extends SceneTree

## settings_panel_test.gd — permanent regression harness for the Village-style
## SettingsPanel (see project memory "project-settings-village-redesign").
##
## COVERED
##   T1 — rapid keyboard category switching: only the selected category's row
##        group is ever visible (checked synchronously after every switch).
##   T2 — rapid mouse-style clicks in every order plus same-frame mashing;
##        the settled state has exactly one visible group at full alpha, and
##        no click ever focuses a row (selection belongs to the keyboard).
##   T3 — closing/reopening the panel mid-switch self-heals (default category
##        shown, full alpha); a click during or after a switch never focuses
##        a row, no matter the switch order.
##   T4 — the dialog title is center-aligned and the title font adds no
##        trailing glyph spacing that would bias the centering; the compact
##        buttons use the closed FULL_BOX border (1px on all sides, shared
##        alpha, small corner radius); categories and rows keep the
##        fading-edges style.
##   T5 — the APPLY button's right edge matches the settings rows' right edge
##        at several window sizes; the APPLY attention state tints the closed
##        border red and returns to neutral.
##   T6 — the mouse-hover gate: opening the panel disarms hover (a resting
##        cursor can never light a row); the first real mouse motion arms it;
##        a reopened panel starts disarmed again.
##
## HOW TO RUN
##   Godot --headless --script res://tests/settings_panel_test.gd
##   Exit code 0 = all checks passed; 1 = at least one failure.
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## profile BEFORE the autoloads are added, so SettingsManager/GameState cannot
## read or write the developer's real save/settings. This test never presses
## APPLY, so nothing is written at all.

const ISOLATED_PROFILE := "HorrorSettingsPanelTest"
## Scene/script paths are deliberately NOT preloaded (Godot 4.7 --script
## entry-compile trap: any parse-time pull of a script that references an
## autoload poisons the cache and breaks every later load).
const PANEL_SCENE_PATH := "res://scenes/ui/settings/SettingsPanel.tscn"
const BUTTON_SCRIPT_PATH := "res://scripts/UI/Settings/settings_button.gd"
const PERSISTENCE_SCRIPT_PATH := "res://scripts/settings/SettingsPersistence.gd"

const WATCHDOG_SECONDS := 120.0
## Longer than ROWS_FADE_IN_TIME (0.16 s) so a crossfade has fully finished.
const SETTLE_TIME := 0.25

const CATEGORY_PATHS: Array[String] = [
	"ContentRoot/Layout/Body/CategoryColumn/AudioCategory",
	"ContentRoot/Layout/Body/CategoryColumn/CameraCategory",
	"ContentRoot/Layout/Body/CategoryColumn/DisplayCategory",
]
const GROUP_PATHS: Array[String] = [
	"ContentRoot/Layout/Body/RowsColumn/AudioRows",
	"ContentRoot/Layout/Body/RowsColumn/CameraRows",
	"ContentRoot/Layout/Body/RowsColumn/DisplayRows",
]
## First row of each category (first index = AUDIO, the default selection).
const FIRST_ROW_PATHS: Array[String] = [
	"ContentRoot/Layout/Body/RowsColumn/AudioRows/MasterRow",
	"ContentRoot/Layout/Body/RowsColumn/CameraRows/CameraRow",
	"ContentRoot/Layout/Body/RowsColumn/DisplayRows/FullscreenRow",
]
const COMPACT_BUTTON_PATHS: Array[String] = [
	"ContentRoot/Layout/Body/RowsColumn/BottomBar/BackButton",
	"ContentRoot/Layout/Body/RowsColumn/BottomBar/ApplyButton",
	"UnsavedDialog/DialogBox/Margin/VBox/ButtonsRow/DiscardButton",
	"UnsavedDialog/DialogBox/Margin/VBox/ButtonsRow/CancelButton",
]
## Wide elements that must keep the fading-edges Village style.
const WIDE_ELEMENT_PATHS: Array[String] = [
	"ContentRoot/Layout/Body/CategoryColumn/AudioCategory",
	"ContentRoot/Layout/Body/CategoryColumn/CameraCategory",
	"ContentRoot/Layout/Body/CategoryColumn/DisplayCategory",
	"ContentRoot/Layout/Body/RowsColumn/AudioRows/MasterRow",
	"ContentRoot/Layout/Body/RowsColumn/AudioRows/SfxRow",
	"ContentRoot/Layout/Body/RowsColumn/CameraRows/CameraRow",
	"ContentRoot/Layout/Body/RowsColumn/DisplayRows/FullscreenRow",
]

const DIALOG_TITLE_PATH := "UnsavedDialog/DialogBox/Margin/VBox/DialogTitle"
const APPLY_PATH := "ContentRoot/Layout/Body/RowsColumn/BottomBar/ApplyButton"
const MASTER_ROW_PATH := "ContentRoot/Layout/Body/RowsColumn/AudioRows/MasterRow"
const AUDIO_DIVIDER_PATH := "ContentRoot/Layout/Body/RowsColumn/AudioRows/Divider"

const LAYOUT_SIZES: Array[Vector2i] = [
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1080),
]

var _tree: SceneTree
var _panel: Control
var _checks := 0
var _failures := 0


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


## Standalone entry (main-loop mode).
func _main_loop_entry() -> void:
	var watchdog := create_timer(WATCHDOG_SECONDS)
	watchdog.timeout.connect(func():
		push_error("settings_panel_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== settings_panel_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== settings_panel_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)

	await _open_panel()
	_check_single_visible(0, "fresh panel shows only the AUDIO group")

	await _t1_keyboard_mash()
	await _t2_click_mash()
	await _t3_reopen_mid_switch()
	await _t4_dialog_title_and_borders()
	await _t5_layout_and_attention()
	await _t6_hover_gate()

	_panel.queue_free()
	await _tree.process_frame

	var persistence_constants: Dictionary = \
		(load(PERSISTENCE_SCRIPT_PATH) as GDScript).get_script_constant_map()
	var settings_path := String(persistence_constants["SETTINGS_PATH"])
	_check(
		not FileAccess.file_exists(settings_path),
		"no settings were written (APPLY never pressed)"
	)
	return _failures


# =============================================================================
# T1 — rapid keyboard category switching
# =============================================================================
func _t1_keyboard_mash() -> void:
	print("T1 rapid keyboard category switching")
	var categories := _categories()
	var orders: Array = [
		[0, 1, 2],
		[2, 1, 0],
		[1, 0, 2],
		[0, 2, 1],
		[0, 1, 2, 0, 1],
		[2, 0, 2, 1, 2],
		[1, 2, 1, 2, 0, 0, 1],
	]
	for order: Array in orders:
		for index: int in order:
			# Focus-driven switching: focus_entered selects the category.
			categories[index].grab_focus()
			_check_single_visible(index, "keyboard switch to %d" % index)
		await _tree.create_timer(SETTLE_TIME).timeout
		_check_settled(int(order[order.size() - 1]), "keyboard mash settle")


# =============================================================================
# T2 — rapid mouse-style category clicks
# =============================================================================
func _t2_click_mash() -> void:
	print("T2 rapid mouse-style category clicks")
	var categories := _categories()
	var orders: Array = [
		[0, 1, 2],
		[2, 1, 0],
		[1, 0, 2],
		[0, 2, 1],
		[2, 0, 1],
		[1, 2, 0],
	]
	for order: Array in orders:
		for index: int in order:
			# A real mouse click focuses the button first, then the press
			# lands on it — reproduce exactly that order.
			categories[index].grab_focus()
			categories[index].pressed.emit()
			_check_single_visible(index, "click switch to %d" % index)
		await _tree.create_timer(SETTLE_TIME).timeout
		var expected: int = order[order.size() - 1]
		_check_settled(expected, "click mash settle")
		_check_false(
			_focus_is_a_row(),
			"click mash: no row was focused by the clicks"
		)
		_check(
			_focus_owner() == categories[expected],
			"click mash: focus stays on the clicked category button"
		)

	# Same-frame mashing: no frame between the clicks at all.
	categories[1].pressed.emit()
	categories[0].pressed.emit()
	categories[2].pressed.emit()
	_check_single_visible(2, "same-frame triple click")
	await _tree.create_timer(SETTLE_TIME).timeout
	_check_settled(2, "same-frame triple click settle")


# =============================================================================
# T3 — close/reopen mid-switch: no click ever focuses a row
# =============================================================================
func _t3_reopen_mid_switch() -> void:
	print("T3 close/reopen mid-switch + click focus rules")
	var categories := _categories()

	categories[1].grab_focus()
	categories[1].pressed.emit()
	await _tree.create_timer(0.05).timeout  # mid fade-in (0.16 s total)
	_panel.prepare_for_open()
	_check_single_visible(0, "reopen mid-switch restores the AUDIO group")
	var all_full := true
	for group: Control in _groups():
		if not is_equal_approx(group.modulate.a, 1.0):
			all_full = false
	_check(all_full, "reopen mid-switch leaves every group at full alpha")
	_check_false(
		_focus_is_a_row(),
		"reopen mid-switch: no row is focused"
	)

	# Stale request: a click on CAMERA, then a keyboard switch to DISPLAY
	# before the crossfade ends — the CAMERA click must not steal focus.
	_panel._on_category_pressed(1)
	_panel._select_category(2)
	await _tree.create_timer(SETTLE_TIME).timeout
	_check_single_visible(2, "the keyboard switch right after a click wins")
	_check_false(
		_focus_is_a_row(),
		"a click during a switch never focuses a row"
	)
	_check_false(
		_focus_owner() == _panel.camera_row,
		"stale click did not steal focus into the hidden CAMERA group"
	)

	# A fresh click selects the category but never enters its rows.
	categories[1].grab_focus()
	categories[1].pressed.emit()
	await _tree.create_timer(SETTLE_TIME).timeout
	_check_settled(1, "fresh click settle")
	_check_false(
		_focus_owner() == _panel.camera_row,
		"fresh click does not focus the category's first row"
	)


# =============================================================================
# T4 — dialog title centering + compact-button borders
# =============================================================================
func _t4_dialog_title_and_borders() -> void:
	print("T4 dialog title centering + compact-button borders")
	var title: Label = _panel.get_node(DIALOG_TITLE_PATH)
	_check(
		title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,
		"dialog title is center-aligned"
	)

	# Centering by the shaped width is only optically correct while the font
	# adds no trailing glyph spacing. Measured live on Godot 4.7.1: N glyphs
	# contribute N-1 gaps, so horizontal_alignment alone centers the title.
	var title_font: Font = title.get_theme_font(&"font")
	var font_size: int = title.get_theme_font_size(&"font_size")
	var variation := title_font as FontVariation
	_check(variation != null, "dialog title uses the FontVariation")
	if variation:
		var base_font := variation.base_font
		var width_plain: float = base_font.get_string_size(
			title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
		var width_spaced: float = title_font.get_string_size(
			title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
		var gaps := title.text.length() - 1
		var expected_spacing := float(gaps) * float(variation.spacing_glyph)
		_check(
			absf((width_spaced - width_plain) - expected_spacing) <= 2.5,
			"no trailing glyph spacing biases the centered title (%.1f vs %.1f)"
				% [width_spaced - width_plain, expected_spacing]
		)

	var constants: Dictionary = \
		(load(BUTTON_SCRIPT_PATH) as GDScript).get_script_constant_map()
	var border_styles: Dictionary = constants["BorderStyle"]
	var full_box: int = int(border_styles["FULL_BOX"])
	var fade_edges: int = int(border_styles["FADE_EDGES"])
	var border_alpha: float = float(constants["BOX_BORDER_ALPHA"])
	var corner_radius: int = int(constants["BOX_CORNER_RADIUS"])

	for path: String in COMPACT_BUTTON_PATHS:
		var button: Control = _panel.get_node(path)
		_check(int(button.get("border_style")) == full_box, path + " uses FULL_BOX")
		var border := button.get_node_or_null("Highlight/BoxBorder") as Panel
		_check(border != null, path + " has a closed border node")
		if border:
			var style := border.get_theme_stylebox(&"panel") as StyleBoxFlat
			_check(
				style.border_width_left == 1 and style.border_width_top == 1
					and style.border_width_right == 1 and style.border_width_bottom == 1,
				path + " border is 1px on all four sides"
			)
			_check(
				style.corner_radius_top_left == corner_radius
					and style.corner_radius_top_right == corner_radius
					and style.corner_radius_bottom_left == corner_radius
					and style.corner_radius_bottom_right == corner_radius,
				path + " border uses the shared corner radius"
			)
			_check(
				is_equal_approx(style.border_color.a, border_alpha),
				path + " border uses the shared opacity"
			)

	for path: String in WIDE_ELEMENT_PATHS:
		var element: Control = _panel.get_node(path)
		_check(
			int(element.get("border_style")) == fade_edges,
			path + " keeps the fading-edges style"
		)
		_check(
			element.get_node_or_null("Highlight/BoxBorder") == null,
			path + " has no closed border"
		)
		_check(
			element.get_node_or_null("Highlight/TopLine") != null
				and element.get_node_or_null("Highlight/BottomLine") != null,
			path + " keeps its fading edge lines"
		)


# =============================================================================
# T5 — APPLY/rows alignment + attention border
# =============================================================================
func _t5_layout_and_attention() -> void:
	print("T5 APPLY/rows alignment + attention border")
	var apply_button: Control = _panel.get_node(APPLY_PATH)
	var master_row: Control = _panel.get_node(MASTER_ROW_PATH)
	var divider: Control = _panel.get_node(AUDIO_DIVIDER_PATH)

	# Measure with the AUDIO group selected: a hidden control's rect is stale,
	# so T3's leftover CAMERA selection must be reset first.
	_panel._select_category(0)
	await _tree.create_timer(SETTLE_TIME).timeout

	for size: Vector2i in LAYOUT_SIZES:
		_panel.size = Vector2(size)
		await _tree.process_frame
		await _tree.process_frame
		var rows_right: float = master_row.get_global_rect().end.x
		var apply_right: float = apply_button.get_global_rect().end.x
		var divider_right: float = divider.get_global_rect().end.x
		_check(
			absf(apply_right - rows_right) <= 0.5,
			"APPLY right edge matches the rows @ %s" % str(size)
		)
		_check(
			absf(divider_right - rows_right) <= 0.5,
			"row divider right edge matches the rows @ %s" % str(size)
		)

	var border := apply_button.get_node("Highlight/BoxBorder") as Panel
	var style := border.get_theme_stylebox(&"panel") as StyleBoxFlat
	var neutral_alpha: float = style.border_color.a
	apply_button.set_attention(true)
	await _tree.create_timer(0.4).timeout
	_check(
		style.border_color.r > style.border_color.g + 0.2,
		"attention tints the closed border red (got " + str(style.border_color) + ")"
	)
	apply_button.set_attention(false)
	await _tree.create_timer(0.4).timeout
	_check(
		is_equal_approx(style.border_color.a, neutral_alpha)
			and style.border_color.g >= style.border_color.r - 0.01,
		"attention clears back to the neutral border"
	)


# =============================================================================
# T6 — hover gate (dormant on open, armed by the first real mouse motion)
# =============================================================================
func _t6_hover_gate() -> void:
	print("T6 hover gate: dormant on open, armed by motion")
	var row: Control = _panel.get_node(MASTER_ROW_PATH)

	# Opening disarms every hover control: a row that happens to lie under a
	# resting cursor can neither light up nor blip.
	_panel.prepare_for_open()
	await _tree.process_frame
	_check(
		not bool(row.get("hover_enabled")) and not bool(_panel._mouse_hover_armed),
		"opening disarms hover on the rows"
	)
	row._on_highlight_state_changed()
	_check_false(
		float((row.get("_highlight") as Control).modulate.a) >= 0.05,
		"a (spurious) hover event under the gate leaves the row dark"
	)

	# The first real mouse motion arms hover; a later reopen disarms again.
	var motion := InputEventMouseMotion.new()
	_tree.root.push_input(motion)
	await _tree.process_frame
	_check(
		bool(_panel._mouse_hover_armed) and bool(row.get("hover_enabled")),
		"the first mouse motion arms hover"
	)
	_panel.prepare_for_open()
	await _tree.process_frame
	_check(
		not bool(_panel._mouse_hover_armed) and not bool(row.get("hover_enabled")),
		"a reopened panel starts disarmed again"
	)


# =============================================================================
# Helpers
# =============================================================================

func _open_panel() -> void:
	_panel = (load(PANEL_SCENE_PATH) as PackedScene).instantiate() as Control
	_tree.root.add_child(_panel)
	await _tree.process_frame
	_panel.visible = true
	_panel.prepare_for_open()
	await _tree.process_frame


func _categories() -> Array[Control]:
	var out: Array[Control] = []
	for path: String in CATEGORY_PATHS:
		out.append(_panel.get_node(path))
	return out


func _groups() -> Array[Control]:
	var out: Array[Control] = []
	for path: String in GROUP_PATHS:
		out.append(_panel.get_node(path))
	return out


func _focus_owner() -> Control:
	return _tree.root.get_viewport().gui_get_focus_owner()


## True while the keyboard focus sits inside a settings row. Rows are
## identified by script path (never by the SettingsRow class name): naming
## the class in this entry script would compile-pull settings_row.gd, which
## references the AudioManager autoload — the 4.7 --script entry-compile trap.
func _focus_is_a_row() -> bool:
	var owner_control := _focus_owner()
	if owner_control == null:
		return false
	var owner_script: Variant = owner_control.get_script()
	return (
		owner_script is Script
		and (owner_script as Script).resource_path.ends_with("settings_row.gd")
	)


## The hard invariant of the category switching: exactly ONE row group is
## visible — the selected one — at any instant, even mid-crossfade and
## immediately after an interrupted switch.
func _check_single_visible(expected: int, label: String) -> void:
	var visible_indices: Array[int] = []
	for i in GROUP_PATHS.size():
		if (_panel.get_node(GROUP_PATHS[i]) as Control).visible:
			visible_indices.append(i)
	_check(
		visible_indices == [expected],
		label + " (visible groups: " + str(visible_indices) + ")"
	)


## After a crossfade has settled: one visible group, every group at full
## alpha (the invariant resets hidden groups too), no pending focus request.
func _check_settled(expected: int, label: String) -> void:
	_check_single_visible(expected, label)
	var all_full := true
	for group: Control in _groups():
		if not is_equal_approx(group.modulate.a, 1.0):
			all_full = false
	_check(all_full, label + ": every group at full alpha")
	_check_false(
		_focus_is_a_row(),
		label + ": no row holds focus after settling"
	)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)


func _check_false(condition: bool, label: String) -> void:
	_check(not condition, label)
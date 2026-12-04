class_name GameRoot
extends Node2D

## GameRoot — THE VEIL gameplay session host.
##
## One GameRoot instance represents one active gameplay session. It owns:
##   - WorldContainer: the single "world slot" that holds exactly one active
##     environment instance (Home today; future environments load here too).
##   - The persistent player instance (created once per session, never
##     recreated when the environment changes).
##   - The gameplay-session Pause Menu (exactly one).
##
## SESSION LIFETIME AND THE GAMEPLAY CLOCK: a GameRoot instance IS a gameplay
## session, so it also gates GameState's accumulated gameplay-time counter
## (save v12): the clock runs only between a successful session start and
## this node's _exit_tree — never on the Main Menu, while paused, or with the
## game closed.
##
## GameRoot coordinates startup readiness and the transition reveal. It does
## NOT own doors, phone events, dialogue content, saves (GameState is the
## sole persistence coordinator), audio (AudioManager), or transition
## visuals (TransitionScreen autoload).
##
## ENVIRONMENT CONTRACT (for a future environment such as a Street):
##   1. Author the environment as an independent scene (root Node2D) that
##      owns its geometry, collision, interactions, spawn markers, camera-zone
##      resources and local events. Home under
##      res://scenes/Environments/Home/ is the reference implementation.
##   2. Register a stable logical environment id -> scene path entry in
##      ENVIRONMENT_SCENES below. Nothing else should need editing.
##   3. New camera zones use globally unique ZoneDefinition ids under
##      res://resources/Zones. The existing environment_a / environment_b
##      ids are frozen for save compatibility; namespaced ids such as
##      home.living_room are recommended for new zones.
##   4. Cross-environment arrival resolves a named Marker2D spawn point in
##      the destination environment and repositions the persistent player
##      there (the future Type-B service; not implemented in this migration).
##
## SAVE POLICY (approved "Policy A"): save schema v10 stores the player's
## environment identity in PlayerData.current_environment_id; legacy saves
## (<= v9) acquire "home" only through GameState's version-gated migration.
## This session selects its environment from that saved identity and never
## falls back to Home silently: an empty identity alongside a saved location,
## or an unregistered identity, fails loudly without touching the save.
## Cross-environment transitions across independently loaded scenes still
## require the future transition service (proposed; not implemented). See
## res://scripts/Global/GameData/README.md.
##
## FUTURE EXTENSION POINTS (design notes only; nothing speculative here):
##   - Cutscenes: a future cinematic host can be added as another GameRoot
##     child above WorldContainer. Player input locking already exists via
##     player.acquire_input_lock()/release_input_lock(); camera follow is
##     owned by FollowCamera, which is the component a future cutscene
##     camera controller must coordinate with.
##   - A future cross-environment transition service must refuse to start
##     while is_interaction_blocked() returns true (an open
##     InteractionChoiceUI or an in-flight TransitionScreen fade), because
##     runtime interaction UIs are parented to the gameplay session root and
##     would otherwise survive an environment swap mid-dialogue.

const PAUSE_BLOCKING_GROUP: StringName = &"pause_blocker"

const MAIN_MENU_SCENE_PATH: String = (
	"res://scenes/ui/Screens/MainMenu/main_menu.tscn"
)

## Stable logical id -> scene path for independently authored environments.
## The v10 save schema carries the player's environment identity, but this
## build still registers only Home: a second loadable environment requires
## the cross-environment transition service (proposed; not implemented).
const ENVIRONMENT_SCENES: Dictionary = preload("res://scripts/Environments/EnvironmentScenes.gd").PATHS

## The environment a session starts in when the save has no environment
## identity yet (a genuinely new profile, or one that never committed an
## environment). A saved, registered identity takes precedence.
const STARTING_ENVIRONMENT_ID: String = "home"

@onready var world_container: Node2D = $WorldContainer
@onready var player: CharacterBody2D = $player
@onready var pause_menu: CanvasLayer = $PauseMenu

## Logical id of the environment currently loaded into WorldContainer.
## Empty while no environment is loaded.
var active_environment_id: String = ""
var _gameplay_visual_effects: ColorRect


func _ready() -> void:
	# Children (player, PauseMenu) already ran their _ready before this one:
	# the saved position is restored. Resolve
	# the environment from the saved identity, load it, verify the session
	# invariants, then reveal if the Main Menu left the screen black.
	var environment_id: String = _resolve_session_environment()
	var loaded: bool = false

	if not environment_id.is_empty():
		loaded = _load_environment(environment_id)

	if loaded:
		# Keep the runtime identity and the persisted identity in lock-step.
		# A restored session is already equal (a no-op); a fresh session
		# commits its starting environment so its next location save is
		# never unidentified.
		GameState.set_active_environment(environment_id)

		# Start the gameplay clock (save v12): gameplay time advances only
		# while a session actually runs. A failed environment load never
		# activates it, so a dead session cannot accrue time either.
		GameState.set_gameplay_session_active(true)

	_validate_session_invariants()

	if loaded:
		_setup_gameplay_presentation()
		if environment_id == "home":
			var computer_access := preload("res://scripts/computer/ComputerAccess.gd").new()
			computer_access.name = "ComputerAccess"
			add_child(computer_access)
			computer_access.attach(world_container.get_child(0), player)
			var visitors := preload("res://scripts/visitors/HomeVisitors.gd").new()
			visitors.name = "HomeVisitors"
			add_child(visitors)
			visitors.attach(world_container.get_child(0), player)
			var inventory := preload("res://scripts/inventory/HomeInventory.gd").new()
			inventory.name = "HomeInventory"
			add_child(inventory)
			inventory.attach(world_container.get_child(0), player)
		if OS.is_debug_build():
			var debug_controls: Node = load("res://scripts/game/gameplay_debug_controls.gd").new()
			debug_controls.name = "GameplayDebugControls"
			add_child(debug_controls)
		_reveal_when_ready()


func _setup_gameplay_presentation() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "GameplayVisualEffects"
	canvas.layer = 0 # Covers the world, beneath the dialogue and transition layers.
	add_child(canvas)
	_gameplay_visual_effects = ColorRect.new()
	_gameplay_visual_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var overlay := ShaderMaterial.new()
	overlay.shader = preload("res://shaders/gameplay_visual_effects.gdshader")
	_gameplay_visual_effects.material = overlay
	canvas.add_child(_gameplay_visual_effects)
	_gameplay_visual_effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SettingsManager.visuals_changed.connect(_apply_gameplay_visual_effects)
	_apply_gameplay_visual_effects()


func _apply_gameplay_visual_effects() -> void:
	var settings := SettingsManager.pending_settings
	_gameplay_visual_effects.visible = settings.vignette or settings.film_grain
	var overlay := _gameplay_visual_effects.material as ShaderMaterial
	overlay.set_shader_parameter("vignette_enabled", settings.vignette)
	overlay.set_shader_parameter("grain_enabled", settings.film_grain)


## Resolves which registered environment this session must load, from the
## saved identity (approved "Policy A"). Returns "" after reporting a loud
## failure; the caller then loads nothing and, critically, writes nothing —
## a failed session never overwrites or resets the save. Home is NEVER
## assumed silently.
##
##   - saved, registered id       -> load that environment
##   - empty id, no saved location -> new profile -> STARTING_ENVIRONMENT_ID
##   - empty id, saved location    -> schema anomaly -> fail loudly
##   - unregistered id             -> fail loudly (e.g. a save from a build
##     with more content; this build must not overwrite it)
func _resolve_session_environment() -> String:
	var saved_environment_id: String = GameState.current_environment_id

	if saved_environment_id.is_empty():
		if GameState.has_saved_player_position():
			push_error(
				"GameRoot: the save has a player location but no environment identity; refusing to guess an environment. Nothing was loaded or saved."
			)
			_handle_environment_load_failure()
			return ""
		return STARTING_ENVIRONMENT_ID

	if not ENVIRONMENT_SCENES.has(saved_environment_id):
		push_error(
			"GameRoot: saved environment '%s' is not registered in this build; refusing to load it. Nothing was loaded or saved, so existing progress is untouched." % saved_environment_id
		)
		_handle_environment_load_failure()
		return ""

	return saved_environment_id


## Loads a registered environment into WorldContainer. Returns true on
## success. WorldContainer must hold at most one environment instance.
func _load_environment(environment_id: String) -> bool:
	if not world_container.get_children().is_empty():
		push_error(
			(
				"GameRoot: WorldContainer already contains an environment; "
				+ "refusing to load '%s'." % environment_id
			)
		)
		_handle_environment_load_failure()
		return false

	var scene_path: String = String(ENVIRONMENT_SCENES.get(environment_id, ""))
	if scene_path.is_empty():
		push_error(
			"GameRoot: environment '%s' has no registered scene path."
			% environment_id
		)
		_handle_environment_load_failure()
		return false

	var packed_scene: PackedScene = load(scene_path) as PackedScene
	if packed_scene == null:
		push_error(
			"GameRoot: failed to load environment scene '%s'." % scene_path
		)
		_handle_environment_load_failure()
		return false

	var environment: Node = packed_scene.instantiate()
	if environment == null:
		push_error(
			"GameRoot: failed to instantiate environment scene '%s'."
			% scene_path
		)
		_handle_environment_load_failure()
		return false

	world_container.add_child(environment)
	active_environment_id = environment_id
	return true


## Readiness handshake: when the Main Menu entered this scene under a black
## TransitionScreen fade, GameRoot owns the reveal. It waits exactly one
## physics frame — the same sync point Door.gd uses after a camera snap — so
## the camera commits its position before the world is first shown. When the
## scene is run directly (e.g. F6 in the editor), no fade is in flight and
## nothing happens.
func _reveal_when_ready() -> void:
	var transition_screen: Node = get_node_or_null("/root/TransitionScreen")
	if transition_screen == null:
		return
	if not transition_screen.has_method("is_transitioning"):
		return
	if not transition_screen.is_transitioning():
		return

	await get_tree().physics_frame
	transition_screen.fade_to_normal()


## Recovers from a failed environment load: if the screen is currently black
## (entered from the Main Menu), reveal it and return to the Main Menu. This
## must never leave the player on a permanent black screen.
func _handle_environment_load_failure() -> void:
	# An invalid session must never feed a new position back into GameState.
	player.set_physics_process(false)
	var transition_screen: Node = get_node_or_null("/root/TransitionScreen")
	if transition_screen != null and transition_screen.is_transitioning():
		transition_screen.fade_to_normal()
	_return_to_main_menu.call_deferred()


func _return_to_main_menu() -> void:
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if error != OK:
		push_error(
			"GameRoot: failed to return to Main Menu after an environment load failure."
		)


## Session invariants: exactly one player and one Pause Menu must exist in
## the gameplay session. Uniqueness comes from the scene structure; these
## checks surface accidental duplication loudly (e.g. a future environment
## mistakenly re-adding its own player or pause menu).
func _validate_session_invariants() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.size() > 1:
		push_error(
			"GameRoot: %d players exist in group 'player'; exactly one is allowed."
			% players.size()
		)

	var pause_menus: Array[Node] = []
	_collect_named_nodes(self, "PauseMenu", pause_menus)
	if pause_menus.size() > 1:
		push_error(
			"GameRoot: %d PauseMenu instances exist; exactly one is allowed."
			% pause_menus.size()
		)


func _collect_named_nodes(node: Node, wanted_name: String, out: Array) -> void:
	if String(node.name) == wanted_name:
		out.push_back(node)
	for child in node.get_children():
		_collect_named_nodes(child, wanted_name, out)


## True while a dialogue/interaction or transition fade blocks gameplay
## input. A FUTURE cross-environment transition service must refuse to start
## while this returns true (see the contract notes at the top of this file).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("Interact") and not event.is_echo() and has_node("HomeInventory"):
		get_viewport().set_input_as_handled()
		$HomeInventory.use()

func is_interaction_blocked() -> bool:
	return get_tree().get_first_node_in_group(PAUSE_BLOCKING_GROUP) != null


func _exit_tree() -> void:
	# The session ends here (return to the Main Menu, or application quit):
	# stop the gameplay clock so no time is counted outside an active
	# session. The validity guard covers application shutdown, where the
	# autoload may already have been freed.
	if is_instance_valid(GameState):
		GameState.set_gameplay_session_active(false)

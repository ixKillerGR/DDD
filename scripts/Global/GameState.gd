# res://scripts/Global/GameState.gd
extends Node

# =============================================================================
# GameState
#
# Sole persistence coordinator and public compatibility API. Four private
# RefCounted data modules own the fields; GameState coordinates every save,
# load, migration, backup recovery, autosave, and reset. JSON is written via
# one staged temporary file and an atomic primary replacement.
#
# CHANGES FROM ORIGINAL (see analysis):
#   - Fixed player_position_changed emitting when no saved position
#   - Fixed load_game() silent return on missing primary + corrupt backup
#   - Backup load now recreates primary save if missing
#   - Version field is validated as numeric before use
#   - Future save versions are rejected (prevent silent downgrade)
#   - player_position x/y values are type-checked
#   - reset_progress() saves before emitting signals (avoids listener re-save)
#   - _apply_data() ties player_position_saved to valid position data
#   - Temp file cleaned up on final rename failure
#   - load_game() clears _dirty
#   - autosave_interval_sec now updates the timer when changed
#   - Deferred loaded_from_backup to keep signal ordering consistent
#   - Added load_failed signal for UI feedback
#   - Reentrancy guard in save_game()
#   - Comments on remaining hazards (single backup, no checksum, platform copy)
#
# NEW — camera/environment desync fix on reload:
#   - `current_zone_id` + set_player_location() + zone_changed (see below)
#
# NEW (this revision) — objective announcement replay fix:
#   objective_cutscene_seen_text existed but was never written or read by
#   anything, so ObjectiveUI compared against a local variable that resets
#   every launch — making the cinematic title card replay on every game
#   start. Now:
#   - ObjectiveUI asks has_seen_objective_cutscene(text) before playing the
#     big card, and calls mark_objective_cutscene_seen(text) the moment the
#     card STARTS (not when it ends), so quitting mid-card can't replay it.
#   - The marker is persisted in the save, so reloading / restarting shows a
#     quiet reminder panel instead of the cutscene.
#   - reset_progress() clears the marker, so New Game replays announcements.
#   - CURRENT_SAVE_VERSION bumped 6 -> 7. The migration backfills the marker
#     from the current objective for pre-v7 saves (which always stored an
#     empty marker), so existing players do NOT get one final replay after
#     updating — their current objective is treated as already announced.
#   - Version 9 adds StoryData.intro_phone_call_done. Versions <= 8 safely
#     default the dedicated answered-call milestone to false.
#   - Version 10 adds PlayerData.current_environment_id (approved "Policy A"
#     environment identity). Every supported legacy save (<= v9) acquires
#     "home" through the version-gated migration below — the only place that
#     mapping ever happens; there is no silent default anywhere else.
#   - Version 11 adds StoryData.intro_door_conversation_done (the
#     stranger-at-the-door mission's completion milestone). Every supported
#     legacy save (<= v10) safely defaults it to false; no backfill step is
#     needed because "not completed yet" is the correct value everywhere.
#   - Version 12 adds PlayerData.gameplay_time_seconds (the authoritative
#     accumulated gameplay-time counter) and the stranger-door mission's
#     persistent timing/state: StoryData.intro_phone_call_finished,
#     StoryData.intro_door_knock_at_playtime and
#     StoryData.intro_door_knock_triggered. Every supported legacy save
#     (<= v11) safely defaults these (0.0 / false / not-scheduled / false);
#     no GameState backfill step is required. The determined compatibility
#     policy for a legacy save whose phone was answered but whose door
#     mission was unfinished lives in DoorKnockEvent's load reconstruction
#     (one fresh full countdown, recorded at that moment) — see that script
#     and the GameData README for the documented ambiguity.
#   - Version 13 adds WorldData.world_time_milliseconds: the independent,
#     profile-owned fictional world clock. It is never gameplay_time_seconds
#     and legacy saves receive the approved Day 1, 18:00 default.
#
# GAMEPLAY CLOCK (save v12): one authoritative accumulated gameplay-time
# counter lives in PlayerData.gameplay_time_seconds. GameState advances it
# each physics tick ONLY while a gameplay session is active
# (set_gameplay_session_active, driven by GameRoot) and the tree is not
# paused; it never advances on the Main Menu, while paused, or while the
# game is closed. It is not a wall-clock timestamp. The snapshot is marked
# dirty through the normal `changed` notification, so the existing autosave
# batching (5 s) owns disk-write timing — never a write per tick.
#
# SAVE-SYSTEM REPAIR (this revision — SAV-1/2/3/4/5, approved controlled task):
#   - Player-facing persistence feedback: exactly one SaveStatusUI scene is
#     created as a child of this AutoLoad (no new AutoLoad, no competing
#     notification systems). It reports save failures, backup recovery,
#     unreadable-save protection and newer-version blocks in every context
#     (Main Menu, gameplay, Pause Menu, transitions) and presents the
#     quit-failure choice while the application is still alive. Its CanvasLayer
#     must stay ABOVE ObjectiveUI's PAUSE_LAYER (90): the objective pause card
#     occupies the same bottom-center band, so a lower layer would hide the
#     banner exactly in the Pause Menu context (fixed: layer 100).
#   - Future-version write blocks no longer spam autosave attempts, and they
#     no longer soft-lock the Main Menu Quit button or the Pause Menu Exit
#     button; a read-only status API (is_saving_blocked /
#     is_save_blocked_by_newer_version) lets UI scripts branch safely.
#   - Unusable saves are classified per file: content-invalid files are
#     archived under user://save_archive/ BEFORE a fresh profile may write;
#     files that merely could not be read (access/lock errors) are never
#     archived and instead disable writing so they cannot be overwritten.
#   - reset_progress() returns whether the wipe was actually persisted and
#     keeps the snapshot dirty after a failed write.
#   - save_game() re-opens and validates the staged temp file (read-back)
#     before the backup rotation touches the current primary.
#   - The Windows close request now goes through request_quit(): a failed
#     final save shows retry / exit-without-saving / cancel instead of
#     silently quitting on an uncommitted state.
# =============================================================================

# ==========================================================================
# FUTURE MISSION SYSTEM NOTE
#
# PC_Task is currently only a temporary placeholder for future mission
# gameplay. It may later be replaced/renamed as the actual mission system
# develops, for example:
#
#   1_Mission/Lights_Mission
#
# GameState will eventually be used as the persistent source of truth for
# relevant mission/progression state.
#
# DO NOT IMPLEMENT THE FUTURE MISSION SYSTEM OR ADD NEW MISSION SAVE DATA
# UNTIL THE MISSION ARCHITECTURE HAS BEEN DESIGNED AND EXPLICITLY APPROVED.
# ==========================================================================
# --- Signals -----------------------------------------------------------------
signal objective_changed(text: String)
signal power_turned_on_changed(value: bool)
signal player_position_changed(value: Vector2)
signal player_name_changed(value: String)
signal secret_route_changed(value: bool)

## Emitted when the player's current zone/environment id changes (including
## on load, so camera limits / environment-specific setup can be reapplied).
signal zone_changed(zone_id: String)

## Emitted when a GameRoot gameplay session starts (true) or ends (false) —
## the same flag the gameplay clock uses. Main Menu and cutscene scenes own no
## session, so this is how location-driven gameplay audio (e.g. AudioManager's
## exterior ambience) knows whether "the player" exists at all.
signal gameplay_session_changed(active: bool)

## Emitted whenever GameState's authoritative fictional clock changes. The
## value is absolute fictional milliseconds since Day 1, 00:00.
signal world_time_changed(world_time_milliseconds: int)

## Emitted whenever a disk write fails. The built-in SaveStatusUI — a child of
## this AutoLoad, present in every scene — subscribes and tells the player;
## other UI may subscribe too. push_error alone is invisible in an exported
## build.
signal save_failed(reason: String)

## Emitted after a successful disk write. Optional for UI (e.g. a small
## "Saved" indicator) — safe to ignore.
signal save_succeeded

## Emitted if the primary save was unreadable/corrupt and we recovered from
## BACKUP_PATH instead. UI may want to inform the player their progress was
## rolled back slightly.
signal loaded_from_backup

## Emitted when a load fails completely (primary corrupt/missing and backup
## corrupt/missing) and we start fresh. UI should inform the player.
signal load_failed(reason: String)

# --- Owned persistent data modules --------------------------------------------
# These are private to the coordinator. Gameplay callers use the established
# GameState API so mutation notifications, signals, and save timing stay intact.
var _player_data: PlayerData = PlayerData.new()
var _inventory_data: InventoryData = InventoryData.new()
var inventory: InventoryData:
	get:
		return _inventory_data

func commit_inventory(change: Callable) -> bool:
	if _saving or _campaign_committing or is_saving_blocked():
		return false
	var before := inventory.to_save_data()
	if not change.call():
		return false
	if save_game():
		return true
	inventory.load_from_data(before)
	return false
var _story_data: StoryData = StoryData.new()
var _world_data: WorldData = WorldData.new()

const WorldClockRules := preload("res://scripts/Global/WorldClock.gd")

## A recovered backup must not rotate the corrupt primary over the good backup.
var _preserve_backup_during_recovery: bool = false

## Prevent writes from downgrading a save created by a newer game build.
var _future_save_writes_blocked: bool = false

## Prevents writes from overwriting save files that could not be read (an
## access/lock error) or could not be archived after failing validation
## (SAV-3). The files are left exactly as they were; a later load_game()
## re-evaluates the situation. In-memory only, never persisted.
var _protect_unreadable_saves_write_block: bool = false

## Log and emit the blocked-write failure only once per block, so repeated
## explicit saves cannot spam the log or signal listeners (SAV-1). The
## autosave timer skips blocked saves entirely.
var _blocked_save_logged: bool = false

## Reason of the most recent failed save attempt ("" while saving is healthy).
## Read through get_last_save_failure_reason(); cleared by a successful save.
var _last_save_failure_reason: String = ""

## Classification of the most recent load outcome and the notice the UI may
## announce for it. In-memory status only — never persisted (SAV-2).
var _load_outcome: LoadOutcome = LoadOutcome.OK

## True while the quit-choice prompt is asking the player what to do about an
## unsaved final state; guards against recursive close-request loops.
var _quit_prompt_active: bool = false
var _exit_without_saving: bool = false

## The single persistence-feedback UI instance (created lazily the first time
## there is something to report). A passive view: it subscribes to this
## node's signals and pulls the status getters below. Held as its scene root
## type and driven through dynamic call()/connect() so this AutoLoad never
## depends on the UI script's global class identity.
var _status_ui: CanvasLayer = null

# --- Dirty-flag batching -------------------------------------------------------
# Frequent updates (e.g. per-frame position tracking) should not each trigger
# a disk write. Anything that wants an eventual-but-not-immediate save calls
# _mark_dirty() instead of save_game(); an autosave timer flushes it.
var _dirty: bool = false

# Reentrancy guard for save_game()
var _saving: bool = false

# --- Gameplay clock (save v12) -------------------------------------------------
# One GameRoot instance == one active gameplay session. GameRoot turns this on
# once its environment loaded and off when it leaves the tree; while it is
# false no gameplay time accumulates (Main Menu, failed session startup).
var _gameplay_session_active: bool = false

## Runtime authority for fictional time. WorldData is synchronized in coarse
## batches and immediately before a save/teardown, avoiding a data-module
## changed signal on every physics frame while preserving the latest value.
var _runtime_world_time_milliseconds: int = WorldClockRules.DEFAULT_START_TIME_MILLISECONDS
var _world_time_fractional_milliseconds: float = 0.0
const WORLD_DATA_SYNC_INTERVAL_MILLISECONDS: int = WorldClockRules.MILLISECONDS_PER_MINUTE

## The authoritative accumulated gameplay time of the current save, in
## seconds. Monotonic during gameplay, persists across sessions, and resets
## with New Game. Never a wall-clock timestamp.
var gameplay_time_seconds: float:
	get:
		return _player_data.gameplay_time_seconds

## Absolute fictional time for the active save, in milliseconds since Day 1
## 00:00. It is independent from gameplay_time_seconds.
var world_time_milliseconds: int:
	get:
		return _runtime_world_time_milliseconds

@export var autosave_interval_sec: float = 5.0:
	set(value):
		if autosave_interval_sec != value:
			autosave_interval_sec = value
			if _autosave_timer:
				_autosave_timer.wait_time = value

var _autosave_timer: Timer

const SAVE_PATH := "user://game_progress.save"
const BACKUP_PATH := "user://game_progress.backup"
const CURRENT_SAVE_VERSION := 14

const Campaign := preload("res://scripts/Global/GameData/CampaignData.gd")
var campaign: Campaign:
	get:
		return _story_data.campaign

var _campaign_committing := false

func sleep_at_home() -> bool:
	if not campaign.visitors.is_night(world_time_milliseconds) or not _gameplay_session_active or get_tree().paused:
		return false
	var prior_day := campaign.day
	var prior_time := _runtime_world_time_milliseconds
	var saved := commit_campaign(func() -> bool:
		if not campaign.resolve_sleep():
			return false
		if prior_day != campaign.day:
			var morning := prior_time - WorldClockRules.milliseconds_into_day(prior_time) + int(WorldClockRules.SUNRISE_END_HOUR * WorldClockRules.MILLISECONDS_PER_HOUR)
			if morning <= prior_time:
				morning += WorldClockRules.MILLISECONDS_PER_DAY
			_runtime_world_time_milliseconds = morning
		return true)
	if not saved:
		_runtime_world_time_milliseconds = prior_time
		_sync_world_time_to_data()
	elif prior_day != campaign.day:
		_world_time_fractional_milliseconds = 0.0
		world_time_changed.emit(_runtime_world_time_milliseconds)
	return saved

func commit_campaign(change: Callable) -> bool:
	if _campaign_committing or _saving or is_saving_blocked():
		return false
	_campaign_committing = true
	var before := campaign.to_save_data()
	var accepted := bool(change.call())
	if accepted:
		accepted = save_game()
	if not accepted:
		campaign.load_from_data(before)
	_campaign_committing = false
	return accepted

## Directory (inside the user-data area, never inside the project) that
## preserves unusable save files before a fresh profile may overwrite them
## (SAV-3). Archived copies are never touched by the normal save paths.
const SAVE_ARCHIVE_DIR := "user://save_archive"

## The single persistence-feedback UI scene. Instantiated lazily as a child of
## this AutoLoad the first time there is something to report, so it exists in
## every context where persistence matters.
const SAVE_STATUS_UI_SCENE: PackedScene = preload(
	"res://scenes/ui/save_status/SaveStatusUI.tscn"
)

## How the most recent load ended (read-only status; drives the UI notice).
enum LoadOutcome {
	OK,                          # Current save, or a fresh profile, loaded normally.
	RECOVERED_BACKUP,            # Primary unusable; progress recovered from the backup.
	FAILED_INVALID_ARCHIVED,     # No source was loadable; the invalid files were archived.
	FAILED_FUTURE_VERSION,       # Newer-version save preserved; writing is blocked.
	FAILED_UNREADABLE_PROTECTED, # Files unreadable/unarchivable; kept untouched, writing blocked.
}

## Per-file classification recorded by _load_from_path(); input to the
## preservation policy in _handle_no_loadable_source() (SAV-3).
enum FileLoadOutcome {
	OK,
	MISSING,
	ACCESS_ERROR,      # The file exists but could not be opened/read.
	INVALID_CONTENT,   # Opened and read, but failed document validation.
	FUTURE_VERSION,    # Valid document from a newer build; must never be touched.
}

## How the last _load_from_path() attempt ended (see FileLoadOutcome).
var _last_file_outcome: FileLoadOutcome = FileLoadOutcome.OK

# =============================================================================
# PUBLIC PROPERTIES
# =============================================================================

var power_turned_on: bool:
	get:
		return _world_data.power_turned_on
	set(value):
		if _world_data.power_turned_on != value:
			_world_data.set_power_turned_on(value)
			power_turned_on_changed.emit(value)
			save_game()

var current_objective_text: String:
	get:
		return _story_data.current_objective_text
	set(value):
		if _story_data.current_objective_text != value:
			_story_data.set_current_objective_text(value)
			objective_changed.emit(value)
			save_game()

## Tracks which objective text already had its announcement cutscene shown.
## Written by ObjectiveUI via mark_objective_cutscene_seen() — don't set this
## by hand elsewhere. Persisted so the announcement never replays across
## sessions; cleared by reset_progress() so New Game replays it.
var objective_cutscene_seen_text: String:
	get:
		return _story_data.objective_cutscene_seen_text
	set(value):
		if _story_data.objective_cutscene_seen_text != value:
			_story_data.set_objective_cutscene_seen_text(value)
			save_game()

## Direct position assignments preserve the existing deferred-save behavior:
## changed values become a saved location and dirty the coordinated snapshot.
var player_position: Vector2:
	get:
		return _player_data.position
	set(value):
		if _player_data.position != value:
			_player_data.set_position(value)

var player_name: String:
	get:
		return _player_data.player_name
	set(value):
		if _player_data.player_name != value:
			_player_data.set_player_name(value)
			player_name_changed.emit(value)
			save_game()

var is_secret_route: bool:
	get:
		return _story_data.is_secret_route
	set(value):
		if _story_data.is_secret_route != value:
			_story_data.set_is_secret_route(value)
			secret_route_changed.emit(value)
			save_game()

## The id of the environment/zone the player is currently in (e.g.
## "environment_a", "environment_b"). A Camera2D controller should key off
## this to decide which limits to apply and persist.
var current_zone_id: String:
	get:
		return _player_data.current_zone_id
	set(value):
		if _player_data.current_zone_id != value:
			_player_data.set_current_zone(value)
			zone_changed.emit(value)
			save_game()

## Stable logical id of the environment the saved location belongs to
## (e.g. "home"), added in save version 10 (approved "Policy A"). Read-only
## by design: writes go through set_active_environment() or
## set_player_location_in_environment() so the identity always changes
## together with its coordinated save. Legacy saves acquire "home" only
## through the v10 migration.
var current_environment_id: String:
	get:
		return _player_data.current_environment_id

# =============================================================================
# LIFECYCLE
# =============================================================================

func _connect_data_modules() -> void:
	if not _player_data.changed.is_connected(_mark_dirty):
		_player_data.changed.connect(_mark_dirty)
	if not _story_data.changed.is_connected(_mark_dirty):
		_story_data.changed.connect(_mark_dirty)
	if not _world_data.changed.is_connected(_mark_dirty):
		_world_data.changed.connect(_mark_dirty)

func _ready() -> void:
	_connect_data_modules()
	_autosave_timer = Timer.new()
	_autosave_timer.wait_time = autosave_interval_sec
	_autosave_timer.autostart = true
	_autosave_timer.timeout.connect(_on_autosave_timeout)
	add_child(_autosave_timer)

	load_game()

## Advances the gameplay clock (save v12). Physics time is used deliberately:
## it advances exactly while the game world does — it stops with the paused
## tree (this node is pausable; the explicit check keeps that true even if
## the node's process mode is ever changed), starts and stops with the
## gameplay session, and matches the world simulation if Engine.time_scale
## is ever used. One tick adds one physics frame of gameplay time; the
## `changed` notification marks the coordinated snapshot dirty, so disk
## writes stay governed by the autosave batching / explicit saves.
func _physics_process(delta: float) -> void:
	if not _gameplay_session_active:
		return
	if get_tree().paused:
		return
	_player_data.add_gameplay_time(delta)
	_advance_world_time(delta)


func _advance_world_time(delta: float) -> void:
	if delta <= 0.0:
		return
	_world_time_fractional_milliseconds += (
		delta * float(WorldClockRules.FICTIONAL_MILLISECONDS_PER_REAL_SECOND)
	)
	var whole_milliseconds: int = int(floor(_world_time_fractional_milliseconds))
	if whole_milliseconds <= 0:
		return
	_world_time_fractional_milliseconds -= float(whole_milliseconds)
	_runtime_world_time_milliseconds = mini(
		_runtime_world_time_milliseconds + whole_milliseconds, WorldClockRules.MAX_SAVED_TIME
	)
	world_time_changed.emit(_runtime_world_time_milliseconds)

	# Fictional minutes pass every four real seconds. This is only an in-memory
	# dirty-state update; periodic writes remain owned by the five-second
	# autosave, while explicit and session-end saves flush the latest remainder.
	if (
		_runtime_world_time_milliseconds - _world_data.world_time_milliseconds
		>= WORLD_DATA_SYNC_INTERVAL_MILLISECONDS
	):
		_sync_world_time_to_data()


func _sync_world_time_to_data() -> void:
	_world_data.set_world_time_milliseconds(_runtime_world_time_milliseconds)


func adjust_debug_world_time(offset_milliseconds: int) -> void:
	if not OS.is_debug_build() or not _gameplay_session_active or get_tree().paused:
		return
	var adjusted := clampi(
		_runtime_world_time_milliseconds + offset_milliseconds, 0, WorldClockRules.MAX_SAVED_TIME
	)
	if adjusted == _runtime_world_time_milliseconds:
		return
	_runtime_world_time_milliseconds = adjusted
	_world_time_fractional_milliseconds = 0.0
	world_time_changed.emit(adjusted)
	_sync_world_time_to_data()


func _restore_runtime_world_time_from_data() -> void:
	_runtime_world_time_milliseconds = _world_data.world_time_milliseconds
	_world_time_fractional_milliseconds = 0.0
	world_time_changed.emit(_runtime_world_time_milliseconds)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# application/run/auto_accept_quit is disabled, so the window
		# manager's close request arrives here instead of quitting
		# automatically. While a session is active the gameplay clock keeps
		# marking the snapshot dirty every tick, so pending gameplay time is
		# covered by the flush inside request_quit(); when nothing is dirty,
		# the last durable save already contains the current value.
		request_quit()

func _on_autosave_timeout() -> void:
	# A blocked write (newer-version save, or protected unreadable files) is a
	# persistent condition, not a transient disk error: retrying it on every
	# tick would only spam logs and signals, so its autosave attempts are
	# skipped (SAV-1). Ordinary I/O failures keep their existing retry cadence.
	if _dirty and not is_saving_blocked():
		save_game()

func _mark_dirty() -> void:
	_dirty = true


# =============================================================================
# PERSISTENCE STATUS (read-only) + GUARDED QUIT  (SAV-1 / SAV-2)
# =============================================================================

## True while saving is refused because a write would either downgrade a save
## created by a newer game version, or overwrite save files that could not be
## read or safely archived. Read-only for UI scripts; only this script sets it.
func is_saving_blocked() -> bool:
	return _future_save_writes_blocked or _protect_unreadable_saves_write_block


## True specifically when writing is blocked because the existing save belongs
## to a newer game version (SAV-1 C). The save is preserved, never modified.
func is_save_blocked_by_newer_version() -> bool:
	return _future_save_writes_blocked


## Reason of the most recent failed save attempt, or "" while saving is
## healthy. Used by the persistence-feedback UI.
func get_last_save_failure_reason() -> String:
	return _last_save_failure_reason


## One-shot notice describing the most recent load outcome, for UI that
## appears after the load already happened (the boot-time load precedes the
## Main Menu). Empty when there is nothing to report. The wording lives here
## so every UI surface shows the same, correct message.
func get_load_notice() -> Dictionary:
	match _load_outcome:
		LoadOutcome.RECOVERED_BACKUP:
			return {
				"title": "BACKUP SAVE RECOVERED",
				"message": "The latest save could not be read, so an earlier backup was recovered. Some recent progress may be missing.",
			}
		LoadOutcome.FAILED_INVALID_ARCHIVED:
			return {
				"title": "OLD SAVE FILES ARCHIVED",
				"message": "The previous save files could not be read. They were archived for safekeeping under user://save_archive/ and a new game profile has been started.",
			}
		_:
			return {}


## Guarded quit request (SAV-1 D / SAV-2): the single entry point for
## intentional application shutdown — the window-manager close request and the
## Main Menu Quit button both use it. Flushes pending progress when the
## snapshot is dirty and quits on success. When the final save fails (or
## writing is blocked), the application is NOT quit silently: the
## SaveStatusUI prompt explains the situation and offers retry /
## exit-without-saving / cancel while the app is still available. Exiting
## without saving performs no write at all, so the last valid primary and
## backup files are preserved. Returns true when the quit proceeds now.
## Flush pending gameplay changes without rotating a clean primary over its backup.
func save_if_dirty() -> bool:
	_sync_world_time_to_data()
	return not _dirty or save_game()


func request_quit() -> bool:
	if _quit_prompt_active:
		# A choice is already on screen; a second close request must not
		# start a recursive close loop.
		return false
	if save_if_dirty():
		get_tree().quit()
		return true
	_present_quit_choice()
	return false


## Shows the quit-failure prompt (or quits without writing when even the
## prompt cannot exist — the application must never become impossible to
## close).
func _present_quit_choice() -> void:
	var ui: CanvasLayer = _ensure_status_ui()
	if ui == null:
		push_error(
			"GameState: save-status UI is unavailable; quitting without a final save so the application can still be closed."
		)
		_on_quit_prompt_exit_without_saving()
		return
	_quit_prompt_active = true
	ui.call(&"show_quit_prompt", get_last_save_failure_reason(), is_saving_blocked())


func _on_quit_prompt_retry_requested() -> void:
	if not _quit_prompt_active:
		return
	if save_game():
		_quit_prompt_active = false
		get_tree().quit()
		return
	if _status_ui != null:
		_status_ui.call(&"update_quit_prompt_failure", get_last_save_failure_reason())


func _on_quit_prompt_exit_without_saving() -> void:
	# No write happens on this path: SAVE_PATH and BACKUP_PATH stay exactly as
	# they are, so the last valid files survive an unsaved quit.
	_quit_prompt_active = false
	_exit_without_saving = true
	get_tree().quit()


func _on_quit_prompt_cancelled() -> void:
	if not _quit_prompt_active:
		return
	_quit_prompt_active = false


## Lazily creates the single persistence-feedback UI. Returns null (with a
## loud error) when the scene cannot be instantiated, so callers degrade
## safely instead of crashing.
func _ensure_status_ui() -> CanvasLayer:
	if _status_ui != null and is_instance_valid(_status_ui):
		return _status_ui
	if SAVE_STATUS_UI_SCENE == null:
		push_error("GameState: the save-status UI scene is not available.")
		return null

	var instance: Node = SAVE_STATUS_UI_SCENE.instantiate()
	if instance == null:
		push_error("GameState: failed to instantiate the save-status UI scene.")
		return null
	var ui: CanvasLayer = instance as CanvasLayer
	if ui == null:
		push_error("GameState: the save-status UI scene root is not a CanvasLayer.")
		instance.free()
		return null

	add_child(ui)
	ui.connect(&"quit_prompt_retry_requested", _on_quit_prompt_retry_requested)
	ui.connect(&"quit_prompt_exit_without_saving", _on_quit_prompt_exit_without_saving)
	ui.connect(&"quit_prompt_cancelled", _on_quit_prompt_cancelled)
	_status_ui = ui
	return ui


## Single failure-report path: records the reason for the status API/UI, keeps
## the diagnostic log line, ensures the feedback UI exists, and notifies
## listeners. Never triggers another save attempt itself.
func _emit_save_failed(reason: String) -> void:
	_last_save_failure_reason = reason
	push_error("GameState: " + reason)
	_ensure_status_ui()
	save_failed.emit(reason)


## Reason for the current blocked-write state, shown to the player verbatim.
func _blocked_save_reason() -> String:
	if _future_save_writes_blocked:
		return "Saving is blocked because the existing save belongs to a newer game version."
	return "Saving is disabled to protect save files that could not be read or safely archived."

# =============================================================================
# PUBLIC METHODS
# =============================================================================

func set_objective_text(text: String) -> void:
	current_objective_text = text

## --- Objective announcement ("cutscene") bookkeeping ------------------------
## ObjectiveUI calls these. The contract:
##   - has_seen_objective_cutscene(text) == true  => the cinematic title card
##     has already played for this objective in this save, so the UI shows a
##     quiet reminder instead of the big card.
##   - mark_objective_cutscene_seen(text) is called the moment the card
##     STARTS playing (not when it ends), so quitting mid-announcement can
##     never cause a replay on the next launch.
## The marker survives restarts (it's in the save file) and is cleared by
## reset_progress(), so a New Game replays every announcement.

func has_seen_objective_cutscene(text: String) -> bool:
	# An empty objective has no announcement, so it is never "seen".
	return text != "" and _story_data.objective_cutscene_seen_text == text

func mark_objective_cutscene_seen(text: String) -> void:
	if text == "":
		return
	# The setter only saves when the value actually changes.
	objective_cutscene_seen_text = text

# -----------------------------------------------------------------------------

func set_power_on(value: bool) -> void:
	power_turned_on = value

## Read whether the opening phone call has been answered in this save.
func has_answered_intro_phone_call() -> bool:
	return _story_data.intro_phone_call_done

## Persist the answered milestone once. The module change marks GameState dirty;
## save_game() then commits through the existing atomic save coordinator.
func mark_intro_phone_call_done() -> bool:
	if _story_data.intro_phone_call_done:
		return true
	_story_data.set_intro_phone_call_done(true)
	return save_game()

## Read whether the stranger-at-the-door conversation has been completed in
## this save (the save schema v11 milestone; committed only after the full
## cinematic conversation finishes normally).
func has_intro_door_conversation_done() -> bool:
	return _story_data.intro_door_conversation_done

## Persist the stranger-conversation milestone once, mirroring the opening
## phone milestone's contract: the module change marks GameState dirty and
## save_game() commits through the existing atomic save coordinator. A failed
## disk write is surfaced by GameState (save_failed / push_error) and leaves
## the dirty snapshot queued for the autosave retry.
func mark_intro_door_conversation_done() -> bool:
	if _story_data.intro_door_conversation_done:
		return true
	_story_data.set_intro_door_conversation_done(true)
	return save_game()

## Read whether the WHOLE opening phone conversation finished normally (save
## v12). Deliberately distinct from has_answered_intro_phone_call(): the
## answered milestone is committed when the player answers, while this fact
## is recorded only when the full call conversation reaches its normal end.
## The door-knock countdown keys off this condition — never off "answered".
func has_intro_phone_call_finished() -> bool:
	return _story_data.intro_phone_call_finished

## Persist the conversation-finished fact once, mirroring the answered
## milestone's contract: the module change marks GameState dirty and
## save_game() commits through the existing atomic save coordinator.
func mark_intro_phone_call_finished() -> bool:
	if _story_data.intro_phone_call_finished:
		return true
	_story_data.set_intro_phone_call_finished(true)
	return save_game()

## Read whether the stranger-door knock countdown is currently scheduled
## (save v12).
func has_intro_door_knock_scheduled() -> bool:
	return _story_data.has_intro_door_knock_schedule()

## The scheduled knock threshold, expressed in accumulated gameplay seconds
## (gameplay_time_seconds). Negative when no countdown is scheduled.
func get_intro_door_knock_at() -> float:
	return _story_data.intro_door_knock_at_playtime

## Schedules the door knock at an absolute gameplay-clock second. The only
## caller is DoorKnockEvent, either when the full opening conversation
## finishes (the live scheduling point) or when it repairs a pending mission
## for a legacy save at load. Rejects a negative threshold; a no-change call
## commits nothing but still reports success.
func schedule_intro_door_knock(knock_at_playtime: float) -> bool:
	if knock_at_playtime < 0.0:
		push_error(
			"GameState: schedule_intro_door_knock called with a negative threshold (%f); refusing." % knock_at_playtime
		)
		return false
	if not _story_data.set_intro_door_knock_at_playtime(knock_at_playtime):
		return true
	return save_game()

## Read whether the knock has already become active (save v12).
func has_intro_door_knock_triggered() -> bool:
	return _story_data.intro_door_knock_triggered

## Persist the "knock is active" fact once. Kept independent from the
## scheduled threshold: once true it survives a reload even when the stored
## threshold is already in the past, so an already-knocking door never
## returns to a fresh countdown.
func mark_intro_door_knock_triggered() -> bool:
	if _story_data.intro_door_knock_triggered:
		return true
	_story_data.set_intro_door_knock_triggered(true)
	return save_game()

## Use this for explicit position saving (e.g. entering a new area, teleporting,
## or any moment where you want the position committed to disk immediately).
func set_player_position(pos: Vector2) -> void:
	var position_changed: bool = _player_data.position != pos
	_player_data.set_position(pos)
	if position_changed:
		player_position_changed.emit(pos)
	save_game()

## Position and zone are one logical location change and are saved once.
func set_player_location(pos: Vector2, zone_id: String) -> bool:
	var position_changed: bool = _player_data.position != pos
	var zone_changed_value: bool = _player_data.current_zone_id != zone_id
	_player_data.set_location(pos, zone_id)

	if position_changed:
		player_position_changed.emit(pos)
	if zone_changed_value:
		zone_changed.emit(zone_id)

	return save_game()

## Position, zone and environment identity are one logical location snapshot:
## updated together in the module and persisted by a single save. This is the
## commit point for cross-environment arrival; local teleports keep using
## set_player_location(), which preserves the stored environment identity.
## Returns false (changing nothing) when the environment id is empty.
func set_player_location_in_environment(pos: Vector2, zone_id: String, environment_id: String) -> bool:
	if environment_id.is_empty():
		push_error("GameState: set_player_location_in_environment called with an empty environment id; refusing to record an unidentified location.")
		return false

	var position_changed: bool = _player_data.position != pos
	var zone_changed_value: bool = _player_data.current_zone_id != zone_id

	_player_data.set_location_in_environment(pos, zone_id, environment_id)

	# Emitted only after the module committed all three fields, so synchronous
	# listeners reading position/zone/environment never observe a mixed state.
	if position_changed:
		player_position_changed.emit(pos)
	if zone_changed_value:
		zone_changed.emit(zone_id)

	return save_game()

## Records the environment identity for the active session. Marks the
## coordinated snapshot dirty (autosave / app-close flush) but does NOT force
## an immediate disk write; the location snapshot is committed separately by
## set_player_location_in_environment(). Returns true when the value changed.
## Rejects an empty id: an empty identity means "no environment committed
## yet" and must never be written as an active selection.
func set_active_environment(environment_id: String) -> bool:
	if environment_id.is_empty():
		push_error("GameState: set_active_environment called with an empty environment id.")
		return false
	return _player_data.set_current_environment_id(environment_id)

## Frequent position updates only dirty the state; autosave/app-close flushes.
func update_player_position(pos: Vector2) -> void:
	if _player_data.position != pos:
		_player_data.set_position(pos)

func has_saved_player_position() -> bool:
	return _player_data.position_saved

func set_player_name(value: String) -> void:
	player_name = value

## Legacy convenience setter for zone-only changes.
func set_current_zone(zone_id: String) -> void:
	current_zone_id = zone_id

## Marks whether an active gameplay session is running (see the gameplay
## clock above). GameRoot — the gameplay-session owner — calls this; while it
## is true and the tree is not paused, gameplay time advances. Emits
## gameplay_session_changed only when the value actually changes, so
## listeners (e.g. AudioManager's exterior ambience) can treat the signal as
## a session boundary.
func set_gameplay_session_active(active: bool) -> void:
	if _gameplay_session_active == active:
		return
	_gameplay_session_active = active
	if not active:
		_sync_world_time_to_data()
		# GameRoot stops the session while transitioning back to the Main Menu.
		# Flush a sub-minute remainder that was not yet picked up by autosave.
		# A preceding guarded quit save leaves _dirty false, so this does not
		# create a duplicate write during normal application shutdown.
		if _dirty and not is_saving_blocked():
			save_game()
	gameplay_session_changed.emit(active)


## True while a GameRoot gameplay session is active — the same authoritative
## flag that gates the gameplay clock (read-only; GameRoot drives it).
## Sessions are the only place "the player" exists, so location-driven
## systems (e.g. the exterior ambience) combine this with current_zone_id.
func is_gameplay_session_active() -> bool:
	return _gameplay_session_active

func has_progress() -> bool:
	return (
		_world_data.power_turned_on
		or _story_data.current_objective_text != ""
		or _story_data.intro_phone_call_done
		or _player_data.position_saved
		or _player_data.player_name != ""
		or _story_data.is_secret_route
		or _player_data.current_zone_id != ""
	)

## Resets every persistent module and commits the fresh state through the
## existing atomic save. Returns whether the reset was actually persisted
## (SAV-4): a failed write keeps the snapshot dirty so the autosave retry can
## still commit the player's New Game intent, is surfaced through save_failed
## and the persistence-feedback UI, and must never be presented as a
## successfully persisted reset. Signal ordering is unchanged — the save runs
## first, then the reset signals fire.
func reset_progress() -> bool:
	# Each module resets only its own persistent values. Inventory reset is
	# included even while that module intentionally owns no items yet.
	_player_data.reset_to_defaults()
	_inventory_data.reset_to_defaults()
	_story_data.reset_to_defaults()
	_world_data.reset_to_defaults()
	_restore_runtime_world_time_from_data()

	# The wipe MUST become durable: mark the snapshot dirty so a failed write
	# stays queued for the autosave retry instead of silently dropping the
	# only record of the player's New Game intent. save_game() clears the
	# dirty flag itself when the write succeeds.
	_dirty = true

	var persisted: bool = save_game()

	power_turned_on_changed.emit(false)
	objective_changed.emit("")
	# Do not emit position/zone signals on reset: that would teleport/snap
	# active listeners. Reset name/secret notifications remain compatible.
	player_name_changed.emit("")
	secret_route_changed.emit(false)
	return persisted

# =============================================================================
# SAVE / LOAD
# =============================================================================

func _build_save_dict() -> Dictionary:
	return {
		"version": CURRENT_SAVE_VERSION,
		"player_data": _player_data.to_save_data(),
		"inventory_data": _inventory_data.to_save_data(),
		"story_data": _story_data.to_save_data(),
		"world_data": _world_data.to_save_data(),
	}

## Writes the current state to disk atomically:
##   1. Serialize to JSON (human-readable, stable across engine versions).
##   2. Write to a .tmp file and close it, guaranteeing the bytes are flushed.
##   3. Re-open the staged .tmp file, parse it back and verify it is a valid
##      current-version document with the expected structure (SAV-5 read-back)
##      — this happens BEFORE the backup is rotated, so a staged file that
##      cannot be proven good never affects the existing primary or backup.
##   4. Copy whatever is CURRENTLY at SAVE_PATH to BACKUP_PATH (if it exists) —
##      this happens BEFORE we touch SAVE_PATH, so a failure here never
##      destroys a good save.
##   5. Rename tmp -> SAVE_PATH. Rename replaces the destination file in a
##      single filesystem operation, so SAVE_PATH is NEVER briefly missing —
##      it is either the old contents or the new contents, never neither.
## No path in this function ever deletes SAVE_PATH directly.
func save_game() -> bool:
	# GameRoot ends its session during teardown and may request another flush.
	if _exit_without_saving:
		return false
	# Save snapshots must include the exact current runtime value even if the
	# regular coarse WorldData synchronization has not reached its next minute.
	_sync_world_time_to_data()
	if is_saving_blocked():
		# A blocked write is a persistent condition, not a transient disk
		# error. Report it once per block — repeated attempts (autosave-
		# adjacent calls, several explicit saves) must not spam the log or
		# signal listeners (SAV-1). The autosave timer skips blocked saves.
		if not _blocked_save_logged:
			_blocked_save_logged = true
			_emit_save_failed(_blocked_save_reason())
		return false
	if _saving:
		return false
	_saving = true

	var save_data: Dictionary = _build_save_dict()
	var json_text: String = JSON.stringify(save_data, "\t")

	var tmp_path: String = SAVE_PATH + ".tmp"
	var tmp_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		var reason: String = "Failed to open temp save file (%s)" % error_string(FileAccess.get_open_error())
		_emit_save_failed(reason)
		_saving = false
		return false

	tmp_file.store_string(json_text)
	tmp_file.flush()
	var write_error: Error = tmp_file.get_error()
	tmp_file.close()
	if write_error != OK:
		var reason: String = "Failed while writing temp save file (%s)" % error_string(write_error)
		_emit_save_failed(reason)
		DirAccess.remove_absolute(tmp_path)
		_saving = false
		return false

	# Read-back validation (SAV-5): re-open the staged temp file and prove the
	# bytes now on disk parse back as a valid current-version document with
	# the expected section structure BEFORE the backup rotation touches the
	# current primary. Shares the same parser as load validation, so the check
	# cannot drift from what load_game() accepts, and it never applies parsed
	# data to live game state.
	var staged_data: Dictionary = _read_staged_save(tmp_path)
	if (
		staged_data.is_empty()
		or _last_loaded_version != CURRENT_SAVE_VERSION
		or not _has_required_sections(staged_data)
	):
		var reason: String = "Staged save failed read-back validation; the existing save was left untouched."
		_emit_save_failed(reason)
		DirAccess.remove_absolute(tmp_path)
		_saving = false
		return false

	# Back up whatever is currently the live save BEFORE we overwrite it.
	# If this fails, we abort before touching SAVE_PATH, so the existing
	# save is left completely untouched.
	# During backup recovery the current primary is known corrupt (or absent).
	# Preserve the valid backup until the recovered snapshot has replaced the
	# primary successfully; never rotate the corrupt file over the good backup.
	if FileAccess.file_exists(SAVE_PATH) and not _preserve_backup_during_recovery:
		var copy_err: Error = DirAccess.copy_absolute(SAVE_PATH, BACKUP_PATH)
		if copy_err != OK:
			var reason: String = "Failed to back up existing save (%s)" % error_string(copy_err)
			_emit_save_failed(reason)
			# Clean up the tmp file so it doesn't linger; SAVE_PATH is untouched.
			DirAccess.remove_absolute(tmp_path)
			_saving = false
			return false

	# Atomic swap: tmp -> SAVE_PATH. SAVE_PATH is never in a missing state.
	var rename_err: Error = DirAccess.rename_absolute(tmp_path, SAVE_PATH)
	if rename_err != OK:
		var reason: String = "Failed to finalize save (%s)" % error_string(rename_err)
		_emit_save_failed(reason)
		# Clean up the tmp file so it doesn't linger.
		DirAccess.remove_absolute(tmp_path)
		_saving = false
		return false

	_dirty = false
	_last_save_failure_reason = ""
	_preserve_backup_during_recovery = false
	save_succeeded.emit()
	_saving = false
	return true

## Loads game state from disk. Tries SAVE_PATH first; if it is missing,
## unreadable, or fails validation, falls back to BACKUP_PATH before giving
## up and starting fresh. Emits loaded_from_backup if the fallback was used,
## and load_failed if no source could be loaded.
##
## Preservation policy when NO source loads (SAV-3): every existing file's
## failure is classified (see FileLoadOutcome). Content-invalid files are
## archived under SAVE_ARCHIVE_DIR before a fresh profile may write; files
## that merely could not be read are never archived — writing is disabled so
## they cannot be overwritten. A future-version document is never touched and
## writes stay blocked. In every case the in-memory session falls back to
## safe defaults; only write permission differs.
func load_game() -> void:
	_future_save_writes_blocked = false
	_protect_unreadable_saves_write_block = false
	_blocked_save_logged = false
	_dirty = false  # Clear any pending dirty state before loading
	_load_outcome = LoadOutcome.OK

	if not FileAccess.file_exists(SAVE_PATH):
		# No primary save. Only try the backup if it actually exists —
		# a fresh install has neither, which is not an error.
		if not FileAccess.file_exists(BACKUP_PATH):
			# Fresh start, no error needed.
			_apply_defaults()
			call_deferred("_emit_loaded_signals")
			return

		if _load_from_path(BACKUP_PATH):
			# Keep the valid backup intact while writing recovered data.
			_preserve_backup_during_recovery = true
			_load_outcome = LoadOutcome.RECOVERED_BACKUP
			call_deferred("_emit_loaded_signals")
			call_deferred("_emit_loaded_from_backup")
			_migrate_if_needed(_last_loaded_version, true)
			return

		var backup_outcome: FileLoadOutcome = _last_file_outcome
		if backup_outcome == FileLoadOutcome.FUTURE_VERSION:
			_fail_load_future("Backup")
			_apply_defaults()
			call_deferred("_emit_loaded_signals")
			return

		push_error("GameState: Backup exists but failed to load (%s)." % _file_outcome_name(backup_outcome))
		_handle_no_loadable_source([_unusable_entry(BACKUP_PATH, "Backup", backup_outcome)])
		return

	# Primary save exists
	if _load_from_path(SAVE_PATH):
		_preserve_backup_during_recovery = false
		call_deferred("_emit_loaded_signals")
		_migrate_if_needed(_last_loaded_version)
		return

	var primary_outcome: FileLoadOutcome = _last_file_outcome

	# A future primary must never be replaced by an older backup or defaults.
	if primary_outcome == FileLoadOutcome.FUTURE_VERSION:
		_fail_load_future("Primary")
		_apply_defaults()
		call_deferred("_emit_loaded_signals")
		return

	# Primary save exists but failed to load/validate. Try the backup.
	push_error("GameState: Primary save failed to load (%s); attempting backup." % _file_outcome_name(primary_outcome))

	if FileAccess.file_exists(BACKUP_PATH):
		if _load_from_path(BACKUP_PATH):
			# Do not rotate the known-corrupt primary over this valid backup.
			_preserve_backup_during_recovery = true
			_load_outcome = LoadOutcome.RECOVERED_BACKUP
			call_deferred("_emit_loaded_signals")
			call_deferred("_emit_loaded_from_backup")
			_migrate_if_needed(_last_loaded_version, true)
			return

		var backup_outcome: FileLoadOutcome = _last_file_outcome
		if backup_outcome == FileLoadOutcome.FUTURE_VERSION:
			_fail_load_future("Backup")
			_apply_defaults()
			call_deferred("_emit_loaded_signals")
			return

		push_error("GameState: Backup save also unavailable (%s)." % _file_outcome_name(backup_outcome))
		_handle_no_loadable_source([
			_unusable_entry(SAVE_PATH, "Primary", primary_outcome),
			_unusable_entry(BACKUP_PATH, "Backup", backup_outcome),
		])
		return

	push_error("GameState: Backup save does not exist.")
	_handle_no_loadable_source([_unusable_entry(SAVE_PATH, "Primary", primary_outcome)])

## Set by _load_from_path() to the "version" field of whatever save was
## just successfully loaded, so _migrate_if_needed() knows what it's
## migrating from without threading an extra parameter through every call.
var _last_loaded_version: int = CURRENT_SAVE_VERSION

## Attempts to read + parse + validate a save file at the given path and,
## if successful, apply it to the backing fields. Returns true on success.
## On failure, _last_file_outcome classifies HOW it failed (access error /
## invalid content / future version) for the caller's recovery and
## preservation policy. Does NOT emit signals or run migration.
func _load_from_path(path: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_last_file_outcome = FileLoadOutcome.ACCESS_ERROR
		push_error("GameState: Failed to open '%s' (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false

	var text: String = file.get_as_text()
	file.close()

	var data: Dictionary = _parse_save_document(text, path)
	if data.is_empty():
		return false

	_apply_data(data)
	return true


## Parses and structurally validates a save document's raw JSON text WITHOUT
## applying it to game state. Returns the document on success ({} on failure)
## and records the classification + version in _last_file_outcome /
## _last_loaded_version. Shared by load validation and the post-write
## read-back check (SAV-5), so the two can never drift apart; it never
## mutates gameplay data.
func _parse_save_document(text: String, context: String) -> Dictionary:
	_last_loaded_version = CURRENT_SAVE_VERSION

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		_last_file_outcome = FileLoadOutcome.INVALID_CONTENT
		push_error("GameState: '%s' is not valid JSON / not a Dictionary." % context)
		return {}

	var data: Dictionary = parsed
	if not data.has("version"):
		_last_file_outcome = FileLoadOutcome.INVALID_CONTENT
		push_error("GameState: '%s' is missing a version field; treating as corrupt." % context)
		return {}

	# Validate version is numeric
	var version_raw: Variant = data["version"]
	if not (version_raw is int or version_raw is float):
		_last_file_outcome = FileLoadOutcome.INVALID_CONTENT
		push_error("GameState: '%s' version field is not numeric (found %s)." % [context, type_string(typeof(version_raw))])
		return {}

	var numeric_version: float = float(version_raw)
	var integer_version: int = int(numeric_version)
	if numeric_version != float(integer_version):
		_last_file_outcome = FileLoadOutcome.INVALID_CONTENT
		push_error("GameState: '%s' version field must be an integer." % context)
		return {}
	_last_loaded_version = integer_version

	# Reject future versions to avoid silent data loss from newer saves
	if _last_loaded_version > CURRENT_SAVE_VERSION:
		_last_file_outcome = FileLoadOutcome.FUTURE_VERSION
		push_error("GameState: Save version %d is newer than supported version %d; refusing to load." % [_last_loaded_version, CURRENT_SAVE_VERSION])
		return {}

	_last_file_outcome = FileLoadOutcome.OK
	return data


## Reads the just-staged temp save back from disk and parses it with the same
## structural validation load_game() uses (SAV-5). Returns {} when the staged
## file cannot be re-opened or does not parse as a save document. Never
## applies parsed data to live game state.
func _read_staged_save(tmp_path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if file == null:
		push_error("GameState: staged save could not be re-opened for validation (%s)." % error_string(FileAccess.get_open_error()))
		return {}
	var text: String = file.get_as_text()
	file.close()
	return _parse_save_document(text, tmp_path)


## True when a parsed save document contains every module section this build
## writes. Used only for the staged-file read-back (SAV-5); load validation
## deliberately keeps its tolerant per-module defaulting behavior.
func _has_required_sections(data: Dictionary) -> bool:
	return (
		data.has("player_data")
		and data.has("inventory_data")
		and data.has("story_data")
		and data.has("world_data")
	)


## One existing-but-unusable save file, as consumed by the preservation policy.
func _unusable_entry(path: String, origin: String, outcome: FileLoadOutcome) -> Dictionary:
	return {"path": path, "origin": origin, "outcome": outcome}


## Human-readable classification for log lines.
func _file_outcome_name(outcome: FileLoadOutcome) -> String:
	match outcome:
		FileLoadOutcome.MISSING:
			return "missing"
		FileLoadOutcome.ACCESS_ERROR:
			return "could not be opened (access error)"
		FileLoadOutcome.INVALID_CONTENT:
			return "invalid contents"
		FileLoadOutcome.FUTURE_VERSION:
			return "newer save version"
		_:
			return "ok"


## No loadable source: a save that only a newer build can read must never be
## downgraded, replaced, or archived; writes stay blocked (SAV-1 / SAV-3).
func _fail_load_future(origin: String) -> void:
	_future_save_writes_blocked = true
	_load_outcome = LoadOutcome.FAILED_FUTURE_VERSION
	push_error("GameState: %s save uses unsupported future version %d; refusing fallback/downgrade, writes are blocked." % [origin, _last_loaded_version])
	_ensure_status_ui()
	load_failed.emit("%s save belongs to a newer game version; saving is blocked." % origin)


## No loadable source and at least one existing file could not be read (or an
## archival attempt failed): the files are preserved untouched and writes are
## disabled until a later load can re-evaluate them safely (SAV-3).
func _fail_load_protect(message: String) -> void:
	_protect_unreadable_saves_write_block = true
	_load_outcome = LoadOutcome.FAILED_UNREADABLE_PROTECTED
	push_error("GameState: " + message)
	_ensure_status_ui()
	load_failed.emit(message)


## Runs when no loadable save source remains. Applies the preservation policy
## (SAV-3) to every existing unusable file, then falls back to safe defaults:
##   - files that merely could not be READ are never archived — an access
##     error, lock, or permission problem does not prove corrupt contents —
##     and writing is disabled so they cannot be overwritten;
##   - files whose contents genuinely failed validation are archived under
##     SAVE_ARCHIVE_DIR with unique names BEFORE any fresh write may happen;
##     when even one archival fails, writing is disabled instead of running a
##     fresh writable profile over the remaining originals;
##   - a future-version document is never archived or replaced (callers
##     normally intercept it first; kept here as a defensive backstop).
func _handle_no_loadable_source(unusable_files: Array) -> void:
	for entry: Dictionary in unusable_files:
		if entry["outcome"] == FileLoadOutcome.FUTURE_VERSION:
			_fail_load_future(String(entry["origin"]))
			_apply_defaults()
			call_deferred("_emit_loaded_signals")
			return

	for entry: Dictionary in unusable_files:
		if entry["outcome"] == FileLoadOutcome.ACCESS_ERROR:
			_fail_load_protect(
				"A save file could not be read (access/lock error). It was left untouched and saving is disabled to protect it."
			)
			_apply_defaults()
			call_deferred("_emit_loaded_signals")
			return

	var invalid_present: bool = false
	for entry: Dictionary in unusable_files:
		if entry["outcome"] == FileLoadOutcome.INVALID_CONTENT:
			invalid_present = true
			break
	if not invalid_present:
		# Only missing files (e.g. removed between the existence check and
		# the open attempt): nothing to preserve, nothing to report.
		_apply_defaults()
		call_deferred("_emit_loaded_signals")
		return

	# Genuinely invalid contents: preserve every existing unusable file before
	# a fresh profile may write anything.
	var archive_failed: bool = false
	var archived_paths: PackedStringArray = PackedStringArray()
	for entry: Dictionary in unusable_files:
		if entry["outcome"] != FileLoadOutcome.INVALID_CONTENT:
			continue
		var archived: String = _archive_unusable_save(String(entry["path"]))
		if archived.is_empty():
			archive_failed = true
		else:
			archived_paths.append(archived)

	if archive_failed:
		_fail_load_protect(
			"Unreadable save files could not all be archived; they were left untouched and saving is disabled so they cannot be overwritten."
		)
		_apply_defaults()
		call_deferred("_emit_loaded_signals")
		return

	_load_outcome = LoadOutcome.FAILED_INVALID_ARCHIVED
	push_error("GameState: no save source was loadable; unusable files archived: %s" % ", ".join(archived_paths))
	_ensure_status_ui()
	load_failed.emit("The save files were unreadable and have been archived; a fresh profile has been started.")
	_apply_defaults()
	call_deferred("_emit_loaded_signals")


## Moves one unusable (content-invalid) save file into SAVE_ARCHIVE_DIR under
## a unique name that can never silently overwrite an earlier archive. Returns
## the archived user:// path on success; "" on failure, with the original file
## left exactly where it was.
func _archive_unusable_save(path: String) -> String:
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(SAVE_ARCHIVE_DIR)
	)
	if dir_err != OK:
		push_error("GameState: could not create the save archive directory (%s)." % error_string(dir_err))
		return ""

	var timestamp: String = Time.get_datetime_string_from_system(false, false).replace(":", "-")
	var base_name: String = path.get_file()
	var archive_path: String = SAVE_ARCHIVE_DIR.path_join("%s--%s.corrupt" % [base_name, timestamp])
	var suffix: int = 1
	while FileAccess.file_exists(archive_path):
		archive_path = SAVE_ARCHIVE_DIR.path_join(
			"%s--%s-%d.corrupt" % [base_name, timestamp, suffix]
		)
		suffix += 1

	var move_err: Error = DirAccess.rename_absolute(path, archive_path)
	if move_err != OK:
		push_error("GameState: failed to archive '%s' (%s)." % [path, error_string(move_err)])
		return ""

	# Verify the archival actually succeeded before permitting any fresh write
	# at the original location.
	if not FileAccess.file_exists(archive_path) or FileAccess.file_exists(path):
		push_error("GameState: archiving '%s' could not be verified." % path)
		return ""
	return archive_path

## Dispatches either the grouped v8 schema or a legacy flat save. Modules
## validate their own fields; a malformed/missing module becomes safe defaults.
func _apply_data(data: Dictionary) -> void:
	var player_save: Dictionary = {}
	var inventory_save: Dictionary = {}
	var story_save: Dictionary = {}
	var world_save: Dictionary = {}

	if _last_loaded_version >= 8:
		var player_section: Variant = data.get("player_data", {})
		var inventory_section: Variant = data.get("inventory_data", {})
		var story_section: Variant = data.get("story_data", {})
		var world_section: Variant = data.get("world_data", {})
		if player_section is Dictionary:
			player_save = player_section
		if inventory_section is Dictionary:
			inventory_save = inventory_section
		if story_section is Dictionary:
			story_save = story_section
		if world_section is Dictionary:
			world_save = world_section
	else:
		# v7 and earlier stored the same values at the document root.
		player_save = {
			"player_position": data.get("player_position", null),
			"player_position_saved": data.get("player_position_saved", false),
			"player_name": data.get("player_name", ""),
			"current_zone_id": data.get("current_zone_id", ""),
		}
		story_save = {
			"current_objective_text": data.get("current_objective_text", ""),
			"objective_cutscene_seen_text": data.get("objective_cutscene_seen_text", ""),
			"is_secret_route": data.get("is_secret_route", false),
			"intro_phone_call_done": data.get("intro_phone_call_done", false),
			"intro_door_conversation_done": data.get("intro_door_conversation_done", false),
		}
		world_save = {"power_turned_on": data.get("power_turned_on", false)}

	_player_data.load_from_data(player_save)
	_inventory_data.load_from_data(inventory_save)
	_story_data.load_from_data(story_save)
	_world_data.load_from_data(world_save)
	_restore_runtime_world_time_from_data()


func _apply_defaults() -> void:
	_player_data.reset_to_defaults()
	_inventory_data.reset_to_defaults()
	_story_data.reset_to_defaults()
	_world_data.reset_to_defaults()
	_restore_runtime_world_time_from_data()

## Runs legacy transformations and upgrades flat or old grouped documents to
## the current grouped schema. Version 9 adds the opening-phone milestone;
## older grouped/flat saves safely default it to false. Version 10 adds the
## environment identity (approved "Policy A"): every supported legacy save
## (<= v9) acquires "home" here — the only place that mapping ever happens.
## Version 11 adds the stranger-door conversation milestone; every supported
## legacy save (<= v10) safely defaults it to false inside
## StoryData.load_from_data, so no backfill step is required here. Version 12
## adds the accumulated gameplay clock (PlayerData.gameplay_time_seconds)
## and the stranger-door mission's persistent timing/state
## (StoryData.intro_phone_call_finished / intro_door_knock_at_playtime /
## intro_door_knock_triggered); every supported legacy save (<= v11)
## safely defaults these inside the modules (0.0 / false / not-scheduled /
## false), and the compatible continuation of a legacy pending door mission
## is reconstructed by DoorKnockEvent at load (documented there and in the
## GameData README). Backup recovery forces a primary rewrite even when the
## recovered backup already uses the current schema.
func _migrate_if_needed(from_version: int, force_save: bool = false) -> void:
	# A schema upgrade must preserve a snapshot that GameRoot cannot restore.
	if from_version >= 10:
		var identity := _player_data.current_environment_id
		if identity.is_empty() and _player_data.position_saved:
			return
		if not identity.is_empty() and not preload("res://scripts/Environments/EnvironmentScenes.gd").PATHS.has(identity):
			return
	if from_version > CURRENT_SAVE_VERSION:
		return
	if from_version == CURRENT_SAVE_VERSION and not force_save:
		return

	if from_version < CURRENT_SAVE_VERSION:
		print("GameState: Migrating save from version %d to %d." % [from_version, CURRENT_SAVE_VERSION])

	# v6 introduced objective_cutscene_seen_text, but pre-v7 saves did not
	# persist it. Backfill the current objective as already announced.
	if from_version < 7:
		if (
			_story_data.current_objective_text != ""
			and _story_data.objective_cutscene_seen_text == ""
		):
			_story_data.set_objective_cutscene_seen_text(
				_story_data.current_objective_text
			)

	# v10 adds PlayerData.current_environment_id (Policy A). Legacy saves map
	# to "home" ONLY through this explicit, version-gated backfill: saves
	# <= v9 were always created in Home, the only environment that existed.
	if from_version < 10:
		if _player_data.current_environment_id.is_empty():
			_player_data.set_current_environment_id("home")

	# v7 and earlier saves are flat; v8+ saves are grouped. The next write
	# preserves their data in the current (v12) schema with the phone
	# milestones, the door-conversation milestone, the door-knock
	# timing/state and the environment identity handled as above.
	# force_save also rewrites a recovered primary without rotating its backup.
	save_game()

func _emit_loaded_signals() -> void:
	power_turned_on_changed.emit(_world_data.power_turned_on)
	objective_changed.emit(_story_data.current_objective_text)
	if _player_data.position_saved:
		player_position_changed.emit(_player_data.position)
	player_name_changed.emit(_player_data.player_name)
	secret_route_changed.emit(_story_data.is_secret_route)
	# Always emit zone_changed on load, including an empty zone ID.
	zone_changed.emit(_player_data.current_zone_id)

func _emit_loaded_from_backup() -> void:
	# Ensure the feedback UI exists before the signal: when this fires from
	# the boot-time load, no UI has subscribed yet, and the UI pulls the
	# recovery notice from get_load_notice() the moment it is created.
	_ensure_status_ui()
	loaded_from_backup.emit()

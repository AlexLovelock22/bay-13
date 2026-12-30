extends Node3D
## Puts the game together, and handles fullscreen. The game starts maximised (project.godot); F11 goes to fullscreen and back, and any of these keys can be changed (build/keys.gd).
## Esc opens the graphics settings (build/settings.gd). F3 swaps between the full part models and the slim ones, as the setting does. F1 hides everything that isn't the world itself.

var _asteroids: RCAsteroids
var _settings := RCSettings.new()
var _account := RCAccount.new()
var _friends := RCFriends.new(_account)
var _chat := RCChat.new(_account, _friends)
var _fps := RCFpsCounter.new()

func _ready() -> void:
	# Cheaper contact shading: looks the same here, and it's the slowest effect in the room.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	# The smoother way of reading the lightmap costs more, and this one is too fine for it to show.
	RenderingServer.lightmaps_set_bicubic_filter(false)
	_asteroids = RCAsteroids.new()
	add_child(_asteroids)
	add_child(RCAtmosphere.new())
	$WindowGlow.show() # only the reflection probe sees it (layer 11): puts the window's shine on the pad
	_account.name = "Account"
	add_child(_account) # before the lobby, which asks it who's signed in
	_friends.name = "Friends"
	add_child(_friends)
	_chat.name = "Chat"
	add_child(_chat)
	var lobby := RCLobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	var garage := RCGarageMenu.new()
	garage.name = "Garage"
	add_child(garage)
	add_child(RCChatBox.new(_chat, _friends)) # it hears the keys before the garage does
	var report := RCReport.new()
	report.name = "Report"
	add_child(report)
	var tutorial := RCTutorial.new()
	tutorial.name = "Tutorial"
	garage.open(true)
	add_child(tutorial) # it hears the keys before the garage and the bay do
	_account.arrived.connect(tutorial.meet)
	add_child(RCTips.new())
	add_child(RCLevelUp.new())
	var gate := RCGate.new()
	gate.name = "Gate"
	add_child(gate) # it hears the keys before all of those
	_account.can_swap = func() -> bool: return not $Drive.active
	_account.can_change = garage.can_swap
	_account.leaving.connect($Builder.keep)
	_account.arrived.connect(garage.was_swapped)
	_account.swapped.connect(garage.was_swapped)
	_account.refused.connect(func(why: String) -> void: $Builder._hud.say("The server wouldn't do that: %s" % why))
	_account.fetched.connect(func(both: String) -> void:
		garage.was_added_to()
		if both:
			$Builder._hud.say("%s was changed on another computer too, so you've got both" % both))
	_friends.invited_by.connect(func(named: String) -> void: $Builder._hud.say(RCKeys.fill("%s wants you in their platoon: {friends}" % named)))
	_friends.asked_by.connect(func(named: String) -> void: $Builder._hud.say("%s wants to be friends" % named))
	add_child(_fps)
	add_child(RCPadMenus.new()) # it hears the controller before the menus do
	add_child(_settings) # last, so it hears the keys first
	add_child(RCGamepad.new()) # but this only notes what's being used, and has to hear everything

func _exit_tree() -> void:
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or event is InputEventMouse and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if RCKeys.is_it(event, "hide"):
		var bare: bool = not $Builder.bare
		$Builder.set_bare(bare)
		$Drive.sights.visible = not bare
	elif RCKeys.is_it(event, "slim"):
		_settings.change("slim", not RCSettings.value("slim"))
	elif RCKeys.is_it(event, "fullscreen"):
		_settings.change("fullscreen", not RCSettings.value("fullscreen"))

func _process(_delta: float) -> void:
	_asteroids.visible = not $Drive.active and RCSettings.value("asteroids") # no need for them in the test area
	_asteroids.set_process(_asteroids.visible)
	_fps.show_it(RCSettings.value("fps") and not ($Garage.is_open() or $Builder._hud.inventory.is_open() or $Drive.client or $Lobby.is_open() or $Builder.bare))

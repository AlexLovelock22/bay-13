class_name RCWatch
extends Node
## Keeps a line open to the usual server while you aren't playing, so the BATTLE screen can show who's about (RCNews). It says nothing about
## you: only which version of the game this is. RCClient needs the line to itself, so this stops for as long as there's one of those.

signal changed ## There's news, or there's none any more.

const PATIENCE := 10.0 # seconds to get through
const AGAIN := 20.0 # seconds before trying again
const REFUSED := 300.0 # and if it won't have this version

var news: RCNews # null until there is some
var trying := true ## It hasn't got through yet, but hasn't given up either.
var on := false
var _address := ""
var _port := RCLink.PORT
var _finding := IP.RESOLVER_INVALID_ID
var _link: RCLink
var _peer: ENetMultiplayerPeer
var _time := 0.0 # seconds of trying, or until trying again
var _outdated := false

func _init(address: String) -> void:
	_address = address.strip_edges()
	if _address.count(":") == 1:
		_port = int(_address.get_slice(":", 1))
		_address = _address.get_slice(":", 0)

# The game's closing, and nothing can be taken out of the tree while it is.
func _exit_tree() -> void:
	on = false
	if _peer:
		_peer.close()
		_link.queue_free()

func start() -> void:
	if on:
		return
	on = true
	trying = true
	_look_up()
	changed.emit()

func stop() -> void:
	on = false
	news = null # it'd be old by the time this starts again
	_hang_up()

# In the background: looking a name up can take seconds.
func _look_up() -> void:
	_time = 0.0
	_finding = IP.resolve_hostname_queue_item(_address, IP.TYPE_IPV4)

func _hang_up() -> void:
	if _finding != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_finding)
		_finding = IP.RESOLVER_INVALID_ID
	if not _peer:
		return
	multiplayer.connected_to_server.disconnect(_on_connected)
	multiplayer.connection_failed.disconnect(_lose)
	multiplayer.server_disconnected.disconnect(_lose)
	_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_link.get_parent().remove_child(_link)
	_link.queue_free()
	_link = null

func _ring(number: String) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(number, _port) != OK:
		_peer = null
		_lose()
		return
	_link = RCLink.new()
	get_tree().root.add_child(_link)
	_link.news_heard.connect(_on_news)
	_link.refused.connect(func(_why: String) -> void: _outdated = true)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_lose, CONNECT_DEFERRED)
	multiplayer.server_disconnected.connect(_lose, CONNECT_DEFERRED)
	multiplayer.multiplayer_peer = _peer

func _on_connected() -> void:
	_peer.get_peer(1).set_timeout(0, RCLink.LOADING, RCLink.LOADING)
	_link.yard_watch.rpc_id(1, RCLink.VERSION)

func _on_news(numbers: PackedInt32Array) -> void:
	var said := RCNews.read(numbers)
	if said:
		news = said
		trying = false
		changed.emit()

func _lose() -> void:
	if not on or not trying and not news and not _peer: # it's known already
		return
	_hang_up()
	news = null
	trying = false
	_time = REFUSED if _outdated else AGAIN
	_outdated = false
	changed.emit()

func _process(delta: float) -> void:
	if not on or news:
		return
	if _finding != IP.RESOLVER_INVALID_ID:
		var how := IP.get_resolve_item_status(_finding)
		if how == IP.RESOLVER_STATUS_WAITING:
			return
		var number := IP.get_resolve_item_address(_finding) if how == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(_finding)
		_finding = IP.RESOLVER_INVALID_ID
		if number:
			_ring(number)
		else:
			_lose()
	elif _peer:
		_time += delta
		if _time > PATIENCE:
			_lose()
	else:
		_time -= delta
		if _time <= 0.0:
			_look_up()

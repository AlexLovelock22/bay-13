class_name RCPlayer
extends RefCounted
## Who is playing. Everything that needs to know asks here and nowhere else, so that signing in some other way (Steam) only
## means changing this file. Until they sign in it's a number made up the first time the game runs, and whatever name they type.
## Nothing checks that, so it mustn't decide anything that's worth cheating for.
## Signing in (build/account.gd) gives them a folder for that account instead. Where they can sign in, they have to: till then there's nobody (is_nobody).

const FILE := "user://player.cfg"
const ACCOUNTS := "https://bay13-accounts.sconch.cc" # the live accounts service, which everyone has to sign in to. A server.cfg can say another. With "" nobody's asked to
const LOBBY := "user://multiplayer.cfg" # where the name was kept before there was this

static var _id := ""
static var _accounts := "?"
static var _named := ""
static var _signed := {} # accounts service -> [the folder of whoever's signed in to it, what proves it's them]. The development server's and the live one's are kept apart

## The same every time, and nobody else's. Fit for a file's name.
static func id() -> String:
	_load()
	return _signed[accounts()][0] if is_signed_in() else _id

## Where the accounts service is, or "" if there isn't one. What's sent to it could be read on the way if it isn't https, unless it's this computer.
static func accounts() -> String:
	if _accounts == "?":
		_accounts = str(RCLink.config().get_value("join", "accounts", ACCOUNTS)).rstrip("/")
		if _accounts and not _accounts.begins_with("https://") and not _accounts.begins_with("http://localhost:"):
			push_warning("The accounts service has to be https, so it isn't used: %s" % _accounts)
			_accounts = ""
	return _accounts

static func is_signed_in() -> bool:
	_load()
	return _signed.has(accounts())

## What proves to the service that it's them. Never show it or write it in a report. "" if they have to sign in again.
static func token() -> String:
	return _signed[accounts()][1] if is_signed_in() else ""

## There's somewhere to sign in to, and nobody has. Then there are no robots and nothing's theirs: whatever's kept on this computer is somebody's.
static func is_nobody() -> bool:
	return accounts() != "" and token() == ""

## What accounts of this service have their folders' names start with.
static func mark() -> String:
	return accounts().sha256_text().left(8)

static func sign_in(to_folder: String, with: String) -> void:
	_load()
	_signed[accounts()] = [to_folder, with]
	_save()

static func sign_out() -> void:
	_load()
	_signed.erase(accounts())
	_save()

static func named() -> String:
	_load()
	return _named

static func set_named(to: String) -> void:
	_load()
	if to != _named:
		_named = to
		_save()

## What's theirs is kept in here: user://players/<id>/
static func folder() -> String:
	return "user://players/%s/" % id()

static func _load() -> void:
	if _id:
		return
	var file := ConfigFile.new()
	file.load(FILE)
	var signed: Variant = file.get_value("player", "signed_in", {})
	if signed is Dictionary:
		for to: Variant in signed:
			if signed[to] is Array and signed[to].size() == 2 and str(signed[to][0]).is_valid_filename():
				_signed[str(to)] = [str(signed[to][0]), str(signed[to][1])]
	var before := ConfigFile.new()
	before.load(LOBBY)
	_id = str(file.get_value("player", "id", "")).validate_filename()
	_named = str(file.get_value("player", "name", before.get_value("multiplayer", "name", "Player")))
	if not _id:
		_id = "local-" + Crypto.new().generate_random_bytes(8).hex_encode()
		_save()

static func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "id", _id)
	file.set_value("player", "name", _named)
	file.set_value("player", "signed_in", _signed)
	if file.save(FILE) != OK:
		push_warning("Couldn't save who's playing")

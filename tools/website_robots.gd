extends SceneTree
## Writes down some robots, and every part there is, for the website's 3D (website/): where each model of each part goes, its colour, and what
## it costs. tools/make_website.py turns that and the models into what the pages load.
##   Godot --headless --path <this folder> --script res://tools/website_robots.gd -- <file to write>

const SAVED := { "starter": "res://robots/starter.json", "t1_smg_hover": "res://robots/t1_smg_hover.json", "t1_plasma_cruiser": "res://robots/t1_plasma_cruiser.json", "t1_plasma_hover": "res://robots/t1_plasma_hover.json" }
const BOTS := [["rail_wheels", 2], ["smg_legs", 3], ["healer_hover", 3], ["tesla_hover", 4], ["plasma_legs", 5], ["rail_wheels", 5]]

var _models := []
var _turns := []

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var robots := {}
	for named: String in SAVED:
		var design := RCDesign.new()
		design.from_data(JSON.parse_string(FileAccess.get_file_as_string(SAVED[named])).parts)
		robots[named] = _robot(design)
	for bot: Array in BOTS:
		robots["%s_t%d" % bot] = _robot(RCBotRobots.design(bot[0], bot[1]))
	var kinds := []
	for part: int in RCStash.TREE:
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.kind(part, tier)
			if RCTiers.exists(kind):
				var one := { kind = kind, part = part, tier = tier, name = RCTiers.named(kind), cpu = RCTiers.cpu(kind), mass = RCTiers.mass(kind), rank = RCTiers.rank(kind) / 10.0, tech = RCStash.tech_cost(kind), cores = RCStash.bolt_cost(kind),
					health = roundi(RCTiers.health(kind)), pieces = [] }
				for model: String in RCTiers.pieces(kind):
					var at := RCModels.rest(kind, model)
					one.pieces.append([_model(model), at.x, at.y, at.z])
				kinds.append(one)
	var paint := []
	for colour: Color in RCTiers.PAINT:
		paint.append([colour.r, colour.g, colour.b])
	# Where each part's models go, whichever way round it is, so the pages can draw robots people have built
	var places := {}
	for one: Dictionary in kinds:
		places[one.kind] = range(RCElectroplate.LEFT * (2 if one.part == RCGrid.Part.PLATE else 1)).map(func(rot: int) -> Array: return _pieces(RCGrid.Block.new(Vector3i.ZERO, one.kind, 0, rot)))
	var palette := RCGrid.PALETTE.map(func(colour: Color) -> Array: return [colour.r, colour.g, colour.b])
	var accented := RCStash.TREE.keys().filter(func(part: int) -> bool: return RCGrid.takes_accent(part))
	var arcs := { TeslaArcs = _list(RCModels.ARCS), Tesla4Arcs = _list(RCTiers.blade(RCTiers.kind(RCGrid.Part.TESLA, 4)).arcs), half = RCModels.ARC_HALF }
	var to := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	to.store_string(JSON.stringify({ models = _models, turns = _turns, robots = robots, kinds = kinds, paint = paint, places = places, palette = palette, accented = accented, arcs = arcs, marks = RCTiers.MARKS }))
	to.close()
	print("WEBSITE: %d robots, %d parts, %d models" % [robots.size(), kinds.size(), _models.size()])
	quit()

func _list(of: Array) -> Array:
	return of.map(func(v: Vector3) -> Array: return [v.x, v.y, v.z])

func _model(named: String) -> int:
	if not named in _models:
		_models.append(named)
	return _models.find(named)

func _turn(basis: Basis) -> int:
	var flat := [basis.x.x, basis.x.y, basis.x.z, basis.y.x, basis.y.y, basis.y.z, basis.z.x, basis.z.y, basis.z.z].map(func(v: float) -> float: return snappedf(v, 0.0001))
	if not flat in _turns:
		_turns.append(flat)
	return _turns.find(flat)

func _pieces(block: RCGrid.Block) -> Array:
	var at := RCGrid.model_transform(block)
	return RCModels.pieces_of(block).map(func(model: String) -> Array:
		var its := at.translated_local(RCModels.rest(block.kind, model))
		return [_model(model), _turn(its.basis), snappedf(its.origin.x, 0.001), snappedf(its.origin.y, 0.001), snappedf(its.origin.z, 0.001)])

func _robot(design: RCDesign) -> Dictionary:
	var parts := []
	for block: RCGrid.Block in design.blocks.values():
		var colour := block.paint()
		parts.append([block.kind, [block.cell.x, block.cell.y, block.cell.z], int(design.is_buried(block)), [colour.r, colour.g, colour.b].map(func(v: float) -> float: return snappedf(v, 0.001)), _pieces(block)])
	return { tier = design.tier(), rank = design.ranking() / 10.0 if design.has_method("ranking") else 0, cpu = design.cpu, parts = parts }

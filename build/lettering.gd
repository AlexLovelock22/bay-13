class_name RCLettering
extends RefCounted
## The game's font. It's apart from the menus (build/ui.gd) as the curtain the game opens with needs it: naming those there would load
## every script and model there is before anything's on the screen, which was three seconds of black. So nothing here can name them.

static var _fonts := {}

## Exo 2, by Natanael Gama and others (build/exo2_licence.txt). It has no widths of its own, and squeezing it leaves gaps between the letters,
## so asking for a narrower one only makes a difference if there's ever a font that has them.
static func font(weight := 600, width := 100) -> Font:
	var key := weight * 1000 + width
	if not _fonts.has(key):
		var made := FontVariation.new()
		made.base_font = preload("exo2.ttf") # with mipmaps on in its .import, which has Godot copy its picture before drawing with it. Otherwise letters go missing, now that drawing has its own thread
		var axes := TextServerManager.get_primary_interface()
		made.variation_opentype = { axes.name_to_tag("wght"): weight, axes.name_to_tag("wdth"): width }
		_fonts[key] = made
	return _fonts[key]

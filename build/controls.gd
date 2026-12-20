class_name RCControls
extends RefCounted
## What whoever is in charge of a robot wants it to do: a player at this computer, one somewhere else, or a program.
## Nothing else tells a robot what to do (build/arena.gd passes it on), so it doesn't matter who that is.

var throttle := 0.0 # these three from -1 to 1
var steer := 0.0
var climb := 0.0
var view := Transform3D() # where they're looking from, and which way: the guns aim at what's in the middle of it
var firing := false
var second := false # right click
var reload := false # these two are done once, then go back to false
var flip := false

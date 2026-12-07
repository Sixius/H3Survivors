extends SpellBase
## An instant beam, range long and area wide, that hits everything along it. It
## points at the nearest creature, or where the Hero faces if none is in range.
## Extra beams (count) fan out by spread degrees.


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "area", "range", "duration"]


# A creature within range to point at.
func has_target() -> bool:
	return SpatialGrid.nearest(hero.position, stat("range")) != null


# The beams, each hitting everything along it, with the beam's picture.
func fire() -> bool:
	var target := SpatialGrid.nearest(hero.position, stat("range"))
	var aim := hero.facing if target == null else target.body_center() - hero.position
	var count := int(stat("count"))
	for i in count:
		var angle := aim.angle() + deg_to_rad(stat("spread")) * (i - (count - 1) / 2.0)
		var end := hero.position + Vector2.from_angle(angle) * stat("range")
		for creature in SpatialGrid.along_line(hero.position, end, stat("area"), true):
			hit(creature)
		var beam := manager.flash(art("effect"), (hero.position + end) / 2.0,
				Vector2(stat("range"), stat("area") * JsonFile.feel("spells")["beam_width"]), stat("duration"), false, false)
		beam.turn_to(angle)
	play_cast_sound()
	return true

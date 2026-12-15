extends GutTest
## SpellEffect: a picture drawn at a slant turned to the way a shot flies.


func test_a_slanted_picture_points_the_way_it_flies_turned_little() -> void:
	var node := SpellEffect.new()
	add_child_autofree(node)
	var slant := deg_to_rad(33.5)
	for angle: float in [0.3, 0.9, 2.0, 2.9, -0.7, -1.6, -2.5]:
		node.turn_slanted(angle, slant)
		var sprite := node._sprite
		var drawn := Vector2(cos(slant) * (-1.0 if sprite.flip_h else 1.0),
				sin(slant) * (-1.0 if sprite.flip_v else 1.0)).rotated(sprite.rotation)
		assert_almost_eq(drawn.angle_to(Vector2.from_angle(angle)), 0.0, 0.001, "points at %s" % angle)
		assert_lt(absf(wrapf(sprite.rotation, -PI, PI)), PI / 2.0, "turned less than a quarter at %s" % angle)

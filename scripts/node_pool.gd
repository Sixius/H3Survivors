class_name NodePool
extends RefCounted
## Reuses instances of one scene. Call clear() before dropping the pool, so the
## idle nodes are freed.

var _scene: PackedScene
var _idle: Array[Node] = []
var _in_use := 0


## A pool of instances of scene, starting empty: instances are made as needed.
func _init(scene: PackedScene) -> void:
	_scene = scene


## An instance added under parent. It may have been used before.
func take(parent: Node) -> Node:
	var node: Node = _idle.pop_back() if not _idle.is_empty() else _scene.instantiate()
	assert(node.get_parent() == null, "NodePool: an idle %s was added elsewhere" % _scene.resource_path)
	parent.add_child(node)
	_in_use += 1
	return node


## Gives an instance back: it leaves the tree and waits to be taken again.
## The caller resets whatever state it needs on the next take().
func release(node: Node) -> void:
	# Debug builds only (assert is left out of exports): a node given back twice,
	# or to the wrong pool.
	assert(node.get_parent() != null, "NodePool: %s given back twice" % node.name)
	assert(node.scene_file_path == _scene.resource_path,
			UIText.t("NodePool: %s given back to the pool of %s") % [node.scene_file_path, _scene.resource_path])
	node.get_parent().remove_child(node)
	_idle.append(node)
	_in_use -= 1
	assert(_in_use >= 0, "NodePool: more given back than taken from %s" % _scene.resource_path)


## How many instances are out of the pool now.
func in_use() -> int:
	return _in_use


## How many instances wait in the pool.
func idle() -> int:
	return _idle.size()


## Frees the waiting instances. Those in use are their parents' to free.
func clear() -> void:
	for node in _idle:
		node.free()
	_idle.clear()

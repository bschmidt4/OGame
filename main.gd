extends Node
## Entry point. One project, three roles, picked by the arguments after "--":
##   --coordinator        world directory: accounts, alliances, region processes
##   --region RX RZ       one region server (the coordinator starts these)
##   (nothing)            the game client

func _ready() -> void:
	var a := Args.parse()
	if a.has("coordinator"):
		add_child(preload("res://server/coordinator.gd").new())
	elif a.has("region"):
		add_child(preload("res://server/region_server.gd").new())
	else:
		add_child(preload("res://client/game.gd").new())

class_name LivesModel
extends RefCounted
## Lives (pure logic, no scene). Running out of sparks costs one life; at 0 lives the run is over.

var lives := Config.LIVES_START
var lost := 0


## Spends a life. Returns true if the run goes on (a life was left to spend after this one), false at game over.
func lose() -> bool:
	lives = maxi(0, lives - 1)
	lost += 1
	return lives > 0


func add(n: int = 1) -> void:
	lives += n


func is_out() -> bool:
	return lives <= 0

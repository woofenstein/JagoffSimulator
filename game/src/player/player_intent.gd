class_name PlayerIntent
extends RefCounted
## What the player wants to do this physics tick. Real input or a test fills it in.

## x right, y forward, relative to the camera. Length at most 1; less is a part-tilted stick.
var move: Vector2 = Vector2.ZERO
## Degrees to turn the view this tick. x right, y up.
var look: Vector2 = Vector2.ZERO
var run: bool = false
var jump: bool = false
## `shove`, `punch` or `kick`; empty for none.
var attack: StringName = &""
var interact: bool = false

class_name DriveIntent
extends RefCounted
## What the driver wants this tick. Real input or a test fills it in.

## 0..1.
var throttle: float = 0.0
## 0..1. Also asks for reverse: see RaycastCar.
var brake: float = 0.0
## -1 (left) .. +1 (right).
var steer: float = 0.0
var handbrake: bool = false

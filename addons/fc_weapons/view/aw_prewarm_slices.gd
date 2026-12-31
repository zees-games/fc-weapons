extends RefCounted

## Four stages of [method AwViewModel.prewarm_step]: the sight fit and the sight hole's cut are one native call each; the hand
## reach's mesh walk and the magazine split are spread over frames at a few ms a call. Holds the jobs between calls; [method reset] drops them.
## No `class_name`: preloaded by path.

const HandReach := preload("aw_hand_reach.gd")
const MagCarve := preload("aw_mag_carve.gd")

## What one call spends on a sliced stage: the rest waits for the next frame.
const SLICE_USEC := 6000

var _reach_job: RefCounted
var _reach_begun := false
var _carve_job: RefCounted
var _carve_box := AABB()
var _carve_begun := false


func reset() -> void:
	_reach_job = null
	_reach_begun = false
	_carve_job = null
	_carve_box = AABB()
	_carve_begun = false


## The sight line's fit, in one native call.
func fit(view: AwViewModel, art: AwWeaponVisual) -> bool:
	view._fit_sight_line(art)
	return true


## The sight hole's cut and the sight's place, in one native call.
func cut(view: AwViewModel, art: AwWeaponVisual) -> bool:
	view._cut_sight(art)
	return true


## [method HandReach.measure]'s mesh walk; true once the spans are cached.
func reach(view: AwViewModel, art: AwWeaponVisual) -> bool:
	if not _reach_begun:
		_reach_begun = true
		_reach_job = HandReach.spans_job(art, view._weapon, view._holder)
	if _reach_job != null:
		if not _reach_job.step(SLICE_USEC):
			return false
		HandReach.spans_store(art, view._holder, _reach_job)
		_reach_job = null
	return true


## The magazine's split (MagCarve): the call that finds the box, then the split a slice a call, then the carve, which
## finds the split cached. True once the magazine is carved (or there is none).
func carve(view: AwViewModel, art: AwWeaponVisual) -> bool:
	if not _carve_begun:
		_carve_begun = true
		_carve_box = view._carve_magazine(art, true)
		if _carve_box.size == Vector3.ZERO:
			return true
		_carve_job = MagCarve.split_job(view._weapon, view._holder, Transform3D.IDENTITY, _carve_box, MagCarve.key_of(art.model_path, _carve_box), MagCarve.takes_whole(art.model_path))
		if _carve_job != null:
			return false
	if _carve_job != null:
		if not _carve_job.step(SLICE_USEC):
			return false
		MagCarve.split_store(_carve_job)
		_carve_job = null
	view._carve_at(art, _carve_box)
	return true

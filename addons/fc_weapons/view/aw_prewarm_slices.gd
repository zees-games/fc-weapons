extends RefCounted

## The four stages of [method AwViewModel.prewarm_step] that work a few milliseconds a call instead of in one frame:
## the sight line's own-sight sweep, the sight hole's cut, the hand reach's mesh walk and the magazine's split. Each runs the same work as
## the one-call stage, only spread over frames. Holds the jobs between calls; [method reset] drops them for the next weapon.
## No `class_name`: preloaded by path.

const SightFit := preload("aw_sight_fit.gd")
const HandReach := preload("aw_hand_reach.gd")
const MagCarve := preload("aw_mag_carve.gd")

## What one call spends on a sliced stage: the rest waits for the next frame.
const SLICE_USEC := 6000

var _cut_job: RefCounted
var _cut_cone: Dictionary = {}
var _cone_begun: Dictionary = {}
var _reach_job: RefCounted
var _reach_begun := false
var _fit_job: RefCounted
var _fit_begun := false
var _iron_job: RefCounted
var _iron_begun := false
var _carve_job: RefCounted
var _carve_box := AABB()
var _carve_begun := false


func reset() -> void:
	_cut_job = null
	_cut_cone = {}
	_cone_begun = {}
	_reach_job = null
	_reach_begun = false
	_fit_job = null
	_fit_begun = false
	_iron_job = null
	_iron_begun = false
	_carve_job = null
	_carve_box = AABB()
	_carve_begun = false


## The sight line's fit: the call that gathers the gun's faces, then the own-sight sweep a slice a call, then the built ring
## and post's measure a slice a call (`cl_sight_job`), then the fit, which reads both back. True once the line is fitted.
func fit(view: AwViewModel, art: AwWeaponVisual) -> bool:
	if not _fit_begun:
		_fit_begun = true
		_fit_job = SightFit.own_job(art, view._weapon, view._holder)
		if _fit_job != null:
			return false
	if _fit_job != null:
		if not _fit_job.step(SLICE_USEC):
			return false
		SightFit.own_store(_fit_job)
		_fit_job = null
	if not _iron_begun:
		_iron_begun = true
		_iron_job = SightFit.iron_job(art, view._weapon, view._holder)
		if _iron_job != null:
			return false
	if _iron_job != null:
		if not _iron_job.step(SLICE_USEC):
			return false
		SightFit.iron_store(art, view._weapon, view._holder, _iron_job)
		_iron_job = null
	view._fit_sight_line(art)
	return true


## The sight hole's cut: starts the cut on the first call, works [constant SLICE_USEC] on each; true once it is done
## and the sight placed.
func cut(view: AwViewModel, art: AwWeaponVisual) -> bool:
	if _cut_job == null:
		var roots := view._cut_roots()
		if _cone_begun.is_empty():
			_cone_begun = SightFit.cone_begin(art, view.ads_rules, roots, view._holder, view._aim_target(), view._sight_line)
		# The walk over the gun's faces that stops the hole short of a front post, a slice a call too.
		if _cone_begun.front != null and not _cone_begun.front.step(SLICE_USEC):
			return false
		_cut_cone = SightFit.cone_end(_cone_begun)
		_cone_begun = {}
		if _cut_cone.is_empty():
			view._place_sight(null)
			return true
		_cut_job = SightFit.begin(roots, view._holder, _cut_cone)
	if not _cut_job.step(SLICE_USEC):
		return false
	var red := SightFit.finish(art, view.ads_rules, _cut_cone, _cut_job)
	_cut_job = null
	view._place_sight(red)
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

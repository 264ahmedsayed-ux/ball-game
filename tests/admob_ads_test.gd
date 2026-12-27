extends SceneTree
## AdmobAds against the plugin's own mock ad (editor builds only): it loads, shows, rewards, reloads and survives a
## scene reload. The real SDK only runs on a phone. Run: Godot --headless --path . -s tests/admob_ads_test.gd
var failed := 0
var passed := 0
var results: Array = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _until(cond: Callable, seconds := 5.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame


func _new_ads() -> AdmobAds:
	var a := AdmobAds.new()
	a.finished.connect(func(earned: bool): results.append(earned))
	root.add_child(a)
	return a


func _run() -> void:
	_check(not AdmobAds.available(), "headless test runs never start ads by themselves")
	var ads := _new_ads()
	_check(not ads.is_ready(), "not ready before it loads")
	await _until(ads.is_ready)
	_check(ads.is_ready(), "an ad loads")
	var mock: Node = RewardedAd._plugin

	ads.show_ad()
	_check(not ads.is_ready(), "not offered while showing")
	mock.on_rewarded_ad_dismissed_full_screen_content.emit(AdmobAds._ad._uid)
	await _until(func(): return results.size() == 1)
	_check(results == [false], "closed early: no reward")
	await _until(ads.is_ready)
	_check(ads.is_ready(), "the next ad loads by itself")

	ads.show_ad()
	mock.on_rewarded_ad_user_earned_reward.emit(AdmobAds._ad._uid, {"amount": 1, "type": "life"})
	mock.on_rewarded_ad_dismissed_full_screen_content.emit(AdmobAds._ad._uid)
	await _until(func(): return results.size() == 2)
	_check(results == [false, true], "watched: reward")

	await _until(ads.is_ready)
	ads.show_ad()
	var uid: int = AdmobAds._ad._uid
	mock.on_rewarded_ad_dismissed_full_screen_content.emit(uid)
	await process_frame
	mock.on_rewarded_ad_user_earned_reward.emit(uid, {"amount": 1, "type": "life"})
	await _until(func(): return results.size() == 3)
	_check(results == [false, true, true], "a reward that arrives just after closing still counts")

	await _until(ads.is_ready)
	ads.queue_free()
	await process_frame
	ads = _new_ads()   # TRY AGAIN reloads the scene
	_check(ads.is_ready(), "a loaded ad survives TRY AGAIN")
	ads.show_ad()
	mock.on_rewarded_ad_failed_to_show_full_screen_content.emit(AdmobAds._ad._uid, {"code": 0, "domain": "", "message": "x", "cause": {}})
	await _until(func(): return results.size() == 4)
	_check(results.size() == 4 and results[-1] == false, "failing to show gives no reward and returns")

	await _until(ads.break_ad_ready)
	_check(ads.break_ad_ready(), "a full-screen ad loads")
	var closed := [0]
	ads.break_ad_closed.connect(func(): closed[0] += 1)
	ads.show_break_ad()
	InterstitialAd._plugin.on_interstitial_ad_dismissed_full_screen_content.emit(AdmobAds._break_ad._uid)
	await _until(func(): return closed[0] == 1)
	await _until(ads.break_ad_ready)
	_check(closed[0] == 1 and ads.break_ad_ready(), "it closes once and the next one loads")
	ads.queue_free()
	await process_frame
	print("ADMOB_ADS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)

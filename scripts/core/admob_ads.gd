class_name AdmobAds
extends RewardedAds
## The real ads (Poing Studios AdMob plugin). Asks for ad consent first where the law requires it (Google's
## own form), then keeps one ad of each kind loaded. TRY AGAIN reloads the scene, so the ad and its state are static: they belong
## to the app, not to one run, and `_node` is whichever scene is alive now.

const RETRY_SECONDS := 60.0
const MAX_AGE_MS := 55 * 60 * 1000   # Google drops a loaded ad after an hour
const LATE_REWARD_SECONDS := 0.5     # the reward can arrive just after the ad closes

static var _node: AdmobAds
static var _ad: RewardedAd
static var _loaded_at := 0
static var _break_ad: InterstitialAd
static var _break_loaded_at := 0
static var _break_loading := false
static var _break_showing := false
static var _asking := false        # the consent check is running
static var _initialized := false
static var _loading := false
static var _showing := false
static var _earned := false


## Phones only, plus the plugin's mock ad when you play from the Godot editor.
static func available() -> bool:
	return OS.get_name() == "Android" or (OS.has_feature("editor") and DisplayServer.get_name() != "headless")


func _ready() -> void:
	_node = self
	_showing = false
	_break_showing = false
	if _initialized:
		_load()
		_load_break()
	else:
		_ask_consent()


func is_ready() -> bool:
	if _ad != null and Time.get_ticks_msec() - _loaded_at > MAX_AGE_MS:
		_drop_ad()
		_load()
	return _ad != null and not _showing


func show_ad() -> void:
	if not is_ready():
		finished.emit(false)
		return
	_showing = true
	_earned = false
	MobileAds.set_app_muted(GameSettings.muted)
	_ad.full_screen_content_callback.on_ad_dismissed_full_screen_content = AdmobAds._on_closed
	_ad.full_screen_content_callback.on_ad_failed_to_show_full_screen_content = func(_e: AdError): AdmobAds._on_closed()
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = func(_item: RewardedItem): AdmobAds._earned = true
	_ad.show(listener)


func break_ad_ready() -> bool:
	if _break_ad != null and Time.get_ticks_msec() - _break_loaded_at > MAX_AGE_MS:
		_drop_break()
		_load_break()
	return _break_ad != null and not _break_showing


func show_break_ad() -> void:
	if not break_ad_ready():
		break_ad_closed.emit()
		return
	_break_showing = true
	MobileAds.set_app_muted(GameSettings.muted)
	_break_ad.full_screen_content_callback.on_ad_dismissed_full_screen_content = AdmobAds._on_break_closed
	_break_ad.full_screen_content_callback.on_ad_failed_to_show_full_screen_content = func(_e: AdError): AdmobAds._on_break_closed()
	_break_ad.show()


## Where consent is required the player must be able to change it later (SETTINGS -> AD PRIVACY).
func has_privacy_options() -> bool:
	return UserMessagingPlatform.consent_information.get_privacy_options_requirement_status() \
		== ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED


func show_privacy_options() -> void:
	UserMessagingPlatform.show_privacy_options_form()


static func _on_closed() -> void:
	if not _showing:
		return
	if not _earned:
		await _node.get_tree().create_timer(LATE_REWARD_SECONDS).timeout
	_showing = false
	_drop_ad()
	_load()
	if is_instance_valid(_node):
		_node.finished.emit(_earned)


static func _on_break_closed() -> void:
	if not _break_showing:
		return
	_break_showing = false
	_drop_break()
	_load_break()
	if is_instance_valid(_node):
		_node.break_ad_closed.emit()


static func _drop_break() -> void:
	if _break_ad != null:
		_break_ad.destroy()
		_break_ad = null


static func _drop_ad() -> void:
	if _ad != null:
		_ad.destroy()
		_ad = null


# ---------------------------------------------------------------- consent, then load

static func _ask_consent() -> void:
	if OS.get_name() != "Android":
		_node._attach_mock.call_deferred()
		_initialize()   # the editor mock has no consent form
		return
	if _asking:
		return
	_asking = true
	UserMessagingPlatform.consent_information.update(ConsentRequestParameters.new(), AdmobAds._on_consent_info,
		func(_e: FormError): AdmobAds._consent_done())


## The plugin creates its mock ad before the scene tree exists, so it is never added and its countdown stands still.
func _attach_mock() -> void:
	for mock: Variant in [RewardedAd._plugin, InterstitialAd._plugin]:
		if mock is Node and mock.get_parent() == null:
			get_tree().root.add_child(mock)


static func _on_consent_info() -> void:
	var info := UserMessagingPlatform.consent_information
	if info.get_consent_status() != ConsentInformation.ConsentStatus.REQUIRED or not info.get_is_consent_form_available():
		_consent_done()
		return
	UserMessagingPlatform.load_consent_form(
		func(form: ConsentForm): form.show(func(_e: FormError): AdmobAds._consent_done()),
		func(_e: FormError): AdmobAds._consent_done())


## No answer (offline, or the form failed) = no ads now; the next run asks again.
static func _consent_done() -> void:
	_asking = false
	var status := UserMessagingPlatform.consent_information.get_consent_status()
	if status == ConsentInformation.ConsentStatus.OBTAINED or status == ConsentInformation.ConsentStatus.NOT_REQUIRED:
		_initialize()


static func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	MobileAds.initialize()
	_load()
	_load_break()


static func _load() -> void:
	if _loading or _ad != null:
		return
	_loading = true
	var cb := RewardedAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: RewardedAd):
		AdmobAds._loading = false
		AdmobAds._ad = ad
		AdmobAds._loaded_at = Time.get_ticks_msec()
		AdmobAds._notify_ready()
	cb.on_ad_failed_to_load = func(e: LoadAdError):
		AdmobAds._loading = false
		print("Rewarded ad not loaded: ", e.message)
		AdmobAds._retry_later()
	RewardedAdLoader.new().load(unit_id(), AdRequest.new(), cb)


static func _load_break() -> void:
	if _break_loading or _break_ad != null or break_unit_id() == "":
		return
	_break_loading = true
	var cb := InterstitialAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: InterstitialAd):
		AdmobAds._break_loading = false
		AdmobAds._break_ad = ad
		AdmobAds._break_loaded_at = Time.get_ticks_msec()
	cb.on_ad_failed_to_load = func(e: LoadAdError):
		AdmobAds._break_loading = false
		print("Full-screen ad not loaded: ", e.message)
		AdmobAds._retry_later()
	InterstitialAdLoader.new().load(break_unit_id(), AdRequest.new(), cb)


static func _notify_ready() -> void:
	if is_instance_valid(_node):
		_node.ready_changed.emit()


static func _retry_later() -> void:
	if is_instance_valid(_node) and _node.is_inside_tree():
		_node.get_tree().create_timer(RETRY_SECONDS).timeout.connect(func():
			AdmobAds._load()
			AdmobAds._load_break())

class_name RewardedAds
extends Node
## The ads: a reward ad the player may choose at game over (go on with the run), and a full-screen "break" ad when
## a finished game is left (TRY AGAIN / MAIN MENU). This base class is the "no ads" version (desktop, or no AdMob plugin
## installed): nothing is ever ready, so the game shows no ads. AdmobAds overrides the functions;
## tests use a fake one.

## Google's public test unit: always use it while developing (clicking your own live ads can get AdMob suspended).
const TEST_UNIT := "ca-app-pub-3940256099942544/5224354917"
## AdMob: app "glass rush" (Android), ad unit "game_over_extra_life", reward 1 life. Release builds only.
const LIVE_UNIT := "ca-app-pub-9167820304887293/8086486805"

## Full-screen (interstitial) ad: Google's test unit, and the live one ("game_end_fullscreen"), release builds only.
const TEST_BREAK_UNIT := "ca-app-pub-3940256099942544/1033173712"
const LIVE_BREAK_UNIT := "ca-app-pub-9167820304887293/4433027306"

signal break_ad_closed          # the full-screen ad closed (or failed to show)
signal ready_changed            # an ad finished loading, or the loaded one is gone
signal finished(earned: bool)   # the ad closed (or failed to show); earned = watched to the end


static func unit_id() -> String:
	return TEST_UNIT if OS.is_debug_build() else LIVE_UNIT


static func break_unit_id() -> String:
	return TEST_BREAK_UNIT if OS.is_debug_build() else LIVE_BREAK_UNIT


func is_ready() -> bool:
	return false


## Shows the loaded ad. Always answers with exactly one `finished`.
func show_ad() -> void:
	finished.emit(false)


func break_ad_ready() -> bool:
	return false


## Shows the full-screen ad. Always answers with exactly one `break_ad_closed`.
func show_break_ad() -> void:
	break_ad_closed.emit()


## True where the player must be able to change their ad consent (shows AD PRIVACY in the settings).
func has_privacy_options() -> bool:
	return false


func show_privacy_options() -> void:
	pass

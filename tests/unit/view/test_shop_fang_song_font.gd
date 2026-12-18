extends TestCase

## 商店区域仿宋字体：SystemFont 族名与回退、轻加粗 FontVariation、
## 金币牌/宝箱候选卡同字体（宝箱浮层外壳保持传入的楷体）、1366 小屏适配。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopViewScript := preload("res://scripts/shop/shop_view.gd")
const ShopViewLayoutScript := preload("res://scripts/shop/shop_view_layout.gd")
const ShopSlot := preload("res://scripts/shop/shop_slot_view.gd")
const GoldPurseView := preload("res://scripts/shop/gold_purse_view.gd")
const ChestReward := preload("res://scripts/ui/chest_reward_view.gd")


func test_fang_song_font_uses_system_family_and_fallbacks() -> void:
	var font: SystemFont = LobbyTheme.make_fang_song_font()
	assert_eq(font.font_names[0], "FangSong", "primary family is FangSong")
	assert_true(font.font_names.has("仿宋"), "Chinese family alias included")
	for fallback in ["STKaiti", "KaiTi", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"]:
		assert_true(font.font_names.has(fallback), "fallback %s kept" % fallback)
	assert_eq(font.font_weight, 500, "keeps the existing weight parameter")
	assert_true(font.allow_system_fallback, "keeps system fallback enabled")
	var kai: SystemFont = LobbyTheme.make_font()
	assert_eq(kai.font_names[0], "KaiTi", "other UI still uses the KaiTi helper untouched")


func test_embolden_is_positive_and_lighter_than_old_kaiti_value() -> void:
	assert_gt(LobbyTheme.FANG_SONG_EMBOLDEN, 0.0, "shop text stays emboldened")
	assert_ge(LobbyTheme.FANG_SONG_EMBOLDEN, 0.5, "embolden inside tuned range")
	assert_le(LobbyTheme.FANG_SONG_EMBOLDEN, 0.65, "embolden inside tuned range")
	assert_lt(LobbyTheme.FANG_SONG_EMBOLDEN, 0.75, "lighter than the previous 0.75 embolden")
	assert_almost_eq(
		ShopSlot.BOLD_EMBOLDEN,
		LobbyTheme.FANG_SONG_EMBOLDEN,
		0.0001,
		"slot cards share the same embolden constant"
	)
	var variation: FontVariation = LobbyTheme.make_emboldened_font(LobbyTheme.make_fang_song_font())
	assert_almost_eq(
		variation.variation_embolden,
		LobbyTheme.FANG_SONG_EMBOLDEN,
		0.0001,
		"helper applies the shared embolden"
	)
	assert_true(variation.base_font is SystemFont, "helper wraps the SystemFont base")


func test_shop_panel_header_controls_and_slots_use_fang_song() -> void:
	var view = _fang_song_shop_view(Vector2(1600, 1000), 1040.0)
	assert_true(view._font is SystemFont, "shop base font stays a SystemFont")
	assert_eq(view._font.font_names[0], "FangSong", "shop base font is FangSong")
	_assert_fang_song_bold(view._header._title.get_theme_font("font"), "header title")
	_assert_fang_song_bold(view._header._seal_label.get_theme_font("font"), "header seal")
	_assert_fang_song_bold(view._upgrade_button.get_theme_font("font"), "upgrade button")
	_assert_fang_song_bold(view._refresh_button.get_theme_font("font"), "refresh button")
	_assert_fang_song_bold(view._lock_button.get_theme_font("font"), "lock button")
	_assert_fang_song_bold(view._upgrade_cost.get_theme_font("font"), "upgrade cost")
	_assert_fang_song_bold(view._refresh_cost.get_theme_font("font"), "refresh cost")
	_assert_fang_song_bold(view._level_caption.get_theme_font("font"), "level caption")
	_assert_fang_song_bold(view._level_value.get_theme_font("font"), "level value")
	assert_eq(view._slots.size(), 5, "five slots built")
	for i in view._slots.size():
		var slot = view._slots[i]
		_assert_fang_song_bold(slot._name_label.get_theme_font("font"), "slot %d name" % i)
		_assert_fang_song_bold(slot._sub_label.get_theme_font("font"), "slot %d subtitle" % i)
		_assert_fang_song_bold(slot._disc_label.get_theme_font("font"), "slot %d disc" % i)
		_assert_fang_song_bold(slot._index_label.get_theme_font("font"), "slot %d index" % i)
	view.free()


func test_gold_purse_uses_fang_song_label_fonts() -> void:
	var purse = GoldPurseView.new()
	purse._font = LobbyTheme.make_fang_song_font()
	purse._bold_font = LobbyTheme.make_emboldened_font(purse._font)
	purse._build()
	assert_eq(purse._font.font_names[0], "FangSong", "gold purse base font is FangSong")
	_assert_fang_song_bold(purse._seal_label.get_theme_font("font"), "gold seal")
	_assert_fang_song_bold(purse._value.get_theme_font("font"), "gold value")
	_assert_fang_song_bold(purse._cap_label.get_theme_font("font"), "gold cap")
	purse.set_gold(100, 100)
	assert_eq(purse._value.text, "100", "gold value text still updates")
	purse.free()


func test_chest_candidate_cards_use_fang_song_while_shell_keeps_passed_font() -> void:
	var view = ChestReward.new()
	view.setup(LobbyTheme.make_font())
	view.layout_for(Vector2(1600, 1000), 1.0)
	view.show_choices(2, ["ink_blade", "ink_dragon"], {
		"ink_blade": {
			"id": "ink_blade", "rarity": 1, "name_key": "piece.ink_blade.name", "faction": "ink_court",
		},
		"ink_dragon": {
			"id": "ink_dragon", "rarity": 2, "name_key": "piece.ink_dragon.name", "faction": "ink_court",
		},
	})
	var title_font := _base_system_font(view._title.get_theme_font("font"))
	assert_true(title_font != null, "chest overlay title keeps a system font")
	if title_font != null:
		assert_eq(title_font.font_names[0], "KaiTi", "chest overlay shell keeps the passed KaiTi font")
	for i in 2:
		var card = view._cards[i]
		_assert_fang_song_bold(card._name_label.get_theme_font("font"), "chest card %d name" % i)
		_assert_fang_song_bold(card._sub_label.get_theme_font("font"), "chest card %d subtitle" % i)
	view.free()


func test_1366_lock_button_and_mirrored_slots_fit_with_fang_song() -> void:
	var view = _fang_song_shop_view(Vector2(1366, 768), 809.13)
	assert_almost_eq(float(view._ui), 0.768, 0.001, "small-screen ui")
	var button = view._lock_button
	for state_text in ["锁 定", "已 锁 定", "不 可 锁 定"]:
		if state_text == "已 锁 定":
			view.set_locked(true)
		elif state_text == "不 可 锁 定":
			view.set_locked(false)
			view.set_lock_enabled(false)
		else:
			view.set_lock_enabled(true)
			view.set_locked(false)
		var metrics: Dictionary = button.lock_metrics()
		assert_true(bool(metrics["fits"]), "%s text + lock icon fits with FangSong at 1366x768" % state_text)
		assert_almost_eq(float(metrics["center_offset"]), 0.0, 0.01, "%s group stays centered" % state_text)

	var rect_size := Vector2(254.976, 63.744)
	var ui := 0.768
	for mirrored in [false, true]:
		var slot = ShopSlot.new()
		slot.setup(1 if mirrored else 0, LobbyTheme.make_fang_song_font())
		slot.set_banner_mirror(mirrored)
		slot.set_piece_full(
			"墨 渊 龙 将",
			"稀有度 五 · 1 星",
			"3 金",
			"货",
			{"id": "dummy", "rarity": 5},
			Color("#3f493f")
		)
		slot.layout_for(rect_size, ui)
		var name_font: Font = slot._name_label.get_theme_font("font")
		var sub_font: Font = slot._sub_label.get_theme_font("font")
		var name_fs: int = int(slot._name_label.get_theme_font_size("font_size"))
		var sub_fs: int = int(slot._sub_label.get_theme_font_size("font_size"))
		var name_w: float = name_font.get_string_size("墨 渊 龙 将", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var sub_w: float = sub_font.get_string_size("稀有度 五 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		assert_le(name_w, slot._name_label.size.x + 0.01, "FangSong name fits 1366 slot (mirror=%s)" % str(mirrored))
		assert_le(sub_w, slot._sub_label.size.x + 0.01, "FangSong subtitle fits 1366 slot (mirror=%s)" % str(mirrored))
		slot.free()
	view.free()


func _fang_song_shop_view(screen_size: Vector2, left_x: float):
	var view = ShopViewScript.new()
	view._font = LobbyTheme.make_fang_song_font()
	view._build()
	var layout = ShopViewLayoutScript.new()
	layout.setup(view)
	layout.layout_for(screen_size, left_x)
	return view


func _base_system_font(font: Font) -> SystemFont:
	var current: Font = font
	if current is FontVariation:
		current = (current as FontVariation).base_font
	return current as SystemFont


func _assert_fang_song_bold(font: Font, label: String) -> void:
	assert_true(font is FontVariation, "%s uses a FontVariation for embolden" % label)
	if font is FontVariation:
		assert_almost_eq(
			(font as FontVariation).variation_embolden,
			LobbyTheme.FANG_SONG_EMBOLDEN,
			0.0001,
			"%s embolden matches the shared value" % label
		)
	var base := _base_system_font(font)
	assert_true(base != null, "%s wraps a SystemFont" % label)
	if base != null:
		assert_eq(base.font_names[0], "FangSong", "%s base family is FangSong" % label)

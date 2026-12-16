extends TestCase

## 棋子中央插画资源：visual.token 优先、回退 visual.icon；缺失/非法路径回退矢量（返回 null）。
## 只测表现层的路径解析、缓存与真实资源加载，不涉及规则。

const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const MONKEY_TOKEN := "res://assets/art/pieces/zoo/monkey_king/token.png"
const MISSING_ICON := "res://assets/art/pieces/ink_court/ink_blade/icon.png"


func test_token_path_prefers_token_over_icon() -> void:
	var piece := {
		"visual": {"token": MONKEY_TOKEN, "icon": MISSING_ICON},
	}
	assert_eq(PieceArtAssets.token_path(piece), MONKEY_TOKEN, "visual.token wins")


func test_token_path_falls_back_to_icon() -> void:
	var piece := {"visual": {"icon": MISSING_ICON}}
	assert_eq(PieceArtAssets.token_path(piece), MISSING_ICON, "icon is the legacy fallback")


func test_token_path_skips_blank_and_non_resource_paths() -> void:
	assert_eq(PieceArtAssets.token_path({}), "", "no visual -> empty")
	assert_eq(PieceArtAssets.token_path({"visual": "nope"}), "", "non-dict visual -> empty")
	assert_eq(
		PieceArtAssets.token_path({"visual": {"token": "  ", "icon": MONKEY_TOKEN}}),
		MONKEY_TOKEN,
		"blank token falls through to icon"
	)
	assert_eq(
		PieceArtAssets.token_path({"visual": {"token": "C:/tmp/x.png"}}),
		"",
		"only res:// paths are loaded"
	)


func test_missing_image_returns_null_for_vector_fallback() -> void:
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.token_texture({}), null, "no image -> null")
	assert_eq(
		PieceArtAssets.token_texture({"visual": {"token": MISSING_ICON}}),
		null,
		"unimported file -> null"
	)
	assert_eq(
		PieceArtAssets.token_texture({"visual": {"token": "res://data/economy.json"}}),
		null,
		"non-texture resource -> null"
	)


func test_token_bg_override_falls_back_on_blank_or_invalid() -> void:
	var fallback := Color("#3f493f")
	assert_eq(PieceArtAssets.token_bg_color({}, fallback), fallback, "no token_bg -> palette face")
	assert_eq(
		PieceArtAssets.token_bg_color({"visual": {"token_bg": "  "}}, fallback),
		fallback,
		"blank -> palette face"
	)
	assert_eq(
		PieceArtAssets.token_bg_color({"visual": {"token_bg": "not-a-color"}}, fallback),
		fallback,
		"invalid -> palette face"
	)
	assert_eq(
		PieceArtAssets.token_bg_color({"visual": {"token_bg": "#ffffff"}}, fallback),
		Color("#ffffff"),
		"hex color overrides the token face"
	)


func test_monkey_king_token_loads_and_is_square() -> void:
	PieceArtAssets.clear_cache()
	var texture := PieceArtAssets.texture_for_path(MONKEY_TOKEN)
	assert_true(texture != null, "monkey token image is imported and loadable")
	if texture == null:
		return
	assert_eq(texture.get_width(), 512, "token art width")
	assert_eq(texture.get_height(), 512, "token art height")
	assert_true(
		PieceArtAssets.texture_for_path(MONKEY_TOKEN) == texture,
		"second lookup hits the cache"
	)


func test_monkey_king_data_points_at_imported_token() -> void:
	var file := FileAccess.open("res://data/pieces/zoo/monkey_king.json", FileAccess.READ)
	assert_true(file != null, "monkey_king data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "data is a JSON object")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	var path := PieceArtAssets.token_path(piece)
	assert_eq(path, MONKEY_TOKEN, "monkey_king visual.token")
	assert_true(PieceArtAssets.texture_for_path(path) != null, "referenced token exists")
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"monkey_king uses warm paper token background"
	)

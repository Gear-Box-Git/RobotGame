class_name UiTheme
## The shared look. Every screen sets `theme = UiTheme.get_theme()` on its root Control.

const BG := Color("12151b")
const PANEL := Color("1c212b")
const LINE := Color("343c4b")
const TEXT := Color("e8ecf3")
const MUTED := Color("94a0b5")
const ACCENT := Color("ff7a1a")
const GOOD := Color("4ed08a")
const BAD := Color("ff4d4d")
const ENERGY := Color("41b9ff")

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
	return _theme

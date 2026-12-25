class_name Quality
## What each graphics quality level costs. Low is meant for laptops without a graphics card.

enum { LOW, MEDIUM, HIGH }

const NAMES: Array[String] = ["Low", "Medium", "High"]
const LEVELS: Array[Dictionary] = [
	{msaa = Viewport.MSAA_DISABLED, ssao = false, glow = false, scale = 0.75, particles = 0.5, lights = 2,
		shadow_size = 1024, shadow_reach = 0.6, shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, lamp_shadows = false},
	{msaa = Viewport.MSAA_2X, ssao = false, glow = true, scale = 1.0, particles = 1.0, lights = 5,
		shadow_size = 2048, shadow_reach = 1.0, shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_LOW, lamp_shadows = true},
	{msaa = Viewport.MSAA_4X, ssao = true, glow = true, scale = 1.0, particles = 1.0, lights = 5,
		shadow_size = 4096, shadow_reach = 1.0, shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, lamp_shadows = true},
]


static func level() -> int:
	return clampi(Settings.value("graphics"), LOW, HIGH)


static func get_value(key: String) -> Variant:
	return LEVELS[level()][key]

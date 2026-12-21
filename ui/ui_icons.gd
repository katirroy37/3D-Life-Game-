extends RefCounted
## Generates crisp vector SVG textures for the horizontal Home Screen HUD across PC, Android, and Web.

const ICONS := {
	"home": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M3 10.5L12 3L21 10.5V20C21 20.55 20.55 21 20 21H14.5V15H9.5V21H4C3.45 21 3 20.55 3 20V10.5Z" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"play": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M8 5V19L19 12L8 5Z" fill="COLOR"/></svg>',
	"spawn": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 21C12 21 6 15.67 6 11C6 7.69 8.69 5 12 5C15.31 5 18 7.69 18 11C18 15.67 12 21 12 21Z" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><circle cx="12" cy="11" r="2.2" stroke="COLOR" stroke-width="2"/></svg>',
	"map": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M9 20L3.55 17.28C3.21 17.11 3 16.76 3 16.38V5.62C3 4.88 3.79 4.4 4.45 4.72L9 7M9 20L15 17M9 20V7M15 17L19.55 19.28C20.21 19.61 21 19.13 21 18.38V7.62C21 7.24 20.79 6.89 20.45 6.72L15 4M15 17V4M15 4L9 7" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"settings": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="3" stroke="COLOR" stroke-width="2"/><path d="M12 2V4.5M12 19.5V22M4.93 4.93L6.7 6.7M17.3 17.3L19.07 19.07M2 12H4.5M19.5 12H22M4.93 19.07L6.7 17.3M17.3 6.7L19.07 4.93" stroke="COLOR" stroke-width="2" stroke-linecap="round"/></svg>',
	"controls": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><rect x="2" y="6" width="20" height="12" rx="4" stroke="COLOR" stroke-width="2"/><path d="M6 12H10M8 10V14" stroke="COLOR" stroke-width="2" stroke-linecap="round"/><circle cx="15.5" cy="11" r="1.1" fill="COLOR"/><circle cx="17.8" cy="13.2" r="1.1" fill="COLOR"/></svg>',
	"sound_on": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M11 5L6 9H3V15H6L11 19V5Z" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><path d="M15.54 8.46C16.48 9.4 17 10.67 17 12C17 13.33 16.48 14.6 15.54 15.54M18.8 5.2C20.6 7 21.6 9.45 21.6 12C21.6 14.55 20.6 17 18.8 18.8" stroke="COLOR" stroke-width="2" stroke-linecap="round"/></svg>',
	"sound_off": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M11 5L6 9H3V15H6L11 19V5Z" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/><path d="M16 9L21 15M21 9L16 15" stroke="COLOR" stroke-width="2" stroke-linecap="round"/></svg>',
	"palette": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="9" stroke="COLOR" stroke-width="2"/><circle cx="9.5" cy="9.5" r="1.2" fill="COLOR"/><circle cx="14.5" cy="9.5" r="1.2" fill="COLOR"/><circle cx="8.5" cy="14" r="1.2" fill="COLOR"/><circle cx="15" cy="14" r="1.5" fill="COLOR"/></svg>',
	"beam": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M13 6C9.5 6 7.5 8.5 7.5 12C7.5 15.5 9.5 18 13 18V6Z" stroke="COLOR" stroke-width="2" stroke-linejoin="round"/><path d="M16 8H21M16 12H21M16 16H21M4 12H7.5" stroke="COLOR" stroke-width="2" stroke-linecap="round"/></svg>',
	"horn": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M4 10H8L15 5V19L8 14H4V10Z" stroke="COLOR" stroke-width="2" stroke-linejoin="round"/><path d="M18.5 8.5C19.6 9.6 20.2 10.8 20.2 12C20.2 13.2 19.6 14.4 18.5 15.5" stroke="COLOR" stroke-width="2" stroke-linecap="round"/></svg>',
	"turn_l": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M10 5L3 12L10 19V14.5H20V9.5H10V5Z" stroke="COLOR" stroke-width="2" stroke-linejoin="round"/></svg>',
	"turn_r": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M14 5L21 12L14 19V14.5H4V9.5H14V5Z" stroke="COLOR" stroke-width="2" stroke-linejoin="round"/></svg>',
	"stand": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M5 17H19M8 17L12 6H17M10 12H15" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"sport": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M13 2L4 14H12L11 22L20 10H12L13 2Z" stroke="COLOR" stroke-width="2" stroke-linejoin="round"/></svg>',
	"steer_l": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M15 5L8 12L15 19" stroke="COLOR" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"steer_r": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M9 5L16 12L9 19" stroke="COLOR" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"gas": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 19V5M6 11L12 5L18 11" stroke="COLOR" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"rev": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 5V19M6 13L12 19L18 13" stroke="COLOR" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"brake": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="7" stroke="COLOR" stroke-width="2"/><path d="M9 9H15V15H9V9Z" fill="COLOR"/></svg>',
	"park": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M9 17V7H13.5C15.4 7 17 8.4 17 10.2C17 12 15.4 13.4 13.5 13.4H9" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"menu": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M4 7H20M4 12H20M4 17H20" stroke="COLOR" stroke-width="2.2" stroke-linecap="round"/></svg>'
}

static var _icon_cache: Dictionary = {}

static func make_icon(icon_name: String, hex_color := "#82f3ce", scale := 2.0) -> Texture2D:
	var key := "%s|%s|%.2f" % [icon_name, hex_color, scale]
	if _icon_cache.has(key):
		return _icon_cache[key]
	var svg: String = ICONS.get(icon_name, ICONS["home"]).replace("COLOR", hex_color)
	var img := Image.new()
	var err := img.load_svg_from_string(svg, scale)
	if err != OK or img.is_empty():
		img = Image.create(24, 24, false, Image.FORMAT_RGBA8)
		img.fill(Color(hex_color))
	var tex := ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex

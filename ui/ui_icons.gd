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
	"palette": '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="9" stroke="COLOR" stroke-width="2"/><circle cx="9.5" cy="9.5" r="1.2" fill="COLOR"/><circle cx="14.5" cy="9.5" r="1.2" fill="COLOR"/><circle cx="8.5" cy="14" r="1.2" fill="COLOR"/><circle cx="15" cy="14" r="1.5" fill="COLOR"/></svg>'
}

static func make_icon(icon_name: String, hex_color := "#82f3ce", scale := 2.0) -> Texture2D:
	var svg: String = ICONS.get(icon_name, ICONS["home"]).replace("COLOR", hex_color)
	var img := Image.new()
	var err := img.load_svg_from_string(svg, scale)
	if err != OK or img.is_empty():
		img = Image.create(24, 24, false, Image.FORMAT_RGBA8)
		img.fill(Color(hex_color))
	return ImageTexture.create_from_image(img)

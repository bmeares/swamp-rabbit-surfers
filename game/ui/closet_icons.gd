extends RefCounted
# Cloth patches for the twelve city outfits and small drawings of the glasses. One texture each, shared by all seats.
const CLOTH := {"casual":"f8edcf","cycling":"28845c","furman":"704899","jogger":"e67539",
	"skater":"dfa137","sundress":"ee9584","hoodie":"507c46","business":"314460",
	"flannel":"b64231","rainshell":"f6be39","volunteer":"657882","wintercoat":"84433d"}
static var patches := {}

static func patch(style: String) -> Texture2D:
	if patches.has(style): return patches[style]
	var short_sleeve := style in ["casual","cycling","jogger","skater","sundress"]
	var edge := "#255751" if style == "casual" else "#fff2ce"
	var shirt := "M34 15L19 21 5 40 21 51 28 42 26 82 Q50 87 74 82 L72 42 79 51 95 40 81 21 66 15Z"
	if not short_sleeve: shirt = "M34 15L18 21Q10 25 4 72L19 76 27 45 25 83Q50 89 75 83L73 45 81 76 96 72Q90 25 82 21L66 15Z"
	if style=="sundress": shirt="M34 15L21 21 10 38 23 49 30 42 33 55 20 86Q50 95 80 86L67 55 70 42 77 49 90 38 79 21 66 15Z"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 100 100">'
	if style in ["furman","hoodie","rainshell"]:
		svg += '<rect x="26" y="6" width="48" height="27" rx="12" fill="#'+CLOTH[style]+'" stroke="#284446" stroke-width="3"/>'
	svg += '<path d="'+shirt+'" fill="#'+CLOTH.get(style,"f8edcf")+'" stroke="#284446" stroke-linejoin="round" stroke-width="3"/>'
	svg += '<path d="M35 15Q50 36 65 15" fill="#224443" stroke="'+edge+'" stroke-width="4"/>'
	if short_sleeve: svg += '<path d="M9 37L23 46M91 37L77 46" stroke="'+edge+'" stroke-width="4"/>'
	match style:
		"business": svg += '<path d="M33 15L50 61 67 15Z" fill="#fff4dd"/><path d="M48 24L52 24 55 42 50 57 45 42Z" fill="#e58136"/>'
		"flannel": svg += '<path d="M37 27V83M50 27V83M63 27V83M27 34H73M27 48H73M27 62H73M27 76H73" stroke="#702d26" stroke-width="4"/>'
		"wintercoat": svg += '<path d="M50 25V85" stroke="#ffd684" stroke-width="3"/><path d="M66 18L68 55M33 16Q52 25 68 15" stroke="#ee6948" stroke-width="11" fill="none" stroke-linecap="round"/>'
		"volunteer": svg += '<path d="M34 19V83M66 19V83M26 66H74" stroke="#ffbe53" stroke-width="7"/>'
		"furman","hoodie","rainshell": svg += '<path d="M32 73L39 57H61L68 73Z" fill="#ffffff" opacity=".28"/><path d="M44 22L42 42M56 22L58 39" stroke="#fff3cd" stroke-width="3"/>'
		"sundress": svg += '<path d="M32 54H68M24 82Q50 90 76 82" fill="none" stroke="#fff5db" stroke-width="5"/>'
		_:
			if style=="cycling": svg += '<path d="M50 23V83" stroke="#ffdb80" stroke-width="3"/>'
			svg += '<circle cx="39" cy="40" r="7" fill="#ffcc68" stroke="'+edge+'" stroke-width="3"/><path d="M28 75Q50 80 72 75" stroke="'+edge+'" stroke-width="4" fill="none"/>'
	var image := Image.new()
	if image.load_svg_from_string(svg+"</svg>") != OK: return null
	image.generate_mipmaps()
	patches[style] = ImageTexture.create_from_image(image)
	return patches[style]

# The right half of each pair, in a picture of 100 x 60; the left half is its mirror image.
const FRAMES := {"none":"M71 13A18 18 0 1 0 71.1 13Z",
	"round":"M71 12A19 19 0 1 0 71.1 12Z", "oval":"M71 17A20 14 0 1 0 71.1 17Z",
	"rectangle":"M57 19H86Q91 19 91 24V38Q91 43 86 43H57Q52 43 52 38V24Q52 19 57 19Z", "square":"M60 15H85Q91 15 90 22L88 40Q87 46 81 46H63Q57 46 56 40L54 22Q53 15 60 15Z",
	"halfrim":"M52 32V24Q52 18 58 18H85Q91 18 91 24V32", "halfround":"M53 26A19 19 0 0 1 89 26",
	"browline":"M53 26Q53 17 61 17H84Q92 17 91 26", "cateye":"M56 21L94 12Q95 30 87 39Q80 46 67 44Q55 41 53 26Q52 22 56 21Z",
	"aviator":"M58 17H86Q93 18 92 29Q90 45 76 48Q64 49 56 34Q50 19 58 17Z", "hexagon":"M61 14H81L91 31 81 47H61L51 31Z",
	"heart":"M71 21Q75 13 83 13Q92 14 92 24Q91 36 71 50Q51 36 50 24Q50 14 59 13Q67 13 71 21Z", "sunglasses":"M59 16H85Q92 16 91 23L89 38Q87 46 80 46H64Q57 46 55 38L53 23Q52 16 59 16Z"}
# What shows below a frame that is open at the bottom.
const UNDER := {"halfrim":"M52 30V38Q52 43 57 43H86Q91 43 91 38V30", "halfround":"M53 26A19 19 0 1 0 89 26", "browline":"M54 24L56 38Q58 45 65 45H80Q87 45 88 38L90 24"}
const STROKE := {"oval":3.5,"aviator":3.5,"square":7.0,"browline":7.5,"sunglasses":6.0,"none":3.0}

static func glasses(id: String, color: Color) -> Texture2D:
	if patches.has("glasses_"+id): return patches["glasses_"+id]
	var wide: float = STROKE.get(id,4.5)
	var paint := "#"+color.to_html(false)
	var half := ""
	if UNDER.has(id): half += _line(UNDER[id],"#c49a4b" if id=="browline" else "#9fb1b3",3)
	if id=="sunglasses": half += '<path d="'+FRAMES[id]+'" fill="#39434f"/><path d="M64 36L72 23M71 37L77 27" stroke="#c9d6e0" stroke-width="3"/>'
	var frame: String = FRAMES[id]+("" if id=="none" else "M90 24L97 21")
	half += _line(frame,"#284446",wide+3.)+_line(frame,paint,wide) if id!="none" else _line(frame,"#9aa79f",wide)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="200" height="120" viewBox="0 0 100 60">'
	var bridge := "M46 28Q50 24 54 28"
	svg += _line(bridge,"#9aa79f",3.) if id=="none" else _line(bridge,"#284446",minf(wide,4.5)+3.)+_line(bridge,paint,minf(wide,4.5))
	svg += half+'<g transform="translate(100 0) scale(-1 1)">'+half+'</g>'
	if id=="none": svg += _line("M20 53L80 7","#b64231",5.)
	var image := Image.new()
	if image.load_svg_from_string(svg+"</svg>") != OK: return null
	image.generate_mipmaps()
	patches["glasses_"+id] = ImageTexture.create_from_image(image)
	return patches["glasses_"+id]

static func _line(path: String, color: String, wide: float) -> String:
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>' % [path,color,wide]

# For the tab. Not in ui/icons.gd: that file belongs to the installed base game, which an update cannot count on replacing.
static func glasses_tab(px: int, color: Color) -> Texture2D:
	var key := "tab_%d_%s" % [px, color.to_html(false)]
	if not patches.has(key):
		var image := Image.new()
		if image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 100 100"><path d="M10 52L5 36M90 52L95 36M43 51Q50 45 57 51" fill="none" stroke="#%s" stroke-width="8" stroke-linecap="round"/><circle cx="27" cy="56" r="17" fill="none" stroke="#%s" stroke-width="8"/><circle cx="73" cy="56" r="17" fill="none" stroke="#%s" stroke-width="8"/></svg>' % [px, px, color.to_html(false), color.to_html(false), color.to_html(false)]) != OK: return null
		patches[key] = ImageTexture.create_from_image(image)
	return patches[key]

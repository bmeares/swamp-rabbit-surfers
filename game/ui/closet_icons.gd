extends RefCounted
# Cloth patches for the twelve city outfits. One small texture per cut, shared by all seats.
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
